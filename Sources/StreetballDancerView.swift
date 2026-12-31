import SwiftUI

struct StreetballDancerView: View {
  let heat: Double
  let accent: Color
  let valueText: String
  let unitText: String
  var animating: Bool = true
  var isActive: Bool = false
  var intensity: Double = 1.0
  var overdrive: Double = 0
  var staticPhase: Double? = nil

  @Environment(\.colorScheme) private var colorScheme
  @State private var clock = StreetballPhaseClock()

  private var isDark: Bool { colorScheme == .dark }
  private var shouldAnimate: Bool { staticPhase == nil && animating }

  var body: some View {
    GeometryReader { geo in
      let s = min(geo.size.width, geo.size.height)
      let dark = isDark
      let freshAccent = HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: dark, overdrive: overdrive)
      let labelScale = max(0.56, min(1.85, s / 168.0))

      TimelineView(.animation(minimumInterval: isActive ? 1.0 / 30.0 : 1.0 / 10.0, paused: !shouldAnimate)) { timeline in
        let phase = currentPhase(at: timeline.date.timeIntervalSinceReferenceDate)
        ZStack {
          Circle()
            .fill(
              LinearGradient(
                colors: dark
                  ? [Color(red: 0.12, green: 0.14, blue: 0.19), Color(red: 0.06, green: 0.07, blue: 0.10)]
                  : [Color(red: 0.96, green: 0.97, blue: 0.995), Color(red: 0.90, green: 0.92, blue: 0.96)],
                startPoint: .top,
                endPoint: .bottom
              )
            )
            .shadow(color: freshAccent.opacity(dark ? (isActive ? 0.34 : 0.14) : (isActive ? 0.18 : 0.08)), radius: 11, y: 2)

          Canvas { ctx, size in
            let renderer = CrossoverBetweenLegsRenderer(
              ctx: ctx,
              size: size,
              heat: max(0, min(1, heat)),
              overdrive: max(0, min(1, overdrive)),
              isActive: isActive,
              isDark: dark,
              intensity: max(0, intensity),
              accent: freshAccent,
              cycle: phase
            )
            renderer.draw()
          }
          .clipShape(Circle())
          .allowsHitTesting(false)

          Circle()
            .stroke(dark ? Color.white.opacity(0.18) : Color.black.opacity(0.10), lineWidth: 1.05)
            .allowsHitTesting(false)

          VStack {
            HStack(spacing: 3 * labelScale) {
              Text(valueText)
                .font(.system(size: 12.8 * labelScale, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(dark ? Color.white : Color(white: 0.10))
              Text(unitText)
                .font(.system(size: 7.0 * labelScale, weight: .semibold, design: .monospaced))
                .foregroundStyle(dark ? Color.white.opacity(0.76) : Color(white: 0.34))
            }
            .padding(.horizontal, 7.2 * labelScale)
            .padding(.vertical, 1.8 * labelScale)
            .background(Capsule().fill(dark ? Color.black.opacity(0.56) : Color.white.opacity(0.88)))
            .overlay(Capsule().stroke(freshAccent.opacity(dark ? 0.45 : 0.36), lineWidth: 0.75))
            .padding(.top, 9 * labelScale)
            Spacer()
          }
          .allowsHitTesting(false)
        }
        .frame(width: geo.size.width, height: geo.size.height)
      }
    }
  }

  private func currentPhase(at now: Double) -> Double {
    if let staticPhase { return staticPhase }
    clock.advance(to: now, heat: heat, overdrive: overdrive, isActive: isActive, animating: animating)
    return clock.cyclePhase
  }
}

private struct CrossoverBetweenLegsRenderer {
  let ctx: GraphicsContext
  let size: CGSize
  let heat: Double
  let overdrive: Double
  let isActive: Bool
  let isDark: Bool
  let intensity: Double
  let accent: Color
  let cycle: Double

