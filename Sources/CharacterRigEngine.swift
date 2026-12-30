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
  let torsoLength: Float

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
    } else {
      self.faceCenterY = self.canvasHeight * 0.14
    }
    self.torsoLength = max(40, doc.landmarks?.torsoLength ?? (self.canvasHeight * 0.22))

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

/// Procedural speed-reactive animation parameters (breathing, dancing, blinking, gaze, spin swap).
struct CompanionMotionDriver {
  private var blinkTimer: Double = 2.6
  private var blinkElapsed: Double = -1
  private var talkTimer: Double = 0
  private var lastBand: String = "idle"
  private var spinProgress: Double = -1

  mutating func nextFrame(
    time: Double,
    dt: Double,
    heat: Double,
    overdrive: Double,
    isActive: Bool,
    band: String,
    pointerOffset: CGPoint?
  ) -> (params: [String: Float], swapNeeded: Bool, pendingBand: String?) {
    var p: [String: Float] = [:]
    let h = Float(max(0, min(1, heat)))
    let ov = Float(max(0, min(1, overdrive)))
    let tempo = isActive ? (1.6 + Double(h) * 3.8 + Double(ov) * 1.8) : 0.85

    // Breathing & lively speed-reactive body motion.
    p["Breath"] = Float(sin(time * (isActive ? 2.4 + Double(h) * 2.5 : 1.35)) * 0.5 + 0.5)
    p["BodySway"] = Float(sin(time * tempo * 0.55) * (isActive ? (0.18 + Double(h) * 0.55) : 0.08))
    p["BodyAngleZ"] = Float(sin(time * tempo * 0.55 + 0.4) * (isActive ? (0.14 + Double(h) * 0.46) : 0.06))
    p["Hip"] = Float(sin(time * tempo * 1.1) * (isActive ? (0.12 + Double(h) * 0.45) : 0.04))
    p["PosY"] = isActive ? Float(abs(sin(time * tempo * 1.1)) * (0.04 + Double(h) * 0.24)) : 0
    p["Squash"] = isActive ? Float(-cos(time * tempo * 2.2) * (0.04 + Double(h) * 0.16)) : Float(sin(time * 1.3) * 0.02)
    p["Lean"] = Float(sin(time * tempo * 0.55) * (isActive ? (0.10 + Double(h) * 0.35) : 0.03))
    p["Wind"] = Float(isActive ? (0.25 + Double(h) * 0.65) : 0.12)

    // Head drift + cursor gaze.
    let lookX = Float(max(-1, min(1, (pointerOffset?.x ?? 0) * 1.25)))
    let lookY = Float(max(-1, min(1, (pointerOffset?.y ?? 0) * 1.25)))
    p["AngleX"] = Float(sin(time * tempo * 0.35) * 0.14) + lookX * 0.65
    p["AngleY"] = Float(cos(time * tempo * 0.28) * 0.10) - lookY * 0.45
    p["AngleZ"] = Float(sin(time * tempo * 0.55 + 0.9) * (isActive ? (0.16 + Double(h) * 0.42) : 0.08))
    p["EyeBallX"] = lookX * 0.85
    p["EyeBallY"] = lookY * 0.85

    // Natural blinks (close 0.07s, hold 0.04s, open 0.09s).
    blinkTimer -= dt
    if blinkTimer <= 0 && blinkElapsed < 0 {
      blinkElapsed = 0
      blinkTimer = 2.4 + Double((Int(time * 137) & 31)) / 12.0
    }
    var eyeOpen: Float = 1.0
    if blinkElapsed >= 0 {
      blinkElapsed += dt
      if blinkElapsed < 0.07 {
        eyeOpen = Float(1.0 - blinkElapsed / 0.07)
      } else if blinkElapsed < 0.11 {
        eyeOpen = 0
      } else if blinkElapsed < 0.20 {
        eyeOpen = Float((blinkElapsed - 0.11) / 0.09)
      } else {
        blinkElapsed = -1
        eyeOpen = 1.0
      }
    }
    p["EyeOpen.left"] = eyeOpen
    p["EyeOpen.right"] = eyeOpen
    p["Var.gaze-closed"] = eyeOpen < 0.45 ? 1.0 : 0.0

    // Expression & light lip-flap while actively generating.
    if isActive {
      p["Var.expr-excited"] = h > 0.72 ? 1.0 : 0.0
      p["Var.expr-smile"] = h <= 0.72 ? 1.0 : 0.0
      talkTimer += dt
      let phase = (talkTimer * (3.2 + Double(h) * 2.5)).truncatingRemainder(dividingBy: 3.0)
      if phase < 0.45 {
        p["Var.mouth-a"] = 1.0
      } else if phase < 0.75 {
        p["Var.mouth-o"] = 1.0
      }
    }

    // Subtle edge-on spin transition when speed band changes.
    var swapNeeded = false
    var pendingBand: String? = nil
    if band != lastBand && spinProgress < 0 {
      spinProgress = 0
      pendingBand = band
    }
    if spinProgress >= 0 {
      let prev = spinProgress
      spinProgress += dt
      if prev < 0.20 && spinProgress >= 0.20 {
        swapNeeded = true
        lastBand = band
        p["Spin"] = 0.75
      } else if spinProgress < 0.20 {
        let k = spinProgress / 0.20
        p["Spin"] = Float(0.25 * k * k)
      } else if spinProgress < 0.52 {
        let k = (spinProgress - 0.20) / 0.32
        let easeOut = 1.0 - pow(1.0 - k, 3.0)
        p["Spin"] = Float(0.75 + 0.25 * easeOut)
        p["SkirtFlare"] = Float((1.0 - easeOut) * 0.45)
      } else {
        spinProgress = -1
        p["Spin"] = 0
      }
    }
    return (p, swapNeeded, pendingBand ?? (band != lastBand ? band : nil))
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
      self.activeBand = "idle"
      self.hasShownMetalFrame = false
      self.fallbackImageView.isHidden = false
      self.fallbackImageView.image = NSImage(contentsOf: pack.previewURL)
      loadPoseAsync(band: "idle", pack: pack)
    }
    if loadedPoses[band] == nil, let currentPack = self.pack {
      loadPoseAsync(band: band, pack: currentPack)
    }
    renderFrame()
  }

  private func loadPoseAsync(band: String, pack: InstalledCharacterPack) {
    guard let dev = device, let poseURL = pack.poseURL(forBand: band) else { return }
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let rigURL = poseURL.appendingPathComponent("rig.json")
      let atlasURL = poseURL.appendingPathComponent("atlas.png")
      guard let data = try? Data(contentsOf: rigURL),
            let doc = try? JSONDecoder().decode(RigDocument.self, from: data),
            let imgSource = CGImageSourceCreateWithURL(atlasURL as CFURL, nil),
            let cgImg = CGImageSourceCreateImageAtIndex(imgSource, 0, nil),
            let tex = Self.makeTexture(device: dev, image: cgImg) else {
        return
      }
      let eval = RigEvaluator(doc: doc)
      let assets = LoadedPoseAssets(
        evaluator: eval,
        texture: tex,
        atlasWidth: Float(cgImg.width),
        atlasHeight: Float(cgImg.height)
      )
      DispatchQueue.main.async {
        guard let self = self, self.pack?.id == pack.id else { return }
        self.loadedPoses[band] = assets
        self.renderFrame()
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
      self.renderFrame()
    }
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

    var motionState = motion.nextFrame(
      time: now,
      dt: animating ? dt : 0,
      heat: heat,
      overdrive: overdrive,
      isActive: isActive,
      band: targetBand,
      pointerOffset: pointerOffset
    )
    if motionState.swapNeeded, let next = motionState.pendingBand, loadedPoses[next] != nil {
      activeBand = next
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

    // Fit full canvas cleanly inside view (feet pinned near bottom edge).
    let cw = eval.canvasWidth
    let ch = eval.canvasHeight
    let fitScale: Float = 1.92 / max(cw, ch)
    var vertices: [SkinnedVertex] = []
    vertices.reserveCapacity(18_000)

    for part in eval.parts {
      let op = eval.partOpacity(name: part.name, params: motionState.params)
      if op < 0.002 { continue }
      let vCount = part.vertices.count / 2
      guard vCount > 0, part.uv.count >= vCount * 2 else { continue }
      var transformed = Array(repeating: SIMD2<Float>(0, 0), count: vCount)
      for vIdx in 0..<vCount {
        let p = eval.skinVertex(part, vertexIndex: vIdx, worlds: worlds)
        let ndcX = (p.x - cw * 0.5) * fitScale
        let ndcY = (ch * 0.5 - p.y) * fitScale - 0.02
        transformed[vIdx] = SIMD2<Float>(ndcX, ndcY)
      }
      for tIdx in stride(from: 0, to: part.triangles.count - 2, by: 3) {
        let i0 = part.triangles[tIdx]
        let i1 = part.triangles[tIdx + 1]
        let i2 = part.triangles[tIdx + 2]
        guard i0 >= 0 && i0 < vCount, i1 >= 0 && i1 < vCount, i2 >= 0 && i2 < vCount else { continue }
        for vi in [i0, i1, i2] {
          let u = part.uv[vi * 2] / max(1, drawPose.atlasWidth)
          let v = part.uv[vi * 2 + 1] / max(1, drawPose.atlasHeight)
          vertices.append(SkinnedVertex(position: transformed[vi], uv: SIMD2<Float>(u, v), opacity: op))
        }
      }
    }

    guard !vertices.isEmpty,
          let drawable = mLayer.nextDrawable(),
          let cmd = queue.makeCommandBuffer() else { return }

    let rpd = MTLRenderPassDescriptor()
    rpd.colorAttachments[0].texture = drawable.texture
    rpd.colorAttachments[0].loadAction = .clear
    rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
    rpd.colorAttachments[0].storeAction = .store

    guard let enc = cmd.makeRenderCommandEncoder(descriptor: rpd) else { return }
    enc.setRenderPipelineState(pso)
    enc.setFragmentTexture(drawPose.texture, index: 0)
    enc.setFragmentSamplerState(samp, index: 0)
    let byteLen = vertices.count * MemoryLayout<SkinnedVertex>.stride
    if let vb = dev.makeBuffer(bytes: vertices, length: byteLen, options: .storageModeShared) {
      enc.setVertexBuffer(vb, offset: 0, index: 0)
      enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: vertices.count)
    }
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
