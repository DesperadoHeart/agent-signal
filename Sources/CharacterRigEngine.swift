import AppKit
import Foundation
import Metal
import QuartzCore
import SwiftUI
import simd

struct RigAtlasInfo: Codable, Sendable {
  let file: String
  let size: [Float]
}

struct RigBone: Codable, Sendable {
  let name: String
  let parent: String?
  let pivot: [Float]
}

struct RigParam: Codable, Sendable {
  let id: String
  let min: Float
  let max: Float
  let `default`: Float
}

struct RigDriver: Codable, Sendable {
  let param: String
  let bone: String
  let channel: String
  let keys: [[Float]]
}

struct RigPartDriver: Codable, Sendable {
  let param: String
  let part: String
  let keys: [[Float]]
}

struct RigPhysicsInput: Codable, Sendable {
  let param: String
  let x: Float?
  let y: Float?
}

struct RigPhysicsOutput: Codable, Sendable {
  let param: String
  let segment: Int
  let degrees: Float
}

struct RigPhysicsChain: Codable, Sendable {
  let name: String
  let anchor: [Float]
  let segments: [Float]
  let inputs: [RigPhysicsInput]
  let outputs: [RigPhysicsOutput]
  let stiffness: Float
  let damping: Float
  let wind: Float?
}

struct RigPart: Codable, Sendable {
  let name: String
  let tag: String?
  let order: Int
  let vertices: [Float]
  let uv: [Float]
  let triangles: [Int]
  let influences: Int
  let bones: [Int]
  let weights: [Float]
}

struct RigLandmarks: Codable, Sendable {
  let face: [Float]?
  let feet: [Float]?
  let torsoLength: Float?
  let objectSide: String?
}

struct RigDocument: Codable, Sendable {
  let format: String
  let version: Int
  let canvas: [Float]
  let atlas: RigAtlasInfo
  let landmarks: RigLandmarks?
  let bones: [RigBone]
  let params: [RigParam]
  let drivers: [RigDriver]
  let physics: [RigPhysicsChain]?
  let partDrivers: [RigPartDriver]?
  let parts: [RigPart]
}

/// Evaluates bone transforms, piecewise-linear drivers, pendulum physics, and vertex skinning.
final class RigEvaluator {
  let doc: RigDocument
  private let boneIndexByName: [String: Int]
  private let paramRanges: [String: (min: Float, max: Float, def: Float)]
  private let driversByBone: [[RigDriver]]
  private let partDriversByName: [String: [RigPartDriver]]
  private let sortedParts: [RigPart]
  private var physicsStates: [[Float]]
  private var physicsVels: [[Float]]
  private var prevAnchorX: [Float]
  private var prevAnchorY: [Float]

  let canvasWidth: Float
  let canvasHeight: Float
  let feetPoint: SIMD2<Float>
  let faceCenterY: Float
  let faceDiag: Float
  let torsoLength: Float
  let objectSide: String?
  let availableParamIDs: Set<String>

  init(doc: RigDocument) {
    self.doc = doc
    self.canvasWidth = doc.canvas.count >= 2 ? max(1, doc.canvas[0]) : 1280
    self.canvasHeight = doc.canvas.count >= 2 ? max(1, doc.canvas[1]) : 1280
    if let f = doc.landmarks?.feet, f.count >= 2 {
      self.feetPoint = SIMD2<Float>(f[0], f[1])
    } else {
      self.feetPoint = SIMD2<Float>(self.canvasWidth * 0.5, self.canvasHeight)
    }
    if let face = doc.landmarks?.face, face.count >= 4 {
      self.faceCenterY = (face[1] + face[3]) * 0.5
      let fw = max(1, face[2] - face[0])
      let fh = max(1, face[3] - face[1])
      self.faceDiag = sqrt(fw * fw + fh * fh)
    } else {
      self.faceCenterY = self.canvasHeight * 0.14
      self.faceDiag = 160
    }
    self.torsoLength = max(40, doc.landmarks?.torsoLength ?? (self.canvasHeight * 0.22))
    self.objectSide = doc.landmarks?.objectSide
    self.availableParamIDs = Set(doc.params.map(\.id))

    var boneMap: [String: Int] = [:]
    for (i, b) in doc.bones.enumerated() { boneMap[b.name] = i }
    self.boneIndexByName = boneMap

    var pRanges: [String: (Float, Float, Float)] = [:]
    for p in doc.params { pRanges[p.id] = (p.min, p.max, p.default) }
    self.paramRanges = pRanges

    var byBone = Array(repeating: [RigDriver](), count: doc.bones.count)
    for d in doc.drivers {
      if let idx = boneMap[d.bone] { byBone[idx].append(d) }
    }
    self.driversByBone = byBone

    var byPart: [String: [RigPartDriver]] = [:]
    for pd in doc.partDrivers ?? [] {
      byPart[pd.part, default: []].append(pd)
    }
    self.partDriversByName = byPart

    self.sortedParts = doc.parts.sorted { $0.order < $1.order }

    let chains = doc.physics ?? []
    self.physicsStates = chains.map { Array(repeating: 0, count: $0.segments.count) }
    self.physicsVels = chains.map { Array(repeating: 0, count: $0.segments.count) }
    self.prevAnchorX = Array(repeating: 0, count: chains.count)
    self.prevAnchorY = Array(repeating: 0, count: chains.count)
  }

  var parts: [RigPart] { sortedParts }

  static func evalKeys(_ keys: [[Float]], value: Float) -> Float {
    guard !keys.isEmpty else { return 0 }
    if keys.count == 1 || value <= keys[0][0] { return keys[0][1] }
    if let last = keys.last, value >= last[0] { return last[1] }
    for i in 0..<(keys.count - 1) {
      let a = keys[i]
      let b = keys[i + 1]
      if value >= a[0] && value <= b[0] {
        let span = b[0] - a[0]
        let t = span > 1e-6 ? (value - a[0]) / span : 0
        return a[1] + (b[1] - a[1]) * t
      }
    }
    return keys.last?[1] ?? 0
  }

  func stepPhysics(params: inout [String: Float], dt: Float, time: Double, windStrength: Float) {
    let clampedDt = min(0.05, max(0.001, dt))
    let chains = doc.physics ?? []
    for cIdx in chains.indices {
      let chain = chains[cIdx]
      var ax: Float = 0
      var ay: Float = 0
      for inp in chain.inputs {
        let v = params[inp.param] ?? paramRanges[inp.param]?.def ?? 0
        ax += (inp.x ?? 0) * v
        ay += (inp.y ?? 0) * v
      }
      let vx = (ax - prevAnchorX[cIdx]) / clampedDt
      let vy = (ay - prevAnchorY[cIdx]) / clampedDt
      prevAnchorX[cIdx] = ax
      prevAnchorY[cIdx] = ay

      let wind = (chain.wind ?? 0) * windStrength * Float(sin(time * 2.1 + Double(cIdx) * 1.3) * 0.6 + cos(time * 3.4 + Double(cIdx)) * 0.4)
      let k = max(4, chain.stiffness)
      let damp = max(1, chain.damping)

      for s in chain.segments.indices {
        let segLen = max(10, chain.segments[s])
        let drive = (-vx * 0.0045 + wind * 0.14 + vy * 0.0008) / (segLen / 180.0)
        var angle = physicsStates[cIdx][s]
        var vel = physicsVels[cIdx][s]
        let acc = -k * angle - damp * vel + drive * k * 0.32
        vel += acc * clampedDt
        angle += vel * clampedDt
        angle = max(-0.85, min(0.85, angle))
        physicsStates[cIdx][s] = angle
        physicsVels[cIdx][s] = vel
      }

      for out in chain.outputs where out.segment >= 0 && out.segment < chain.segments.count {
        let degVal = physicsStates[cIdx][out.segment] * (180.0 / Float.pi)
        let denom = max(1.0, abs(out.degrees))
        let mapped = tanh(degVal / denom)
        params[out.param] = mapped
      }
    }
  }