  private var c: CGPoint { CGPoint(x: size.width * 0.5, y: size.height * 0.5) }
  private var s: CGFloat { min(size.width, size.height) }
  private var floorY: CGFloat { c.y + s * 0.32 }
  private var orangeHot: Color { Color(red: 0.93, green: 0.44, blue: 0.21) }
  private var orangeLit: Color { Color(red: 1.0, green: 0.69, blue: 0.38) }

  private typealias Pose = StreetballMotion.Pose

  func draw() {
    drawStageBackdrop()
    drawSpeedArc()

    // Keep joints, ball radius and floor contacts in the same coordinate space at every orb size.
    var stage = ctx
    let scale = s / 248
    stage.translateBy(x: c.x - 87 * scale, y: floorY - StreetballMotion.floorY * scale)
    stage.scaleBy(x: scale, y: scale)
    let pose = StreetballMotion.pose(cycle: cycle)
    drawPlayer(stage, pose)
  }

  private func drawStageBackdrop() {
    // Warm wooden studio floor band
    let floorRect = CGRect(x: 0, y: floorY - s * 0.018, width: size.width, height: size.height - (floorY - s * 0.018))
    ctx.fill(
      Path(floorRect),
      with: .linearGradient(
        Gradient(colors: isDark
          ? [Color(red: 0.17, green: 0.15, blue: 0.14), Color(red: 0.10, green: 0.09, blue: 0.08)]
          : [Color(red: 0.89, green: 0.85, blue: 0.80), Color(red: 0.83, green: 0.78, blue: 0.72)]),
        startPoint: CGPoint(x: c.x, y: floorRect.minY),
        endPoint: CGPoint(x: c.x, y: floorRect.maxY)
      )
    )

    // Clean diagonal sky-blue wall stripe on left
    var stripe = Path()
    stripe.move(to: CGPoint(x: 0, y: c.y - s * 0.09))
    stripe.addLine(to: CGPoint(x: s * 0.08, y: c.y - s * 0.09))
    stripe.addLine(to: CGPoint(x: s * 0.36, y: floorY - s * 0.018))
    stripe.addLine(to: CGPoint(x: s * 0.23, y: floorY - s * 0.018))
    stripe.closeSubpath()
    ctx.fill(
      stripe,
      with: .color(isDark ? Color(red: 0.22, green: 0.56, blue: 0.74).opacity(0.45) : Color(red: 0.52, green: 0.80, blue: 0.92).opacity(0.75))
    )

    // Subtle right studio window bloom
    let winGlow = CGRect(x: c.x + s * 0.16, y: c.y - s * 0.38, width: s * 0.34, height: s * 0.34)
    ctx.fill(
      Path(roundedRect: winGlow, cornerRadius: s * 0.09),
      with: .radialGradient(
        Gradient(colors: [(isDark ? accent : Color.white).opacity(isDark ? 0.15 : 0.72), .clear]),
        center: CGPoint(x: winGlow.midX, y: winGlow.midY),
        startRadius: s * 0.02,
        endRadius: s * 0.24
      )
    )

  }

  private func drawSpeedArc() {
    let r = s * 0.5 - max(3.2, s * 0.025)
    let lw = max(2.1, s * 0.021)
    var track = Path()
    track.addArc(center: c, radius: r, startAngle: .degrees(135), endAngle: .degrees(405), clockwise: false)
    ctx.stroke(track, with: .color(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)), style: StrokeStyle(lineWidth: lw, lineCap: .round))
    let frac = max(isActive ? 0.04 : 0.02, min(1.0, heat))
    var arc = Path()
    arc.addArc(center: c, radius: r, startAngle: .degrees(135), endAngle: .degrees(135 + 270 * frac), clockwise: false)
    let arcCol = overdrive > 0.12 ? Color(red: 1.0, green: 0.36, blue: 0.28) : accent
    ctx.stroke(arc, with: .color(arcCol), style: StrokeStyle(lineWidth: lw, lineCap: .round))
  }

