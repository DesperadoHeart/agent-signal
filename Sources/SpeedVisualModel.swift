import AppKit
import Foundation
import SwiftUI

enum EffectTier: Int, CaseIterable, Codable, Sendable {
  case idle = 0
  case cruise = 1
  case boost = 2
  case overdrive = 3
  case redline = 4

  var label: String {
    switch self {
    case .idle: return "待机"
    case .cruise: return "巡航"
    case .boost: return "加速"
    case .overdrive: return "狂飙"
    case .redline: return "极限"
    }
  }

  func threshold(redline R: Double) -> Double {
    switch self {
    case .idle: return 0
    case .cruise: return 0.5
    case .boost: return 0.15 * R
    case .overdrive: return 0.375 * R
    case .redline: return 0.75 * R
    }
  }
}

struct SpeedHeatSpring: Sendable {
  private(set) var heat: Double = 0
  private(set) var overdrive: Double = 0
  private var heatVelocity: Double = 0
  private var overdriveVelocity: Double = 0

  static func rawHeat(value: Double, redline: Double) -> Double {
    let r = max(1.0, redline)
    guard value.isFinite, value > 0 else { return 0 }
    return min(1.0, pow(value / r, 0.6))
  }

  static func rawOverdrive(value: Double, redline: Double) -> Double {
    let r = max(1.0, redline)
    guard value.isFinite, value > r else { return 0 }
    return max(0.0, min(1.0, (value - r) / r))
  }

  mutating func step(targetValue: Double, redline: Double, dt: Double) {
    let clampedDt = max(0.001, min(2.0, dt))
    let targetH = Self.rawHeat(value: targetValue, redline: redline)
    let targetO = Self.rawOverdrive(value: targetValue, redline: redline)
    // Exact closed-form critically damped spring (settle ~0.6s, unconditionally stable for any dt > 0).
    let omega = 8.0
    stepOne(x: &heat, v: &heatVelocity, target: targetH, omega: omega, dt: clampedDt)
    stepOne(x: &overdrive, v: &overdriveVelocity, target: targetO, omega: omega, dt: clampedDt)
  }

  private func stepOne(x: inout Double, v: inout Double, target: Double, omega: Double, dt: Double) {
    let e = exp(-omega * dt)
    let disp = x - target
    let c2 = v + omega * disp
    let nextX = target + e * (disp + c2 * dt)
    let nextV = e * (v - omega * c2 * dt)
    if nextX < 0 {
      x = 0
      v = nextV < 0 ? 0 : nextV
    } else if nextX > 1 {
      x = 1
      v = nextV > 0 ? 0 : nextV
    } else if abs(nextX - target) < 0.0005 && abs(nextV) < 0.0005 {
      x = target
      v = 0
    } else {
      x = nextX
      v = nextV
    }
  }
}

struct EffectTierTracker: Sendable {
  private(set) var current: EffectTier = .idle
  private var pendingTier: EffectTier?
  private var pendingSince: Date?

  mutating func update(value: Double, redline: Double, now: Date) -> EffectTier {
    let r = max(1.0, redline)
    let desired = evaluate(value: value, redline: r)
    if desired == current {
      pendingTier = nil
      pendingSince = nil
      return current
    }
    if pendingTier != desired {
      pendingTier = desired
      pendingSince = now
      return current
    }
    let holdRequired: TimeInterval = desired == .idle ? 3.0 : 0.8
    if let since = pendingSince, now.timeIntervalSince(since) >= holdRequired {
      current = desired
      pendingTier = nil
      pendingSince = nil
    }
    return current
  }

  private func evaluate(value: Double, redline r: Double) -> EffectTier {
    let tiers: [EffectTier] = [.redline, .overdrive, .boost, .cruise]
    for tier in tiers {
      let enter = tier.threshold(redline: r)
      let threshold = (tier.rawValue <= current.rawValue) ? enter * 0.9 : enter
      if value >= threshold { return tier }
    }
    return .idle
  }
}