  func computeWorldMatrices(params: [String: Float]) -> [simd_float3x3] {
    var clamped: [String: Float] = [:]
    for (id, range) in paramRanges {
      let raw = params[id] ?? range.def
      clamped[id] = min(range.max, max(range.min, raw))
    }

    var worlds = Array(repeating: matrix_identity_float3x3, count: doc.bones.count)
    for i in doc.bones.indices {
      let bone = doc.bones[i]
      var tx: Float = 0
      var ty: Float = 0
      var rotDeg: Float = 0
      var sx: Float = 1
      var sy: Float = 1

      for d in driversByBone[i] {
        let v = clamped[d.param] ?? paramRanges[d.param]?.def ?? 0
        let amt = Self.evalKeys(d.keys, value: v)
        switch d.channel {
        case "x": tx += amt
        case "y": ty += amt
        case "rotate": rotDeg += amt
        case "scaleX": sx += amt
        case "scaleY": sy += amt
        default: break
        }
      }

      let px = bone.pivot.count >= 2 ? bone.pivot[0] : 0
      let py = bone.pivot.count >= 2 ? bone.pivot[1] : 0
      let rad = rotDeg * (Float.pi / 180.0)
      let c = cos(rad)
      let s = sin(rad)

      let tToOrigin = simd_float3x3(columns: (
        SIMD3<Float>(1, 0, 0),
        SIMD3<Float>(0, 1, 0),
        SIMD3<Float>(-px, -py, 1)
      ))
      let rs = simd_float3x3(columns: (
        SIMD3<Float>(c * sx, s * sx, 0),
        SIMD3<Float>(-s * sy, c * sy, 0),
        SIMD3<Float>(0, 0, 1)
      ))
      let tBack = simd_float3x3(columns: (
        SIMD3<Float>(1, 0, 0),
        SIMD3<Float>(0, 1, 0),
        SIMD3<Float>(px + tx, py + ty, 1)
      ))
      let local = tBack * rs * tToOrigin
      if let pName = bone.parent, let pIdx = boneIndexByName[pName], pIdx < i {
        worlds[i] = worlds[pIdx] * local
      } else {
        worlds[i] = local
      }
    }
    return worlds
  }

  func partOpacity(name: String, params: [String: Float]) -> Float {
    guard let drivers = partDriversByName[name], !drivers.isEmpty else { return 1.0 }
    var opacity: Float = 1.0
    for d in drivers {
      let range = paramRanges[d.param]
      let raw = params[d.param] ?? range?.def ?? 0
      let v = range.map { min($0.max, max($0.min, raw)) } ?? raw
      opacity *= Self.evalKeys(d.keys, value: v)
    }
    return max(0, min(1, opacity))
  }

  func skinVertex(_ part: RigPart, vertexIndex: Int, worlds: [simd_float3x3]) -> SIMD2<Float> {
    let x = part.vertices[vertexIndex * 2]
    let y = part.vertices[vertexIndex * 2 + 1]
    let inf = max(1, part.influences)
    let base = vertexIndex * inf
    var outX: Float = 0
    var outY: Float = 0
    for k in 0..<inf {
      let idx = base + k
      guard idx < part.weights.count, idx < part.bones.count else { break }
      let w = part.weights[idx]
      if w <= 0.0001 { continue }
      let bIdx = part.bones[idx]
      if bIdx >= 0 && bIdx < worlds.count {
        let m = worlds[bIdx]
        outX += (m.columns.0.x * x + m.columns.1.x * y + m.columns.2.x) * w
        outY += (m.columns.0.y * x + m.columns.1.y * y + m.columns.2.y) * w
      }
    }
    return SIMD2<Float>(outX, outY)
  }
}

/// Agent Speed-aligned character effect activation & ramp (starts lively effects at 20 tok/s).
enum CharacterEffectsModel {
  static let activationTPS: Double = 20.0

  static func evaluate(
    liveValue: Double,
    metric: OrbMetricKind,
    redline: Double,
    isPreviewing: Bool = false,
    previewHeat: Double = 0,
    previewOverdrive: Double = 0
  ) -> (active: Bool, band: String, heat: Double, overdrive: Double) {
    if isPreviewing {
      let h = max(0, min(1, previewHeat))
      let ov = max(0, min(1, previewOverdrive))
      let active = h > 0.04
      let band: String
      if !active { band = "idle" }
      else if ov > 0.15 || h >= 0.90 { band = "redline" }
      else if h >= 0.72 { band = "overdrive" }
      else if h >= 0.48 { band = "boost" }
      else { band = "cruise" }
      return (active, band, h, ov)
    }

    let safeRedline = max(50.0, redline)
    let rawTPS: Double
    switch metric {
    case .outputSpeed: rawTPS = liveValue
    case .totalThroughput: rawTPS = liveValue / 1000.0
    case .costPerSec: rawTPS = liveValue / 0.0005
    }

    guard rawTPS.isFinite, rawTPS >= activationTPS else {
      return (false, "idle", 0.0, 0.0)
    }

    let rawHeat = SpeedHeatSpring.rawHeat(value: liveValue, redline: safeRedline)
    let overdrive = SpeedHeatSpring.rawOverdrive(value: liveValue, redline: safeRedline)
    let cruiseCap = max(45.0, min(120.0, safeRedline * 0.15))
    let boostCap = max(90.0, min(300.0, safeRedline * 0.375))
    let overCap = max(160.0, min(600.0, safeRedline * 0.75))

    let band: String
    let rampedHeat: Double
    if rawTPS < cruiseCap {
      let k = (rawTPS - activationTPS) / max(1.0, cruiseCap - activationTPS)
      band = "cruise"
      rampedHeat = max(rawHeat, 0.38 + k * 0.18)
    } else if rawTPS < boostCap {
      let k = (rawTPS - cruiseCap) / max(1.0, boostCap - cruiseCap)
      band = "boost"
      rampedHeat = max(rawHeat, 0.56 + k * 0.22)
    } else if rawTPS < overCap {
      let k = (rawTPS - boostCap) / max(1.0, overCap - boostCap)
      band = "overdrive"
      rampedHeat = max(rawHeat, 0.78 + k * 0.18)
    } else {
      band = "redline"
      rampedHeat = 1.0
    }
    return (true, band, min(1.0, rampedHeat), overdrive)
  }
}

/// Agent Speed §8 96-light elliptical foot gauge ring, comet, orbiting agent lights, pulse ripples, and particles.
struct CharacterStageEffectsView: View {
  let layer: Layer
  let heat: Double
  let overdrive: Double
  let accent: Color
  let vendorColor: Color
  let activeAgents: Int
  let isActive: Bool
  let animating: Bool
  let intensity: Double
  let pulseFlash: Bool
  let recordFlash: Bool
  let dark: Bool

  enum Layer {
    case back
    case front
  }