  private func drawPlayer(_ stage: GraphicsContext, _ pose: Pose) {
    let floor = StreetballMotion.floorY
    let shadow = CGRect(x: pose.hip.x - 46, y: floor - 4, width: 92, height: 10)
    stage.fill(Path(ellipseIn: shadow), with: .color(.black.opacity(isDark ? 0.36 : 0.13)))
    let height = (floor - pose.ballPos.y - StreetballMotion.radius) / 90
    let width = 26 - height * 13
    let contact = CGRect(x: pose.ballPos.x - width / 2, y: floor - 2, width: width, height: 4)
    stage.fill(Path(ellipseIn: contact), with: .color(.black.opacity(0.30 - 0.22 * height)))

    drawLeg(stage, left: !pose.frontLegIsLeft, pose: pose)
    if pose.ballBetweenLegs { drawBall(stage, pose) }
    drawLeg(stage, left: pose.frontLegIsLeft, pose: pose)
    drawTorso(stage, pose)
    if !pose.ballBetweenLegs { drawBall(stage, pose) }
    drawArms(stage, pose)
    drawHead(stage, pose)
  }

  private func limb(_ stage: GraphicsContext, _ start: CGPoint, _ end: CGPoint,
                    _ a: CGFloat, _ b: CGFloat, _ color: Color) {
    let dx = end.x - start.x, dy = end.y - start.y
    let len = max(0.001, hypot(dx, dy))
    let nx = -dy / len, ny = dx / len
    var path = Path()
    path.move(to: CGPoint(x: start.x + nx * a, y: start.y + ny * a))
    path.addLine(to: CGPoint(x: end.x + nx * b, y: end.y + ny * b))
    path.addLine(to: CGPoint(x: end.x - nx * b, y: end.y - ny * b))
    path.addLine(to: CGPoint(x: start.x - nx * a, y: start.y - ny * a))
    path.closeSubpath()
    // Fill the caps separately: the winding of an ellipse can cancel the limb at a joint.
    stage.fill(path, with: .color(color))
    for (pt, radius) in [(start, a), (end, b)] {
      let joint = CGRect(x: pt.x - radius, y: pt.y - radius, width: 2 * radius, height: 2 * radius)
      stage.fill(Path(ellipseIn: joint), with: .color(color))
    }
  }

  private func drawLeg(_ stage: GraphicsContext, left: Bool, pose: Pose) {
    let sign: CGFloat = left ? -1 : 1
    let hip = CGPoint(x: pose.hip.x + 7 * sign, y: pose.hip.y)
    let knee = left ? pose.lKnee : pose.rKnee
    let ankle = left ? pose.lFoot : pose.rFoot
    let depth = sin((cycle - 0.225) * 2 * .pi) * (left ? 1 : -1)
    let gray = 0.50 + 0.08 * tanh(depth * 3)
    let pants = Color(red: gray, green: gray, blue: gray + 0.035)
    limb(stage, hip, knee, 9.5, 7.1, pants)
    limb(stage, knee, ankle, 7.1, 5.7, pants)
    limb(stage, CGPoint(x: knee.x + 3, y: knee.y + 1),
         CGPoint(x: ankle.x + 3, y: ankle.y - 2), 1.3, 0.8, .black.opacity(0.11))
    var fold = Path()
    fold.move(to: CGPoint(x: knee.x - 5, y: knee.y + 2))
    fold.addQuadCurve(to: CGPoint(x: knee.x + 5, y: knee.y - 2), control: CGPoint(x: knee.x + 1, y: knee.y - 2))
    stage.stroke(fold, with: .color(.black.opacity(0.16)), lineWidth: 1.2)
    let lift = max(0, 152 - ankle.y)
    var shoe = stage
    shoe.translateBy(x: ankle.x, y: ankle.y)
    // Roll over the toe until the whole foot leaves the floor for the hop.
    let toeAngle = asin(min(1, (5 + lift) / hypot(14.0, 5.0))) - atan2(5.0, 14.0)
    shoe.rotate(by: .radians(sign * min(0.97, toeAngle)))
    var boot = Path()
    boot.move(to: CGPoint(x: -sign * 5, y: -4))
    boot.addLine(to: CGPoint(x: sign * 4, y: -4))
    boot.addQuadCurve(to: CGPoint(x: sign * 14, y: 5), control: CGPoint(x: sign * 15, y: 0))
    boot.addLine(to: CGPoint(x: -sign * 5, y: 6))
    boot.closeSubpath()
    shoe.fill(boot, with: .color(Color(white: 0.115)))
    shoe.stroke(boot, with: .color(.white.opacity(0.22)), lineWidth: 0.7)
  }