struct TitleLadderTracker: Sendable {
  /// Returns 0 for idle, 1..13 for the 13 speed title levels.
  private(set) var currentLevel: Int = 0
  private var pendingLevel: Int?
  private var pendingSince: Date?

  static let thresholdMultipliers: [Double] = [
    0.0,   // level 0 = idle (special check: v < 0.5)
    0.0,   // level 1 = v >= 0.5
    0.02,  // level 2
    0.03,  // level 3
    0.04,  // level 4
    0.06,  // level 5
    0.08,  // level 6
    0.12,  // level 7
    0.17,  // level 8
    0.24,  // level 9
    0.34,  // level 10
    0.50,  // level 11
    0.70,  // level 12
    1.00,  // level 13
  ]

  mutating func update(value: Double, redline: Double, now: Date) -> Int {
    let r = max(1.0, redline)
    let desired = evaluate(value: value, redline: r)
    if desired == currentLevel {
      pendingLevel = nil
      pendingSince = nil
      return currentLevel
    }
    if pendingLevel != desired {
      pendingLevel = desired
      pendingSince = now
      return currentLevel
    }
    let holdRequired: TimeInterval = desired == 0 ? 3.0 : 0.8
    if let since = pendingSince, now.timeIntervalSince(since) >= holdRequired {
      currentLevel = desired
      pendingLevel = nil
      pendingSince = nil
    }
    return currentLevel
  }

  private func evaluate(value: Double, redline r: Double) -> Int {
    guard value.isFinite else { return 0 }
    for level in stride(from: 13, through: 1, by: -1) {
      let enter = level == 1 ? 0.5 : Self.thresholdMultipliers[level] * r
      let threshold = (level <= currentLevel) ? enter * 0.9 : enter
      if value >= threshold { return level }
    }
    return 0
  }
}

struct SpeedTitleTheme: Codable, Identifiable, Equatable, Sendable {
  var id: String
  var name: String
  var idleLabel: String
  var levels: [String] // 13 labels
  var isBuiltIn: Bool

  func label(for level: Int) -> String {
    if level <= 0 { return idleLabel }
    let idx = min(max(0, level - 1), levels.count - 1)
    return levels.isEmpty ? idleLabel : levels[idx]
  }

  var isVehicleTheme: Bool { id == "vehicles" }