  var body: some View {
    TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 1.0 / 4.0, paused: !animating)) { timeline in
      let t = timeline.date.timeIntervalSinceReferenceDate
      Canvas { ctx, size in
        guard intensity > 0 else { return }
        switch layer {
        case .back:
          drawFootRingAndComet(ctx: ctx, size: size, t: t)
          drawPulseAndPeak(ctx: ctx, size: size, t: t)
          drawParticles(ctx: ctx, size: size, t: t, front: false)
        case .front:
          drawOrbitingAgents(ctx: ctx, size: size, t: t)
          drawParticles(ctx: ctx, size: size, t: t, front: true)
        }
      }
      .allowsHitTesting(false)
    }
  }

  private func drawFootRingAndComet(ctx: GraphicsContext, size: CGSize, t: Double) {
    let cx = size.width * 0.5
    let cy = size.height * 0.89
    let rx = size.width * 0.40
    let ry = size.height * 0.082

    // Soft ambient pedestal glow
    let glowAlpha = (isActive ? (0.28 + heat * 0.24) : 0.10) * min(1.4, intensity)
    let glowRect = CGRect(x: cx - rx * 1.15, y: cy - ry * 1.8, width: rx * 2.3, height: ry * 3.6)
    ctx.fill(
      Path(ellipseIn: glowRect),
      with: .radialGradient(
        Gradient(colors: [accent.opacity(glowAlpha), vendorColor.opacity(glowAlpha * 0.45), .clear]),
        center: CGPoint(x: cx, y: cy),
        startRadius: 2,
        endRadius: rx * 1.1
      )
    )

    // 96-light ring (Agent Speed §8)
    let lightCount = 96
    let litCount = isActive ? max(8, Int((Double(lightCount) * min(1.0, heat)).rounded())) : 0
    let cometPhase = (t * (0.45 + heat * 1.4 + overdrive * 0.7)).truncatingRemainder(dividingBy: 1.0)
    let cometIdx = cometPhase * Double(lightCount)
    let dotR = max(0.85, size.width * 0.011)

    for i in 0..<lightCount {
      let angle = (Double(i) / Double(lightCount)) * 2.0 * .pi + .pi * 0.5
      let px = cx + cos(angle) * rx
      let py = cy + sin(angle) * ry
      let isLit = i < litCount
      let rawDist = abs(Double(i) - cometIdx)
      let cometDist = min(rawDist, Double(lightCount) - rawDist)
      let isComet = isActive && cometDist < 6.0

      let color: Color
      let radius: CGFloat
      if isComet {
        let boost = max(0, 1.0 - cometDist / 6.0)
        color = Color.white.opacity((0.65 + 0.35 * boost) * min(1.0, intensity))
        radius = dotR * CGFloat(1.0 + boost * 1.25)
      } else if isLit {
        let frac = Double(i) / Double(max(1, lightCount - 1))
        let col = HeroSpeedometerBezelView.freshColor(forFrac: frac, dark: dark, overdrive: overdrive)
        color = col.opacity(min(1.0, (0.62 + 0.35 * heat) * intensity))
        radius = dotR * 1.12
      } else {
        color = (dark ? Color.white : Color.black).opacity(dark ? 0.14 : 0.10)
        radius = dotR * 0.75
      }
      ctx.fill(Path(ellipseIn: CGRect(x: px - radius, y: py - radius, width: radius * 2, height: radius * 2)), with: .color(color))
    }
  }

  private func drawPulseAndPeak(ctx: GraphicsContext, size: CGSize, t: Double) {
    let cx = size.width * 0.5
    let cy = size.height * 0.89
    let rx = size.width * 0.40
    let ry = size.height * 0.082

    if pulseFlash {
      let p = (t * 1.8).truncatingRemainder(dividingBy: 1.0)
      let erx = rx * CGFloat(1.0 + p * 0.65)
      let ery = ry * CGFloat(1.0 + p * 0.95)
      ctx.stroke(
        Path(ellipseIn: CGRect(x: cx - erx, y: cy - ery, width: erx * 2, height: ery * 2)),
        with: .color(accent.opacity((1.0 - p) * 0.75)),
        lineWidth: 2.0
      )
    }

    if recordFlash {
      let gold = Color(red: 1.0, green: 0.82, blue: 0.28)
      let pulse = 0.75 + 0.25 * sin(t * 9.0)
      let erx = rx * 1.18
      let ery = ry * 1.45
      ctx.stroke(
        Path(ellipseIn: CGRect(x: cx - erx, y: cy - ery, width: erx * 2, height: ery * 2)),
        with: .color(gold.opacity(0.85 * pulse)),
        lineWidth: 2.6
      )
    }
  }

  private func drawOrbitingAgents(ctx: GraphicsContext, size: CGSize, t: Double) {
    guard isActive || activeAgents > 0 else { return }
    let count = min(8, max(isActive ? 1 : 0, activeAgents))
    guard count > 0 else { return }
    let cx = size.width * 0.5
    let cy = size.height * 0.58
    let rx = size.width * 0.40
    let ry = size.height * 0.095
    let orbitSpeed = 0.65 + heat * 1.4 + overdrive * 0.8
    for i in 0..<count {
      let a = t * orbitSpeed + Double(i) * (2.0 * .pi / Double(count))
      let frontFactor = sin(a) // >0 in front
      guard frontFactor >= -0.15 else { continue }
      let px = cx + cos(a) * rx
      let py = cy + sin(a) * ry
      let r = max(1.8, size.width * 0.017) * CGFloat(0.75 + 0.35 * max(0, frontFactor))
      ctx.fill(
        Path(ellipseIn: CGRect(x: px - r * 2.2, y: py - r * 2.2, width: r * 4.4, height: r * 4.4)),
        with: .radialGradient(Gradient(colors: [accent.opacity(0.55), .clear]), center: CGPoint(x: px, y: py), startRadius: 0, endRadius: r * 2.2)
      )
      ctx.fill(
        Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
        with: .color(Color.white.opacity(0.92))
      )
    }
  }

  private func drawParticles(ctx: GraphicsContext, size: CGSize, t: Double, front: Bool) {
    guard isActive else { return }
    let total = min(28, max(6, Int((8 + heat * 16 + overdrive * 8) * min(1.5, intensity))))
    let isRedline = heat >= 0.86 || overdrive > 0.12

    for i in 0..<total {
      let isFront = (Double(i).truncatingRemainder(dividingBy: 20) < 11) // 55% front, 45% back (§8)
      if isFront != front { continue }

      let seed = Double(i) * 1.6180339
      let speed = 0.28 + (seed.truncatingRemainder(dividingBy: 0.34)) + heat * 0.42
      let life = (t * speed + seed).truncatingRemainder(dividingBy: 1.0)
      let xFrac = 0.10 + ((seed * 3.7).truncatingRemainder(dividingBy: 0.80))
      let wobble = CGFloat(sin(life * 6.0 + seed * 4.0)) * size.width * 0.032
      let px = size.width * CGFloat(xFrac) + wobble
      let py = size.height * (0.90 - CGFloat(life) * 0.84)

      let fade: Double
      if life < 0.15 { fade = life / 0.15 }
      else if life > 0.70 { fade = (1.0 - life) / 0.30 }
      else { fade = 1.0 }
      let alpha = fade * (0.42 + heat * 0.48) * min(1.2, intensity)

      let color: Color
      if isRedline && i % 3 == 0 {
        color = Color(red: 1.0, green: 0.56, blue: 0.20) // embers
      } else if i % 2 == 0 {
        color = accent
      } else {
        color = dark ? Color(red: 1.0, green: 0.96, blue: 0.82) : vendorColor
      }

      let r = max(1.4, size.width * CGFloat(0.012 + (seed.truncatingRemainder(dividingBy: 0.010))))
      if i % 3 == 1 {
        // 4-point sparkle star (§8)
        var star = Path()
        let o = r * 1.85
        let inn = r * 0.48
        star.move(to: CGPoint(x: px, y: py - o))
        star.addLine(to: CGPoint(x: px + inn, y: py - inn))
        star.addLine(to: CGPoint(x: px + o, y: py))
        star.addLine(to: CGPoint(x: px + inn, y: py + inn))
        star.addLine(to: CGPoint(x: px, y: py + o))
        star.addLine(to: CGPoint(x: px - inn, y: py + inn))
        star.addLine(to: CGPoint(x: px - o, y: py))
        star.addLine(to: CGPoint(x: px - inn, y: py - inn))
        star.closeSubpath()
        ctx.fill(star, with: .color(color.opacity(alpha)))
      } else {
        ctx.fill(
          Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
          with: .color(color.opacity(alpha))
        )
      }
    }
  }
}