  private let knit = Color(red: 0.085, green: 0.09, blue: 0.13)
  private let skin = Color(red: 0.97, green: 0.81, blue: 0.71)

  private func drawTorso(_ stage: GraphicsContext, _ pose: Pose) {
    let hip = pose.hip, l = pose.lShoulder, r = pose.rShoulder
    stage.fill(Path(ellipseIn: CGRect(x: hip.x - 16, y: hip.y - 6, width: 32, height: 15)),
               with: .color(Color(white: 0.49)))
    limb(stage, pose.chest, pose.head, 7, 5, knit)
    var shirt = Path()
    shirt.move(to: CGPoint(x: l.x - 3, y: l.y - 2))
    shirt.addQuadCurve(to: CGPoint(x: r.x + 3, y: r.y - 2),
                       control: CGPoint(x: pose.chest.x, y: pose.chest.y - 12))
    shirt.addLine(to: CGPoint(x: hip.x + 15, y: hip.y))
    shirt.addQuadCurve(to: CGPoint(x: hip.x - 15, y: hip.y), control: CGPoint(x: hip.x, y: hip.y + 3))
    shirt.closeSubpath()
    stage.fill(shirt, with: .color(knit))
    stage.stroke(shirt, with: .color(.white.opacity(0.16)), lineWidth: 0.8)
    for side in [-1.0, 1.0] {
      let shoulder = side < 0 ? l : r
      let start = CGPoint(x: shoulder.x - side * 6, y: shoulder.y - 3.5)
      let end = CGPoint(x: hip.x + side * 10, y: hip.y)
      var strap = Path()
      strap.move(to: start)
      strap.addQuadCurve(to: end, control: CGPoint(x: (start.x + end.x) / 2 + side * 2,
                                                  y: (start.y + end.y) / 2))
      stage.stroke(strap, with: .color(Color(white: 0.92)), lineWidth: 2.5)
    }
  }

  private func drawArms(_ stage: GraphicsContext, _ pose: Pose) {
    func arm(_ shoulder: CGPoint, _ elbow: CGPoint, _ hand: CGPoint) {
      limb(stage, shoulder, elbow, 6.4, 5, knit)
      limb(stage, elbow, hand, 5, 3.6, knit)
      let dx = hand.x - elbow.x, dy = hand.y - elbow.y
      let length = max(1, hypot(dx, dy))
      let tip = CGPoint(x: hand.x + dx / length * 5, y: hand.y + dy / length * 5)
      limb(stage, hand, tip, 3.2, 2.4, skin)
    }
    arm(pose.lShoulder, pose.lElbow, pose.lHand)
    arm(pose.rShoulder, pose.rElbow, pose.rHand)
  }