  static let builtInThemes: [SpeedTitleTheme] = [
    SpeedTitleTheme(
      id: "vehicles",
      name: "交通工具",
      idleLabel: "待机",
      levels: ["步行", "自行车", "电动车", "摩托车", "汽车", "跑车", "高铁", "赛车", "磁悬浮列车", "喷气客机", "战斗机", "高超音速飞机", "火箭"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "animals",
      name: "动物",
      idleLabel: "冬眠",
      levels: ["蜗牛", "乌龟", "松鼠", "野兔", "狐狸", "灰狼", "骏马", "猎豹", "雨燕", "游隼", "剑鱼", "金雕", "鲲鹏"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "beaufort",
      name: "蒲福风级",
      idleLabel: "无风",
      levels: ["软风", "轻风", "微风", "和风", "清风", "强风", "疾风", "大风", "烈风", "狂风", "暴风", "飓风", "超强台风"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "cosmos",
      name: "宇宙",
      idleLabel: "静寂",
      levels: ["尘埃", "陨石", "彗星", "卫星", "行星", "恒星", "脉冲星", "新星", "类星体", "超新星", "中子星", "黑洞喷流", "大爆炸"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "cultivation",
      name: "修真境界",
      idleLabel: "凡人",
      levels: ["炼气", "筑基", "金丹", "元婴", "化神", "炼虚", "合体", "大乘", "渡劫", "真仙", "金仙", "太乙", "大罗飞升"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "wuxia",
      name: "武学境界",
      idleLabel: "入定",
      levels: ["初窥门径", "登堂入室", "融会贯通", "炉火纯青", "登峰造极", "出神入化", "返璞归真", "一代宗师", "绝世高手", "天人合一", "陆地神仙", "破碎虚空", "武圣"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "magic",
      name: "魔法位阶",
      idleLabel: "冥想",
      levels: ["学徒", "见习法师", "一环", "二环", "三环", "四环", "五环", "六环", "七环", "八环", "九环", "传奇法师", "禁咒咏唱"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "gaming",
      name: "游戏段位",
      idleLabel: "大厅",
      levels: ["黑铁", "青铜", "白银", "黄金", "铂金", "翡翠", "钻石", "大师", "宗师", "王者", "国服", "职业", "世界冠军"],
      isBuiltIn: true
    ),
    SpeedTitleTheme(
      id: "engineer",
      name: "工程师生涯",
      idleLabel: "喝咖啡",
      levels: ["实习生", "初级开发", "中级开发", "高级开发", "资深专家", "技术骨干", "架构师", "主程", "Tech Lead", "Director", "VP", "CTO", "10x 传说"],
      isBuiltIn: true
    ),
  ]

  static func theme(id: String, custom: [SpeedTitleTheme]) -> SpeedTitleTheme {
    if let match = builtInThemes.first(where: { $0.id == id }) { return match }
    if let match = custom.first(where: { $0.id == id }) { return match }
    return builtInThemes[0]
  }
}

enum HeatColorPalette {
  /// Maps heat [0, 1] across cool cyan -> emerald -> amber -> orange -> crimson redline.
  static func rgb(forHeat heat: Double, overdrive: Double = 0) -> (r: Double, g: Double, b: Double) {
    let h = max(0, min(1, heat))
    let stops: [(Double, Double, Double, Double)] = [
      (0.00, 0.36, 0.78, 0.94), // cool cyan
      (0.25, 0.18, 0.90, 0.65), // emerald
      (0.50, 0.98, 0.80, 0.20), // amber
      (0.75, 1.00, 0.45, 0.14), // hot orange
      (1.00, 1.00, 0.18, 0.32), // crimson redline
    ]
    var lower = stops[0]
    var upper = stops[stops.count - 1]
    for i in 0..<(stops.count - 1) {
      if h >= stops[i].0 && h <= stops[i + 1].0 {
        lower = stops[i]
        upper = stops[i + 1]
        break
      }
    }
    let span = max(0.0001, upper.0 - lower.0)
    let t = (h - lower.0) / span
    var r = lower.1 + (upper.1 - lower.1) * t
    var g = lower.2 + (upper.2 - lower.2) * t
    var b = lower.3 + (upper.3 - lower.3) * t
    if overdrive > 0 {
      let o = min(1, overdrive)
      r = min(1, r + 0.15 * o)
      g = max(0, g - 0.10 * o)
      b = min(1, b + 0.55 * o) // white-hot magenta flare at overdrive
    }
    return (r: r, g: g, b: b)
  }

  static func color(forHeat heat: Double, overdrive: Double = 0) -> Color {
    let c = rgb(forHeat: heat, overdrive: overdrive)
    return Color(red: c.r, green: c.g, blue: c.b)
  }

  static func nsColor(forHeat heat: Double, overdrive: Double = 0, alpha: Double = 1.0) -> NSColor {
    let c = rgb(forHeat: heat, overdrive: overdrive)
    return NSColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: alpha)
  }
}

enum MenuBarSpeedGauge {
  static let size = NSSize(width: 17, height: 17)
  static let startAngleDeg: CGFloat = 225.0
  static let sweepAngleDeg: CGFloat = 270.0
  static let endAngleDeg: CGFloat = -45.0

  static func progress(forTPS tps: Double, redline: Double, isRunning: Bool = false) -> Double {
    if tps.isFinite && tps > 0 {
      return max(0.04, min(1.0, SpeedHeatSpring.rawHeat(value: tps, redline: redline)))
    }
    if isRunning { return 0.04 }
    return 0.0
  }

  static func endAngle(forProgress progress: Double) -> CGFloat {
    let p = max(0.0, min(1.0, progress))
    return startAngleDeg - sweepAngleDeg * CGFloat(p)
  }

  static func makeImage(
    progress: Double,
    overdrive: Double = 0,
    state: SignalState = .unknown,
    tintRed: Bool = false
  ) -> NSImage {
    let p = max(0.0, min(1.0, progress))
    let ov = max(0.0, min(1.0, overdrive))
    let image = NSImage(size: size, flipped: false) { _ in
      let center = NSPoint(x: 8.5, y: 7.6)
      let radius: CGFloat = 6.2
      let trackWidth: CGFloat = 2.0
      let progressWidth: CGFloat = 2.2

      // 270° bottom-open track (7:30 clockwise over 12:00 to 4:30)
      let track = NSBezierPath()
      track.appendArc(
        withCenter: center,
        radius: radius,
        startAngle: startAngleDeg,
        endAngle: endAngleDeg,
        clockwise: true
      )
      track.lineWidth = trackWidth
      track.lineCapStyle = .round
      NSColor.labelColor.withAlphaComponent(0.28).setStroke()
      track.stroke()

      if p > 0 {
        func pointOnRing(degrees: CGFloat) -> NSPoint {
          let rad = degrees * .pi / 180.0
          return NSPoint(x: center.x + cos(rad) * radius, y: center.y + sin(rad) * radius)
        }
        let capRadius = progressWidth * 0.5

        // Rounded start cap
        let startPt = pointOnRing(degrees: startAngleDeg)
        let startColor = tintRed ? NSColor.systemRed : HeatColorPalette.nsColor(forHeat: 0, overdrive: ov)
        startColor.setFill()
        NSBezierPath(
          ovalIn: NSRect(x: startPt.x - capRadius, y: startPt.y - capRadius, width: progressWidth, height: progressWidth)
        ).fill()

        // Smooth multi-segment color-graded progress arc
        let steps = max(1, Int(ceil(p * 24.0)))
        for i in 0..<steps {
          let f0 = p * Double(i) / Double(steps)
          let f1 = p * Double(i + 1) / Double(steps)
          let fMid = (f0 + f1) * 0.5
          let a0 = startAngleDeg - sweepAngleDeg * CGFloat(f0)
          let a1 = startAngleDeg - sweepAngleDeg * CGFloat(f1) - (i < steps - 1 ? 0.6 : 0.0)
          let seg = NSBezierPath()
          seg.appendArc(withCenter: center, radius: radius, startAngle: a0, endAngle: a1, clockwise: true)
          seg.lineWidth = progressWidth
          seg.lineCapStyle = .butt
          let segColor = tintRed ? NSColor.systemRed : HeatColorPalette.nsColor(forHeat: fMid, overdrive: ov)
          segColor.setStroke()
          seg.stroke()
        }

        // Rounded end cap
        let endPt = pointOnRing(degrees: endAngle(forProgress: p))
        let endColor = tintRed ? NSColor.systemRed : HeatColorPalette.nsColor(forHeat: p, overdrive: ov)
        endColor.setFill()
        NSBezierPath(
          ovalIn: NSRect(x: endPt.x - capRadius, y: endPt.y - capRadius, width: progressWidth, height: progressWidth)
        ).fill()
      }

      if state == .attention || state == .interrupted {
        NSColor(srgbRed: 1.0, green: 0.28, blue: 0.34, alpha: 1.0).setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x - 1.6, y: center.y - 1.6, width: 3.2, height: 3.2)).fill()
      }
      return true
    }
    image.isTemplate = false
    return image
  }
}

/// GPU-accelerated theme animation badge for the Dashboard circular gauge.
struct HeroVehicleView: View {
  let level: Int
  let isVehicleTheme: Bool
  let title: String
  let accent: Color
  let animating: Bool
  var themeID: String? = nil
  var heat: Double = 0
  var overdrive: Double = 0
  var intensity: Double = 1.0

  private var resolvedThemeID: String {
    themeID ?? (isVehicleTheme ? "vehicles" : "custom")
  }

  var body: some View {
    ThemeStageAnimationView(
      themeID: resolvedThemeID,
      level: level,
      heat: heat,
      overdrive: overdrive,
      accent: accent,
      intensity: intensity,
      animating: animating
    )
  }
}
