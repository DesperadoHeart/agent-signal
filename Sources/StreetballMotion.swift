import Foundation

/// Heat changes the tempo, never the dancer's position within a step.
final class StreetballPhaseClock {
  private var lastTime: Double?
  private var tempo = 0.625
  private(set) var cyclePhase = 0.0

  func advance(to now: Double, heat: Double, overdrive: Double, isActive: Bool, animating: Bool) {
    defer { lastTime = animating ? now : nil }
    guard animating, let lastTime else { return }
    // Do not replay a backlog of steps after sleep or a suspended timeline.
    let dt = min(0.08, max(0, now - lastTime))
    let h = min(1, max(0, heat))
    let boost = min(1, max(0, overdrive))
    let target = isActive ? 0.55 + 0.24 * h + 0.14 * boost : 0.32
    tempo += (target - tempo) * (1 - exp(-dt * 6))
    cyclePhase = (cyclePhase + dt * tempo).truncatingRemainder(dividingBy: 1)
  }
}

/// Studio coordinates are in a 175 × 163 crop, with left/right always relative to the viewer.
/// Two source frames per key. Frame 40 returns to the opening move; looping at the end
/// of the entire clip would cut from a right-hand catch straight to the other hand.
enum StreetballMotion {
  private static let frames = Double(keys.count * 2)
  static let floorY = 158.0
  static let radius = 11.6

  struct Pose {
    let hip, chest, head: CGPoint
    let lShoulder, rShoulder, lElbow, rElbow, lHand, rHand: CGPoint
    let lKnee, rKnee, lFoot, rFoot: CGPoint
    let ballPos: CGPoint
    let frontLegIsLeft, ballBetweenLegs: Bool
    let hairLift, mouthOpen: CGFloat
    let impact: CGFloat
  }

  private struct Key {
    let hip, chest, head, leftKnee, rightKnee, leftAnkle, rightAnkle, leftHand, rightHand: CGPoint
    let leftElbow, rightElbow: CGPoint
    let tilt, ballX: Double

    init(_ hip: CGPoint, _ chest: CGPoint, _ head: CGPoint, _ tilt: Double,
         _ lk: CGPoint, _ rk: CGPoint, _ la: CGPoint, _ ra: CGPoint, _ lh: CGPoint, _ rh: CGPoint,
         _ le: CGPoint, _ re: CGPoint, _ ballX: Double) {
      self.hip = hip
      self.chest = chest
      self.head = head
      self.tilt = tilt
      self.ballX = ballX
      leftKnee = lk
      rightKnee = rk
      leftAnkle = la
      rightAnkle = ra
      leftHand = lh
      rightHand = rh
      leftElbow = le
      rightElbow = re
    }
  }