  private func drawHead(_ stage: GraphicsContext, _ pose: Pose) {
    var ctx = stage
    let hR: CGFloat = 12.4
    let hc = pose.head
    ctx.translateBy(x: hc.x, y: hc.y)
    ctx.rotate(by: .radians((pose.chest.x - pose.hip.x) * 0.012))
    ctx.translateBy(x: -hc.x, y: -hc.y)
    let lift = pose.hairLift * hR * 0.34
    let skinCol = skin
    let hairCol = Color(red: 0.23, green: 0.23, blue: 0.28)
    let hairHi = Color.white.opacity(0.23)

    // Subtle side ears
    for dir in [-1.0, 1.0] {
      ctx.fill(Path(ellipseIn: CGRect(x: hc.x + CGFloat(dir) * hR * 0.78 - hR * 0.14, y: hc.y - hR * 0.10, width: hR * 0.28, height: hR * 0.38)), with: .color(skinCol))
    }

    // Back voluminous hair silhouette bouncing softly upward
    ctx.fill(Path(ellipseIn: CGRect(x: hc.x - hR * 1.15, y: hc.y - hR * 1.15 - lift * 0.45, width: hR * 2.30, height: hR * 1.38 + lift * 0.25)), with: .color(hairCol))

    // Clean consistent oval anime jawline
    var face = Path()
    face.move(to: CGPoint(x: hc.x - hR * 0.76, y: hc.y - hR * 0.32))
    face.addLine(to: CGPoint(x: hc.x + hR * 0.76, y: hc.y - hR * 0.32))
    face.addQuadCurve(to: CGPoint(x: hc.x + hR * 0.62, y: hc.y + hR * 0.44), control: CGPoint(x: hc.x + hR * 0.78, y: hc.y + hR * 0.14))
    face.addQuadCurve(to: CGPoint(x: hc.x, y: hc.y + hR * 0.90), control: CGPoint(x: hc.x + hR * 0.36, y: hc.y + hR * 0.80))
    face.addQuadCurve(to: CGPoint(x: hc.x - hR * 0.62, y: hc.y + hR * 0.44), control: CGPoint(x: hc.x - hR * 0.36, y: hc.y + hR * 0.80))
    face.addQuadCurve(to: CGPoint(x: hc.x - hR * 0.76, y: hc.y - hR * 0.32), control: CGPoint(x: hc.x - hR * 0.78, y: hc.y + hR * 0.14))
    face.closeSubpath()
    ctx.fill(face, with: .color(skinCol))

    // Centre-parted hair follows the head with a delayed lift on the shoulder pop.
    for side in [-1.0, 1.0] {
      var fringe = Path()
      fringe.move(to: CGPoint(x: hc.x, y: hc.y - 6))
      fringe.addCurve(to: CGPoint(x: hc.x + side * 10, y: hc.y + 3),
                      control1: CGPoint(x: hc.x + side * 4, y: hc.y - 4),
                      control2: CGPoint(x: hc.x + side * 9, y: hc.y - 6))
      fringe.addQuadCurve(to: CGPoint(x: hc.x + side * 14, y: hc.y - 8 - lift),
                          control: CGPoint(x: hc.x + side * 14, y: hc.y))
      fringe.addQuadCurve(to: CGPoint(x: hc.x, y: hc.y - 14),
                          control: CGPoint(x: hc.x + side * 11, y: hc.y - 16 - lift))
      fringe.closeSubpath()
      ctx.fill(fringe, with: .color(hairCol))
      var sheen = Path()
      sheen.move(to: CGPoint(x: hc.x + side * 2, y: hc.y - 10))
      sheen.addQuadCurve(to: CGPoint(x: hc.x + side * 11, y: hc.y - 8 - lift * 0.6),
                         control: CGPoint(x: hc.x + side * 8, y: hc.y - 15 - lift))
      ctx.stroke(sheen, with: .color(hairHi), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
    }

    // Cohesive minimalist anime facial features (consistent generic mascot expression)
    let ink = Color(red: 0.15, green: 0.16, blue: 0.20)
    // Soft eyebrows
    for dir in [-1.0, 1.0] {
      var brow = Path()
      brow.move(to: CGPoint(x: hc.x + CGFloat(dir) * hR * 0.14, y: hc.y - hR * 0.14))
      brow.addQuadCurve(to: CGPoint(x: hc.x + CGFloat(dir) * hR * 0.50, y: hc.y - hR * 0.12), control: CGPoint(x: hc.x + CGFloat(dir) * hR * 0.34, y: hc.y - hR * 0.20))
      ctx.stroke(brow, with: .color(ink.opacity(0.65)), style: StrokeStyle(lineWidth: max(0.9, hR * 0.065), lineCap: .round))
    }
    // Crisp dark eyes with catchlight
    for dir in [-1.0, 1.0] {
      let ex = hc.x + CGFloat(dir) * hR * 0.32
      let ey = hc.y + hR * 0.06
      ctx.fill(Path(ellipseIn: CGRect(x: ex - hR * 0.11, y: ey - hR * 0.08, width: hR * 0.22, height: hR * 0.16)), with: .color(ink))
      ctx.fill(Path(ellipseIn: CGRect(x: ex - hR * 0.04, y: ey - hR * 0.05, width: hR * 0.07, height: hR * 0.07)), with: .color(.white.opacity(0.85)))
    }
    // Subtle nose shadow tick
    var nose = Path()
    nose.move(to: CGPoint(x: hc.x, y: hc.y + hR * 0.18))
    nose.addLine(to: CGPoint(x: hc.x - hR * 0.04, y: hc.y + hR * 0.32))
    ctx.stroke(nose, with: .color(ink.opacity(0.28)), style: StrokeStyle(lineWidth: max(0.8, hR * 0.055), lineCap: .round))
    // Energetic vocal mouth synced to beat
    let mw = hR * 0.26
    let mh = hR * (0.09 + 0.16 * pose.mouthOpen)
    ctx.fill(Path(ellipseIn: CGRect(x: hc.x - mw * 0.5, y: hc.y + hR * 0.50 - mh * 0.5, width: mw, height: mh)),
      with: .color(Color(red: 0.72, green: 0.34, blue: 0.34).opacity(0.82)))
  }

  private func drawBall(_ stage: GraphicsContext, _ pose: Pose) {
    let br = StreetballMotion.radius
    let sq = 0.07 * pose.impact * min(1, intensity)
    var ballCtx = stage
    // Anchor the bottom of the squash to the floor during contact.
    ballCtx.translateBy(x: pose.ballPos.x, y: pose.ballPos.y + sq * br)
    ballCtx.scaleBy(x: 1 + sq, y: 1 - sq)

    let bRect = CGRect(x: -br, y: -br, width: br * 2, height: br * 2)
    let ballPath = Path(ellipseIn: bRect)
    ballCtx.fill(
      ballPath,
      with: .radialGradient(
        Gradient(colors: [orangeLit, orangeHot, Color(red: 0.62, green: 0.24, blue: 0.09)]),
        center: CGPoint(x: -br * 0.28, y: -br * 0.28),
        startRadius: br * 0.08,
        endRadius: br * 1.15
      )
    )
    ballCtx.clip(to: ballPath)
    ballCtx.rotate(by: .radians(cycle * 4 * .pi))
    let seam = Color(red: 0.20, green: 0.08, blue: 0.03).opacity(0.65)
    let sw = max(0.9, br * 0.10)
    var sH = Path(); sH.move(to: CGPoint(x: -br, y: 0)); sH.addLine(to: CGPoint(x: br, y: 0))
    var sV = Path(); sV.move(to: CGPoint(x: 0, y: -br)); sV.addLine(to: CGPoint(x: 0, y: br))
    var sL = Path(); sL.addArc(center: CGPoint(x: -br * 0.95, y: 0), radius: br * 0.85, startAngle: .degrees(-55), endAngle: .degrees(55), clockwise: false)
    var sR = Path(); sR.addArc(center: CGPoint(x: br * 0.95, y: 0), radius: br * 0.85, startAngle: .degrees(125), endAngle: .degrees(235), clockwise: false)
    for p in [sH, sV, sL, sR] { ballCtx.stroke(p, with: .color(seam), lineWidth: sw) }
  }
}