/// Agent Speed §5 beat-synced groove, action pool, arm/face variant, spring smoothing & pose-swap driver.
struct CompanionMotionDriver {
  private enum ActionKind: String {
    case nod, tilt, lookaround, stretch, yawn
    case foottap, sway, hop, hops, spin, tiptoe, doubletake, swagger
    case run, jump, jumpjoy
    case wave, peace, fist, hip, idea
  }

  private var blinkTimer: Double = 2.6
  private var blinkElapsed: Double = -1
  private var talkTimer: Double = 0
  private var beatPhase: Double = 0
  private var lastBand: String = "idle"
  private var spinProgress: Double = -1
  private var pendingSwapBand: String? = nil

  // Action scheduler state
  private var activeAction: ActionKind? = nil
  private var actionElapsed: Double = 0
  private var actionDuration: Double = 0
  private var actionCooldown: Double = 1.6
  private var recentActions: [ActionKind] = []
  private var rngState: UInt64 = 0x51A7E2D9C4B3861F

  // Spring-like parameter smoothing state
  private var smoothed: [String: Float] = [:]

  static func bpm(forBand band: String, heat: Double, overdrive: Double) -> Double {
    switch band {
    case "idle": return 56.0
    case "cruise": return 80.0 + heat * 12.0
    case "boost": return 102.0 + heat * 14.0
    case "overdrive": return 122.0 + heat * 10.0
    case "redline": return 138.0 + overdrive * 12.0
    default: return 68.0
    }
  }

  private mutating func nextUnitRandom() -> Double {
    rngState &+= 0x9E3779B97F4A7C15
    var z = rngState
    z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
    z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
    let out = z ^ (z >> 31)
    return Double(out >> 11) / Double(1 << 53)
  }

  private static func actionPool(forBand band: String) -> [ActionKind] {
    switch band {
    case "idle": return [.nod, .tilt, .lookaround, .stretch, .yawn]
    case "cruise": return [.nod, .tilt, .foottap, .sway, .hop, .wave, .peace, .idea, .hip]
    case "boost": return [.hop, .hops, .spin, .tiptoe, .foottap, .sway, .doubletake, .swagger, .wave, .fist, .peace]
    case "overdrive": return [.hops, .spin, .run, .jump, .jumpjoy, .doubletake, .swagger, .fist, .wave]
    case "redline": return [.jumpjoy, .jump, .hops, .spin, .run, .fist]
    default: return [.nod, .tilt]
    }
  }

  private static func duration(of action: ActionKind) -> Double {
    switch action {
    case .nod: return 0.9
    case .tilt: return 1.2
    case .lookaround: return 1.7
    case .stretch: return 1.9
    case .yawn: return 1.8
    case .foottap: return 1.4
    case .sway: return 2.1
    case .hop: return 0.68
    case .hops: return 1.15
    case .spin: return 0.72
    case .tiptoe: return 1.35
    case .doubletake: return 0.85
    case .swagger: return 1.75
    case .run: return 1.55
    case .jump: return 0.92
    case .jumpjoy: return 1.18
    case .wave: return 1.55
    case .peace: return 1.45
    case .fist: return 1.30
    case .hip: return 1.55
    case .idea: return 1.45
    }
  }

  private static func gapRange(forBand band: String) -> (Double, Double) {
    switch band {
    case "idle": return (3.5, 6.5)
    case "cruise": return (2.0, 3.8)
    case "boost": return (1.1, 2.4)
    case "overdrive": return (0.55, 1.35)
    case "redline": return (0.35, 0.95)
    default: return (2.5, 4.5)
    }
  }