  private static func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: y) }

  // Pelvis, sternum, face, shoulder slope, knees, ankles, palms, elbows, ball x. Planted ankles
  // share coordinates across consecutive keys while the free heel lifts and pivots.
  private static let keys: [Key] = [
    Key(p(84,79), p(77,48), p(75,28), -2, p(58,114), p(91,112), p(79,146), p(95,152), p(35,83), p(108,108), p(51,69), p(105,77), 42),
    Key(p(80,84), p(79,57), p(79,44), 0, p(57,119), p(90,114), p(79,146), p(87,152), p(54,111), p(97,125), p(60,84), p(101,93), 59),
    Key(p(79,89), p(82,66), p(82,52), 1, p(57,130), p(80,111), p(77,143), p(85,152), p(73,130), p(96,132), p(64,100), p(99,100), 82),
    Key(p(76,87), p(85,59), p(87,46), 2, p(63,124), p(80,111), p(74,139), p(85,152), p(62,119), p(102,112), p(63,89), p(102,86), 109),
    Key(p(72,82), p(85,50), p(91,34), 3, p(60,115), p(81,109), p(70,137), p(85,152), p(57,108), p(123,88), p(64,79), p(107,72), 119),
    Key(p(68,78), p(84,46), p(91,30), 4, p(57,111), p(87,108), p(62,143), p(85,152), p(47,102), p(136,76), p(55,75), p(116,64), 126),
    Key(p(65,76), p(81,45), p(89,30), 3, p(58,111), p(89,108), p(54,152), p(87,143), p(29,94), p(140,75), p(46,70), p(117,58), 131),
    Key(p(63,76), p(79,46), p(85,32), 2, p(57,111), p(90,110), p(54,152), p(88,143), p(23,92), p(140,75), p(43,69), p(115,58), 132),
    Key(p(63,76), p(78,46), p(83,32), 4, p(60,110), p(92,110), p(54,152), p(89,143), p(24,93), p(134,77), p(40,70), p(114,61), 130),
    Key(p(65,78), p(76,48), p(79,34), 5, p(65,108), p(96,107), p(54,152), p(89,143), p(32,104), p(113,94), p(47,75), p(103,74), 111),
    Key(p(74,87), p(71,59), p(69,46), 2, p(67,114), p(94,127), p(63,152), p(89,143), p(48,124), p(88,124), p(51,94), p(88,93), 82),
    Key(p(78,91), p(66,66), p(61,54), -3, p(69,114), p(95,134), p(63,152), p(89,143), p(45,127), p(87,133), p(50,95), p(83,99), 53),
    Key(p(79,87), p(67,60), p(60,46), -4, p(69,114), p(95,130), p(63,152), p(89,143), p(39,106), p(89,131), p(47,86), p(86,96), 43),
    Key(p(81,82), p(67,51), p(57,34), -4, p(68,113), p(93,120), p(63,152), p(89,143), p(30,89), p(98,118), p(44,74), p(92,85), 25),
    Key(p(81,79), p(65,46), p(56,29), -5, p(68,112), p(92,115), p(63,152), p(89,143), p(19,78), p(98,115), p(38,65), p(94,81), 18),
    Key(p(80,75), p(64,41), p(57,25), -5, p(65,111), p(94,114), p(63,152), p(87,132), p(10,56), p(87,73), p(30,53), p(98,61), 10),
    Key(p(79,72), p(62,34), p(57,19), -5, p(63,111), p(93,112), p(70,152), p(92,150), p(6,48), p(84,51), p(28,46), p(99,53), 7),
    Key(p(79,72), p(61,35), p(53,19), -3, p(60,111), p(87,112), p(74,152), p(96,147), p(6,49), p(94,39), p(26,46), p(102,45), 7),
    Key(p(77,74), p(59,37), p(55,20), -2, p(56,112), p(84,112), p(74,152), p(96,146), p(6,52), p(120,65), p(24,50), p(104,45), 9),
    Key(p(78,76), p(62,40), p(58,22), -1, p(52,115), p(87,114), p(76,149), p(95,152), p(15,66), p(117,91), p(32,56), p(101,57), 20),
  ]

  // A shared tangent on either side of every key keeps limbs moving through the beat.
  // At a planted foot or a reversal the tangent is zero, preventing spline overshoot.
  private static func sample(_ frame: Double, _ track: (Key) -> Double) -> Double {
    let t = frame / 2
    let i = Int(floor(t))
    let u = t - floor(t)
    func at(_ offset: Int) -> Double {
      track(keys[(i + offset + keys.count) % keys.count])
    }
    func tangent(_ a: Double, _ b: Double) -> Double {
      a * b > 0 ? 2 * a * b / (a + b) : 0
    }
    let a = at(0), b = at(1)
    let m = tangent(a - at(-1), b - a)
    let n = tangent(b - a, at(2) - b)
    return a + u * (m + u * (3 * (b - a) - 2 * m - n + u * (m + n - 2 * (b - a))))
  }

  // The ball leaves the palm, accelerates into the floor, then rebounds with a
  // new vertical velocity. The two carries have deliberately different heights.
  private static func ball(at frame: Double) -> CGPoint {
    let t = frame < 4.5 ? frame + frames : frame
    let apex = t < 21.5 ? 13.0 : 34.0
    let height = t < 21.5 ? 82.0 : 62.0
    let interval = t < 21.5 ? 8.5 : (t < apex ? 12.5 : 10.5)
    let flight = (t - apex) / interval
    let y = height + (floorY - radius - height) * flight * flight
    return p(sample(frame) { $0.ballX }, y)
  }

  static func pose(cycle: Double) -> Pose {
    let frame = min(frames.nextDown, (cycle - floor(cycle)) * frames)
    func point(_ key: KeyPath<Key, CGPoint>) -> CGPoint {
      p(sample(frame) { $0[keyPath: key].x }, sample(frame) { $0[keyPath: key].y })
    }
    let hip = point(\.hip), chest = point(\.chest), head = point(\.head)
    let tilt = sample(frame) { $0.tilt }
    let width = 16 - abs(chest.x - hip.x) * 0.14
    let ls = p(chest.x - width, chest.y - tilt)
    let rs = p(chest.x + width, chest.y + tilt)
    let ballPos = ball(at: frame)
    func palm(_ free: CGPoint, _ side: Double, _ distance: Double) -> CGPoint {
      // Catch, cradle and push before releasing. The opposite hand stays free to counterbalance.
      let t = min(1, max(0, (distance - 3) / 3))
      let release = t * t * (3 - 2 * t)
      let contact = p(ballPos.x + side * 6, ballPos.y - 10)
      return p(contact.x + (free.x - contact.x) * release, contact.y + (free.y - contact.y) * release)
    }
    let lh = palm(point(\.leftHand), -1, abs(frame - 34))
    let rh = palm(point(\.rightHand), 1, abs(frame - 13))
    let impact = max(0, 1 - (floorY - radius - ballPos.y) / 9)
    return Pose(
      hip: hip, chest: chest, head: head, lShoulder: ls, rShoulder: rs,
      lElbow: point(\.leftElbow), rElbow: point(\.rightElbow), lHand: lh, rHand: rh,
      lKnee: point(\.leftKnee), rKnee: point(\.rightKnee),
      lFoot: point(\.leftAnkle), rFoot: point(\.rightAnkle),
      ballPos: ballPos, frontLegIsLeft: frame >= 10 && frame < 38,
      ballBetweenLegs: (4.35...6.2).contains(frame) || (21.1...23.4).contains(frame),
      hairLift: 0.3 + 0.65 * max(0, sin((frame - 29) * .pi / 10)),
      mouthOpen: 0.45 + 0.4 * cos(frame * .pi / 5), impact: impact
    )
  }
}