  mutating func nextFrame(
    time: Double,
    dt: Double,
    heat: Double,
    overdrive: Double,
    isActive: Bool,
    band: String,
    targetPoseReady: Bool,
    availableParams: Set<String>,
    objectSide: String?,
    pointerOffset: CGPoint?
  ) -> (params: [String: Float], swapNeeded: Bool, pendingBand: String?) {
    var target: [String: Float] = [:]
    let h = max(0.0, min(1.0, heat))
    let ov = max(0.0, min(1.0, overdrive))
    let safeDt = min(0.05, max(0.0, dt))

    let bpm = Self.bpm(forBand: lastBand, heat: h, overdrive: ov)
    beatPhase += safeDt * (bpm / 60.0)
    let b = beatPhase * 2.0 * .pi
    let halfB = beatPhase * .pi
    let freeSide = (objectSide == "right") ? "left" : "right"
    let objSide = (objectSide == "right") ? "right" : "left"

    // 1. Per-band groove choreography (Agent Speed §5: 56 -> 140 BPM).
    let breathFreq = isActive ? (2.1 + h * 1.4) : 1.35
    target["Breath"] = Float(sin(time * breathFreq) * 0.5 + 0.5)
    target["Wind"] = Float(lastBand == "redline" ? 0.95 : (lastBand == "overdrive" ? 0.72 : (lastBand == "boost" ? 0.52 : (isActive ? 0.34 : 0.14))))

    switch lastBand {
    case "idle":
      target["BodySway"] = Float(sin(halfB * 0.65) * 0.08)
      target["BodyAngleZ"] = Float(sin(halfB * 0.65 + 0.3) * 0.06)
      target["Hip"] = Float(sin(halfB * 0.65) * 0.05)
      target["Lean"] = 0
      target["PosX"] = 0
      target["PosY"] = 0
      target["Squash"] = Float(sin(time * 1.35) * 0.02)
      target["AngleX"] = Float(sin(time * 0.7) * 0.14)
      target["AngleY"] = Float(cos(time * 0.55) * 0.08)
      target["AngleZ"] = Float(sin(halfB * 0.65 + 0.6) * 0.08)
    case "cruise":
      target["BodySway"] = Float(sin(halfB) * 0.24)
      target["BodyAngleZ"] = Float(sin(halfB + 0.35) * 0.20)
      target["Hip"] = Float(sin(halfB) * 0.22)
      target["Lean"] = Float(sin(halfB) * 0.14)
      target["PosX"] = Float(sin(halfB) * 0.035)
      target["PosY"] = Float(abs(sin(halfB)) * 0.07)
      target["Squash"] = Float(-cos(b) * 0.05)
      target["Arm.\(freeSide)"] = Float(sin(halfB) * 0.28)
      target["Forearm.\(freeSide)"] = Float(sin(halfB - 0.5) * 0.25)
      target["Arm.\(objSide)"] = Float(-sin(halfB) * 0.14)
      target["AngleZ"] = Float(sin(halfB + 0.7) * 0.20)
    case "boost":
      target["BodySway"] = Float(sin(halfB) * 0.42)
      target["BodyAngleZ"] = Float(sin(halfB + 0.3) * 0.34)
      target["Hip"] = Float(sin(halfB) * 0.40)
      target["Lean"] = Float(sin(halfB) * 0.26)
      target["PosX"] = Float(sin(halfB) * 0.07)
      target["PosY"] = Float(abs(sin(b * 0.5)) * 0.15)
      target["Squash"] = Float(-cos(b) * 0.09)
      target["SkirtFlare"] = Float(abs(sin(halfB)) * 0.30)
      target["FootLift"] = Float(max(0, sin(b)) * 0.28)
      target["FootPoint"] = Float(max(0, -sin(b)) * 0.25)
      target["Arm.\(freeSide)"] = Float(sin(halfB) * 0.52)
      target["Forearm.\(freeSide)"] = Float(sin(halfB - 0.45) * 0.44)
      target["Shoulder.\(freeSide)"] = Float(sin(b) * 0.22)
      target["Arm.\(objSide)"] = Float(-sin(halfB) * 0.26)
      target["AngleZ"] = Float(sin(halfB + 0.55) * 0.32)
    case "overdrive":
      target["BodySway"] = Float(sin(halfB) * 0.58)
      target["BodyAngleZ"] = Float(sin(halfB + 0.25) * 0.48)
      target["Hip"] = Float(sin(halfB) * 0.54)
      target["Lean"] = Float(sin(halfB) * 0.38)
      target["PosX"] = Float(sin(halfB) * 0.11)
      target["PosY"] = Float(abs(sin(b * 0.5)) * 0.25)
      target["Squash"] = Float(-cos(b) * 0.13)
      target["SkirtFlare"] = Float(abs(sin(halfB)) * 0.48)
      target["FootLift"] = Float(max(0, sin(b)) * 0.44)
      target["FootPoint"] = Float(max(0, -sin(b)) * 0.38)
      target["Arm.\(freeSide)"] = Float(sin(halfB) * 0.72)
      target["Forearm.\(freeSide)"] = Float(cos(halfB) * 0.55)
      target["Shoulder.\(freeSide)"] = Float(sin(b) * 0.35)
      target["Arm.\(objSide)"] = Float(-sin(halfB) * 0.36)
      target["AngleZ"] = Float(sin(halfB + 0.45) * 0.42)
    default: // redline (140+ BPM full throttle)
      target["BodySway"] = Float(sin(halfB) * 0.72)
      target["BodyAngleZ"] = Float(sin(halfB + 0.2) * 0.62)
      target["Hip"] = Float(sin(halfB) * 0.68)
      target["Lean"] = Float(sin(halfB) * 0.46)
      target["PosX"] = Float(sin(halfB) * 0.15)
      target["PosY"] = Float(abs(sin(b * 0.5)) * 0.36)
      target["Squash"] = Float(-cos(b) * 0.17)
      target["SkirtFlare"] = Float(0.30 + abs(sin(halfB)) * 0.62)
      target["FootLift"] = Float(max(0, sin(b)) * 0.58)
      target["FootPoint"] = Float(max(0, -sin(b)) * 0.52)
      target["Arm.\(freeSide)"] = Float(sin(halfB) * 0.88)
      target["Forearm.\(freeSide)"] = Float(cos(halfB) * 0.68)
      target["Shoulder.\(freeSide)"] = Float(sin(b) * 0.46)
      target["Arm.\(objSide)"] = Float(-sin(halfB) * 0.48)
      target["AngleZ"] = Float(sin(halfB + 0.35) * 0.52)
    }

    // 2. Action scheduler (shuffled per-band pool, skipping last 3 played).
    if let action = activeAction {
      actionElapsed += safeDt
      if actionElapsed >= actionDuration {
        activeAction = nil
        let (lo, hi) = Self.gapRange(forBand: lastBand)
        actionCooldown = lo + (hi - lo) * nextUnitRandom()
      } else {
        let u = min(1.0, max(0.0, actionElapsed / max(0.05, actionDuration)))
        applyAction(action, progress: u, freeSide: freeSide, availableParams: availableParams, into: &target)
      }
    } else if spinProgress < 0 {
      actionCooldown -= safeDt
      if actionCooldown <= 0 {
        let pool = Self.actionPool(forBand: lastBand).filter { act in
          switch act {
          case .wave, .peace, .fist, .hip, .idea:
            return availableParams.contains("Var.\(act.rawValue)")
          default:
            return true
          }
        }
        let fresh = pool.filter { !recentActions.contains($0) }
        let choices = fresh.isEmpty ? pool : fresh
        if !choices.isEmpty {
          let idx = min(choices.count - 1, Int(nextUnitRandom() * Double(choices.count)))
          let pick = choices[idx]
          activeAction = pick
          actionElapsed = 0
          actionDuration = Self.duration(of: pick)
          recentActions.append(pick)
          if recentActions.count > 3 { recentActions.removeFirst() }
        }
      }
    }

    // 3. Cursor gaze & head tracking
    let lookX = Float(max(-1, min(1, (pointerOffset?.x ?? 0) * 1.25)))
    let lookY = Float(max(-1, min(1, (pointerOffset?.y ?? 0) * 1.25)))
    target["AngleX"] = (target["AngleX"] ?? 0) + lookX * 0.65
    target["AngleY"] = (target["AngleY"] ?? 0) - lookY * 0.45
    target["EyeBallX"] = lookX * 0.85
    target["EyeBallY"] = lookY * 0.85

    // 4. Blinks (close 0.07s, shut 0.04s, open 0.09s)
    blinkTimer -= safeDt
    if blinkTimer <= 0 && blinkElapsed < 0 {
      blinkElapsed = 0
      blinkTimer = 2.1 + nextUnitRandom() * 2.8
    }
    var eyeOpen: Float = 1.0
    if blinkElapsed >= 0 {
      blinkElapsed += safeDt
      if blinkElapsed < 0.07 { eyeOpen = Float(1.0 - blinkElapsed / 0.07) }
      else if blinkElapsed < 0.11 { eyeOpen = 0 }
      else if blinkElapsed < 0.20 { eyeOpen = Float((blinkElapsed - 0.11) / 0.09) }
      else { blinkElapsed = -1; eyeOpen = 1.0 }
    }
    target["EyeOpen.left"] = eyeOpen
    target["EyeOpen.right"] = eyeOpen
    target["Var.gaze-closed"] = eyeOpen < 0.45 ? 1.0 : 0.0

    // 5. Per-band expression patches (Agent Speed §5 *Faces*: cruise/boost smile, overdrive focused, redline excited)
    let exprID: String?
    switch lastBand {
    case "cruise", "boost": exprID = "Var.expr-smile"
    case "overdrive": exprID = "Var.expr-focused"
    case "redline": exprID = "Var.expr-excited"
    default: exprID = nil
    }
    if let expr = exprID, availableParams.contains(expr) {
      target[expr] = 1.0
    }
    if activeAction == .yawn, availableParams.contains("Var.expr-yawn") {
      target["Var.expr-yawn"] = 1.0
    }
    if isActive {
      talkTimer += safeDt
      let phase = (talkTimer * (3.4 + h * 2.6)).truncatingRemainder(dividingBy: 3.4)
      if phase < 0.42, availableParams.contains("Var.mouth-a") {
        target["Var.mouth-a"] = 1.0
      } else if phase < 0.72, availableParams.contains("Var.mouth-o") {
        target["Var.mouth-o"] = 1.0
      }
    }

    // 6. Smooth parameters with fast exponential spring response (except instant patches & Spin).
    let alpha = Float(1.0 - exp(-safeDt * 12.0))
    var out: [String: Float] = [:]
    for (k, v) in target {
      if k.hasPrefix("Var.") || k.hasPrefix("EyeOpen") {
        out[k] = v
      } else {
        let prev = smoothed[k] ?? 0
        let next = prev + (v - prev) * alpha
        smoothed[k] = next
        out[k] = next
      }
    }

    // 7. Pose swap (Agent Speed §6): only swap once targetPoseReady == true (never get stuck on idle!).
    var swapNeeded = false
    if band != lastBand && spinProgress < 0 && targetPoseReady {
      spinProgress = 0
      pendingSwapBand = band
    }
    if spinProgress >= 0 {
      let prev = spinProgress
      spinProgress += safeDt
      if prev < 0.20 && spinProgress >= 0.20 {
        swapNeeded = true
        if let targetBand = pendingSwapBand { lastBand = targetBand }
        activeAction = nil
        actionCooldown = 0.55
        out["Spin"] = 0.75
      } else if spinProgress < 0.20 {
        let k = spinProgress / 0.20
        out["Spin"] = Float(0.25 * k * k)
      } else if spinProgress < 0.52 {
        let k = (spinProgress - 0.20) / 0.32
        let easeOut = 1.0 - pow(1.0 - k, 3.0)
        out["Spin"] = Float(0.75 + 0.25 * easeOut)
        out["SkirtFlare"] = Float((1.0 - easeOut) * 0.65)
        out["Squash"] = Float(-sin((1.0 - easeOut) * .pi) * 0.14)
      } else {
        spinProgress = -1
        pendingSwapBand = nil
        out["Spin"] = 0
      }
    }
    return (out, swapNeeded, pendingSwapBand ?? (band != lastBand ? band : nil))
  }

  private func applyAction(
    _ action: ActionKind,
    progress u: Double,
    freeSide: String,
    availableParams: Set<String>,
    into target: inout [String: Float]
  ) {
    let env = sin(u * .pi)
    switch action {
    case .nod:
      target["AngleY"] = (target["AngleY"] ?? 0) - Float(sin(u * 2.0 * .pi) * 0.55 * env)
    case .tilt:
      target["AngleZ"] = (target["AngleZ"] ?? 0) + Float(0.68 * env)
    case .lookaround:
      target["AngleX"] = (target["AngleX"] ?? 0) + Float(sin(u * 2.0 * .pi) * 0.72)
    case .stretch:
      target["Squash"] = Float(0.16 * env)
      target["Arm.\(freeSide)"] = Float(-0.78 * env)
      target["Breath"] = Float(0.5 + 0.5 * env)
    case .yawn:
      target["AngleY"] = Float(0.32 * env)
      target["Squash"] = Float(0.08 * env)
    case .foottap:
      target["FootLift"] = Float(abs(sin(u * 4.0 * .pi)) * 0.65)
      target["FootPoint"] = Float(abs(cos(u * 4.0 * .pi)) * 0.45)
    case .sway:
      target["Hip"] = Float(sin(u * 2.0 * .pi) * 0.72)
      target["BodySway"] = Float(sin(u * 2.0 * .pi) * 0.62)
      target["PosX"] = Float(sin(u * 2.0 * .pi) * 0.14)
    case .hop:
      let air = sin(u * .pi)
      target["PosY"] = Float(air * 0.52)
      target["Squash"] = Float(u < 0.18 || u > 0.82 ? -0.18 : (air * 0.22))
      target["SkirtFlare"] = Float(air * 0.55)
    case .hops:
      let two = abs(sin(u * 2.0 * .pi))
      target["PosY"] = Float(two * 0.58)
      target["Squash"] = Float(two < 0.2 ? -0.20 : two * 0.20)
      target["SkirtFlare"] = Float(two * 0.65)
    case .spin:
      target["Spin"] = Float(u)
      target["SkirtFlare"] = Float(env * 0.85)
      target["PosY"] = Float(env * 0.22)
    case .tiptoe:
      target["PosY"] = Float(env * 0.18)
      target["Squash"] = Float(env * 0.15)
      target["FootPoint"] = Float(env * 0.75)
    case .doubletake:
      target["AngleX"] = Float(sin(u * 2.0 * .pi) * 0.85)
      target["PosY"] = Float(max(0, sin(u * .pi)) * 0.22)
    case .swagger:
      target["Hip"] = Float(0.75 * env)
      target["AngleY"] = Float(0.28 * env)
      target["Shoulder.\(freeSide)"] = Float(0.45 * env)
    case .run:
      target["PosX"] = Float(sin(u * 2.0 * .pi) * 0.22)
      target["PosY"] = Float(abs(sin(u * 4.0 * .pi)) * 0.34)
      target["Lean"] = Float(sin(u * 2.0 * .pi) * 0.48)
      target["FootLift"] = Float(abs(sin(u * 4.0 * .pi)) * 0.75)
      target["SkirtFlare"] = Float(0.45 + 0.40 * env)
    case .jump:
      let arc = sin(u * .pi)
      target["PosY"] = Float(arc * 0.76)
      target["Squash"] = Float(u < 0.16 ? -0.22 : (u > 0.84 ? -0.22 : arc * 0.24))
      target["SkirtFlare"] = Float(arc * 0.78)
    case .jumpjoy:
      let arc = abs(sin(u * 2.0 * .pi))
      target["PosY"] = Float(arc * 0.82)
      target["Squash"] = Float(arc < 0.15 ? -0.22 : arc * 0.24)
      target["Arm.\(freeSide)"] = Float(-0.92 * env)
      target["SkirtFlare"] = Float(0.40 + arc * 0.55)
    case .wave, .peace, .fist, .hip, .idea:
      let key = "Var.\(action.rawValue)"
      if availableParams.contains(key) {
        let fade = u < 0.15 ? (u / 0.15) : (u > 0.85 ? ((1.0 - u) / 0.15) : 1.0)
        target[key] = Float(fade)
        let armKey = "Arm.\(freeSide)@\(action.rawValue)"
        let forearmKey = "Forearm.\(freeSide)@\(action.rawValue)"
        if availableParams.contains(armKey) { target[armKey] = Float(sin(u * 4.0 * .pi) * 0.45) }
        if availableParams.contains(forearmKey) { target[forearmKey] = Float(cos(u * 4.0 * .pi) * 0.65) }
      }
    }
  }
}

private struct SkinnedVertex {
  var position: SIMD2<Float>
  var uv: SIMD2<Float>
  var opacity: Float
}

private let kCharacterMetalShader = """
#include <metal_stdlib>
using namespace metal;

struct VertexIn {
  float2 position;
  float2 uv;
  float opacity;
};

struct VertexOut {
  float4 position [[position]];
  float2 uv;
  float opacity;
};

vertex VertexOut char_vertex(uint vid [[vertex_id]], const device VertexIn* vertices [[buffer(0)]]) {
  VertexOut out;
  out.position = float4(vertices[vid].position, 0.0, 1.0);
  out.uv = vertices[vid].uv;
  out.opacity = vertices[vid].opacity;
  return out;
}

fragment float4 char_fragment(
  VertexOut in [[stage_in]],
  texture2d<float> atlas [[texture(0)]],
  sampler samp [[sampler(0)]]
) {
  float4 c = atlas.sample(samp, in.uv);
  float a = c.a * in.opacity;
  if (a < 0.002) { discard_fragment(); }
  return float4(c.rgb * a, a);
}
"""

private struct LoadedPoseAssets {
  let evaluator: RigEvaluator
  let texture: MTLTexture
  let atlasWidth: Float
  let atlasHeight: Float
}

/// GPU-accelerated 2D skinned mesh view for rigged AI companion packs (with safe fallback).
final class CharacterMetalNSView: NSView {
  private var metalLayer: CAMetalLayer?
  private var device: MTLDevice?
  private var commandQueue: MTLCommandQueue?
  private var pipeline: MTLRenderPipelineState?
  private var samplerState: MTLSamplerState?
  private var displayLinkTimer: Timer?

  private var pack: InstalledCharacterPack?
  private var loadedPoses: [String: LoadedPoseAssets] = [:]
  private var activeBand: String = "idle"
  private var motion = CompanionMotionDriver()
  private var lastTickTime: CFTimeInterval = CACurrentMediaTime()

  private var heat: Double = 0
  private var overdrive: Double = 0
  private var isActive: Bool = false
  private var animating: Bool = true
  private var targetBand: String = "idle"
  private var fallbackImageView = NSImageView()
  private var hasShownMetalFrame = false
  private var pointerOffset: CGPoint? = nil
  // Reusable GPU & CPU buffers to eliminate per-frame allocations.
  private var vertexBuffers: [MTLBuffer?] = [nil, nil]
  private var vertexBufferIndex: Int = 0
  private var vertexScratch: [SkinnedVertex] = []
  private var transformedScratch: [SIMD2<Float>] = []
  private var loadingBands: Set<String> = []
  private var idleTickAccumulator: Double = 0
  private var lastTimerFire: CFTimeInterval = CACurrentMediaTime()

  override init(frame frameRect: NSRect) {
    super.init(frame: frameRect)
    wantsLayer = true
    setupFallbackView()
    setupMetal()
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    wantsLayer = true
    setupFallbackView()
    setupMetal()
  }

  deinit {
    displayLinkTimer?.invalidate()
  }

  private func setupFallbackView() {
    fallbackImageView.imageScaling = .scaleProportionallyUpOrDown
    fallbackImageView.imageAlignment = .alignBottom
    fallbackImageView.frame = bounds
    fallbackImageView.autoresizingMask = [.width, .height]
    addSubview(fallbackImageView)
  }

  private func setupMetal() {
    guard let dev = MTLCreateSystemDefaultDevice(),
          let queue = dev.makeCommandQueue(),
          let lib = try? dev.makeLibrary(source: kCharacterMetalShader, options: nil),
          let vfn = lib.makeFunction(name: "char_vertex"),
          let ffn = lib.makeFunction(name: "char_fragment") else {
      return
    }
    let desc = MTLRenderPipelineDescriptor()
    desc.vertexFunction = vfn
    desc.fragmentFunction = ffn
    desc.colorAttachments[0].pixelFormat = .bgra8Unorm
    desc.colorAttachments[0].isBlendingEnabled = true
    desc.colorAttachments[0].rgbBlendOperation = .add
    desc.colorAttachments[0].alphaBlendOperation = .add
    desc.colorAttachments[0].sourceRGBBlendFactor = .one
    desc.colorAttachments[0].sourceAlphaBlendFactor = .one
    desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
    desc.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

    guard let pso = try? dev.makeRenderPipelineState(descriptor: desc) else { return }
    let sDesc = MTLSamplerDescriptor()
    sDesc.minFilter = .linear
    sDesc.magFilter = .linear
    sDesc.mipFilter = .linear
    sDesc.sAddressMode = .clampToEdge
    sDesc.tAddressMode = .clampToEdge
    guard let samp = dev.makeSamplerState(descriptor: sDesc) else { return }

    let mLayer = CAMetalLayer()
    mLayer.device = dev
    mLayer.pixelFormat = .bgra8Unorm
    mLayer.framebufferOnly = true
    mLayer.isOpaque = false
    mLayer.backgroundColor = NSColor.clear.cgColor
    mLayer.contentsScale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    layer?.addSublayer(mLayer)

    self.device = dev
    self.commandQueue = queue
    self.pipeline = pso
    self.samplerState = samp
    self.metalLayer = mLayer
    startTimer()
  }

  override func layout() {
    super.layout()
    let scale = window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    metalLayer?.frame = bounds
    metalLayer?.contentsScale = scale
    metalLayer?.drawableSize = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    layout()
  }

  func configure(
    pack: InstalledCharacterPack,
    heat: Double,
    overdrive: Double,
    isActive: Bool,
    animating: Bool,
    band: String
  ) {
    self.heat = heat
    self.overdrive = overdrive
    self.isActive = isActive
    self.animating = animating
    self.targetBand = band

    if self.pack?.id != pack.id || self.pack?.manifest.packVersion != pack.manifest.packVersion {
      self.pack = pack
      self.loadedPoses.removeAll()
      self.loadingBands.removeAll()
      self.activeBand = "idle"
      self.hasShownMetalFrame = false
      self.fallbackImageView.isHidden = false
      self.fallbackImageView.image = CharacterPackStore.loadThumbnail(from: pack.previewURL, maxPixelSize: 320)
      loadPoseAsync(band: "idle", pack: pack)
    }
    if band != "idle" && loadedPoses[band] == nil, let currentPack = self.pack {
      loadPoseAsync(band: band, pack: currentPack)
    }
    if !hasShownMetalFrame {
      renderFrame()
    }
  }

  private func loadPoseAsync(band: String, pack: InstalledCharacterPack) {
    guard let dev = device,
          loadedPoses[band] == nil,
          !loadingBands.contains(band),
          let poseURL = pack.poseURL(forBand: band) else { return }
    loadingBands.insert(band)
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let assets: LoadedPoseAssets? = autoreleasepool {
        let rigURL = poseURL.appendingPathComponent("rig.json")
        let atlasURL = poseURL.appendingPathComponent("atlas.png")
        guard let data = try? Data(contentsOf: rigURL),
              let doc = try? JSONDecoder().decode(RigDocument.self, from: data),
              let imgSource = CGImageSourceCreateWithURL(atlasURL as CFURL, nil),
              let cgImg = CGImageSourceCreateImageAtIndex(imgSource, 0, nil),
              let tex = Self.makeTexture(device: dev, image: cgImg) else {
          return nil
        }
        let eval = RigEvaluator(doc: doc)
        return LoadedPoseAssets(
          evaluator: eval,
          texture: tex,
          atlasWidth: Float(cgImg.width),
          atlasHeight: Float(cgImg.height)
        )
      }
      DispatchQueue.main.async {
        guard let self = self else { return }
        self.loadingBands.remove(band)
        guard self.pack?.id == pack.id, let assets = assets else { return }
        self.loadedPoses[band] = assets
        self.evictUnusedPoses()
        if !self.hasShownMetalFrame {
          self.renderFrame()
        }
      }
    }
  }

  private func evictUnusedPoses() {
    let keep: Set<String> = ["idle", activeBand, targetBand]
    if loadedPoses.count > 2 {
      for key in Array(loadedPoses.keys) where !keep.contains(key) {
        loadedPoses.removeValue(forKey: key)
      }
    }
  }

  private static func makeTexture(device: MTLDevice, image: CGImage) -> MTLTexture? {
    let w = image.width
    let h = image.height
    guard w > 0, h > 0 else { return nil }
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
    guard let ctx = CGContext(
      data: &bytes,
      width: w,
      height: h,
      bitsPerComponent: 8,
      bytesPerRow: w * 4,
      space: colorSpace,
      bitmapInfo: bitmapInfo
    ) else { return nil }
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    // Un-premultiply so straight-alpha shader samples cleanly without dark fringes.
    for i in stride(from: 0, to: bytes.count, by: 4) {
      let a = bytes[i + 3]
      if a > 0 && a < 255 {
        let inv = 255.0 / Float(a)
        bytes[i] = UInt8(min(255, Int(Float(bytes[i]) * inv + 0.5)))
        bytes[i + 1] = UInt8(min(255, Int(Float(bytes[i + 1]) * inv + 0.5)))
        bytes[i + 2] = UInt8(min(255, Int(Float(bytes[i + 2]) * inv + 0.5)))
      }
    }
    let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: w, height: h, mipmapped: false)
    desc.usage = [.shaderRead]
    guard let tex = device.makeTexture(descriptor: desc) else { return nil }
    tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: bytes, bytesPerRow: w * 4)
    return tex
  }

  private func startTimer() {
    displayLinkTimer?.invalidate()
    let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
      guard let self = self, self.animating else { return }
      guard let win = self.window, win.isVisible, win.occlusionState.contains(.visible) else { return }
      let now = CACurrentMediaTime()
      let step = now - self.lastTimerFire
      self.lastTimerFire = now
      // Throttle smoothly to 10 FPS when idle (breathing only), 30 FPS when active.
      if !self.isActive {
        self.idleTickAccumulator += step
        if self.idleTickAccumulator < (1.0 / 10.0) { return }
        self.idleTickAccumulator = 0
      } else {
        self.idleTickAccumulator = 0
      }
      self.renderFrame()
    }
    timer.tolerance = 0.008
    RunLoop.main.add(timer, forMode: .common)
    displayLinkTimer = timer
  }

  private func renderFrame() {
    guard let mLayer = metalLayer,
          let dev = device,
          let queue = commandQueue,
          let pso = pipeline,
          let samp = samplerState,
          let pose = loadedPoses[activeBand] ?? loadedPoses["idle"],
          bounds.width > 4, bounds.height > 4 else {
      return
    }
    let now = CACurrentMediaTime()
    let dt = min(0.05, max(0.001, now - lastTickTime))
    lastTickTime = now

    if let win = window {
      let screenPt = NSEvent.mouseLocation
      let local = convert(win.convertPoint(fromScreen: screenPt), from: nil)
      let nx = (local.x - bounds.midX) / max(1, bounds.width)
      let ny = (local.y - bounds.midY) / max(1, bounds.height)
      if abs(nx) < 1.8 && abs(ny) < 1.8 {
        pointerOffset = CGPoint(x: nx, y: ny)
      } else {
        pointerOffset = nil
      }
    }

    let activeEval = (loadedPoses[activeBand] ?? pose).evaluator
    let targetReady = loadedPoses[targetBand] != nil
    var motionState = motion.nextFrame(
      time: now,
      dt: animating ? dt : 0,
      heat: heat,
      overdrive: overdrive,
      isActive: isActive,
      band: targetBand,
      targetPoseReady: targetReady,
      availableParams: activeEval.availableParamIDs,
      objectSide: activeEval.objectSide,
      pointerOffset: pointerOffset
    )
    if motionState.swapNeeded, let next = motionState.pendingBand, loadedPoses[next] != nil {
      activeBand = next
      evictUnusedPoses()
    }
    let eval = (loadedPoses[activeBand] ?? pose).evaluator
    let drawPose = loadedPoses[activeBand] ?? pose
    eval.stepPhysics(
      params: &motionState.params,
      dt: Float(animating ? dt : 0.016),
      time: now,
      windStrength: motionState.params["Wind"] ?? 0.2
    )
    let worlds = eval.computeWorldMatrices(params: motionState.params)

    // Agent Speed §6 feet-anchored median scale alignment relative to idle pose.
    let ch = eval.canvasHeight
    var poseScale: Float = 1.0
    if let idleEval = loadedPoses["idle"]?.evaluator, activeBand != "idle" {
      let idleF2F = max(1, idleEval.feetPoint.y - idleEval.faceCenterY)
      let poseF2F = max(1, eval.feetPoint.y - eval.faceCenterY)
      let r1 = idleF2F / poseF2F
      let r2 = idleEval.faceDiag / max(1, eval.faceDiag)
      let r3 = idleEval.torsoLength / max(1, eval.torsoLength)
      let sorted = [r1, r2, r3].sorted()
      poseScale = max(0.65, min(1.55, sorted[1]))
    }
    let baseScale: Float = 1.88 / max(1, (loadedPoses["idle"]?.evaluator.canvasHeight ?? ch))
    let fitScale = baseScale * poseScale
    let anchorFeetX = eval.feetPoint.x
    let anchorFeetY = eval.feetPoint.y
    let ndcFeetY: Float = -0.94
    vertexScratch.removeAll(keepingCapacity: true)
    if vertexScratch.capacity < 16_000 { vertexScratch.reserveCapacity(16_000) }

    let invAtlasW = 1.0 / max(1, drawPose.atlasWidth)
    let invAtlasH = 1.0 / max(1, drawPose.atlasHeight)

    for part in eval.parts {
      let op = eval.partOpacity(name: part.name, params: motionState.params)
      if op < 0.002 { continue }
      let vCount = part.vertices.count / 2
      guard vCount > 0, part.uv.count >= vCount * 2 else { continue }
      transformedScratch.removeAll(keepingCapacity: true)
      if transformedScratch.capacity < vCount { transformedScratch.reserveCapacity(vCount) }
      for vIdx in 0..<vCount {
        let p = eval.skinVertex(part, vertexIndex: vIdx, worlds: worlds)
        transformedScratch.append(SIMD2<Float>((p.x - anchorFeetX) * fitScale, ndcFeetY + (anchorFeetY - p.y) * fitScale))
      }
      let tris = part.triangles
      let uvArr = part.uv
      var tIdx = 0
      let tLimit = tris.count - 2
      while tIdx < tLimit {
        let i0 = tris[tIdx]
        let i1 = tris[tIdx + 1]
        let i2 = tris[tIdx + 2]
        if i0 >= 0 && i0 < vCount && i1 >= 0 && i1 < vCount && i2 >= 0 && i2 < vCount {
          vertexScratch.append(SkinnedVertex(position: transformedScratch[i0], uv: SIMD2<Float>(uvArr[i0 * 2] * invAtlasW, uvArr[i0 * 2 + 1] * invAtlasH), opacity: op))
          vertexScratch.append(SkinnedVertex(position: transformedScratch[i1], uv: SIMD2<Float>(uvArr[i1 * 2] * invAtlasW, uvArr[i1 * 2 + 1] * invAtlasH), opacity: op))
          vertexScratch.append(SkinnedVertex(position: transformedScratch[i2], uv: SIMD2<Float>(uvArr[i2 * 2] * invAtlasW, uvArr[i2 * 2 + 1] * invAtlasH), opacity: op))
        }
        tIdx += 3
      }
    }

    guard !vertexScratch.isEmpty,
          let drawable = mLayer.nextDrawable(),
          let cmd = queue.makeCommandBuffer() else { return }

    let byteLen = vertexScratch.count * MemoryLayout<SkinnedVertex>.stride
    let slot = vertexBufferIndex & 1
    vertexBufferIndex &+= 1
    if vertexBuffers[slot] == nil || (vertexBuffers[slot]?.length ?? 0) < byteLen {
      let allocLen = max(byteLen, byteLen + (byteLen / 4))
      vertexBuffers[slot] = dev.makeBuffer(length: allocLen, options: .storageModeShared)
    }
    guard let vb = vertexBuffers[slot] else { return }
    vertexScratch.withUnsafeBytes { raw in
      if let base = raw.baseAddress {
        memcpy(vb.contents(), base, byteLen)
      }
    }

    let rpd = MTLRenderPassDescriptor()
    rpd.colorAttachments[0].texture = drawable.texture
    rpd.colorAttachments[0].loadAction = .clear
    rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    rpd.colorAttachments[0].storeAction = .store

    guard let enc = cmd.makeRenderCommandEncoder(descriptor: rpd) else { return }
    enc.setRenderPipelineState(pso)
    enc.setFragmentTexture(drawPose.texture, index: 0)
    enc.setFragmentSamplerState(samp, index: 0)
    enc.setVertexBuffer(vb, offset: 0, index: 0)
    enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertexScratch.count)
    enc.endEncoding()
    cmd.present(drawable)
    cmd.commit()

    if !hasShownMetalFrame {
      hasShownMetalFrame = true
      fallbackImageView.isHidden = true
    }
  }
}

struct CharacterRigView: NSViewRepresentable {
  let pack: InstalledCharacterPack
  let heat: Double
  let overdrive: Double
  let isActive: Bool
  let animating: Bool
  let band: String

  func makeNSView(context: Context) -> CharacterMetalNSView {
    let view = CharacterMetalNSView()
    view.configure(pack: pack, heat: heat, overdrive: overdrive, isActive: isActive, animating: animating, band: band)
    return view
  }

  func updateNSView(_ nsView: CharacterMetalNSView, context: Context) {
    nsView.configure(pack: pack, heat: heat, overdrive: overdrive, isActive: isActive, animating: animating, band: band)
  }
}
