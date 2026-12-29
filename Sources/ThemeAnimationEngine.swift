import Foundation
import SwiftUI

enum ThemeAnimationKind: String, CaseIterable, Codable, Identifiable, Sendable {
  case vehicles
  case animals
  case beaufort
  case cosmos
  case cultivation
  case wuxia
  case magic
  case gaming
  case engineer
  case custom

  var id: String { rawValue }

  static func from(themeID: String) -> ThemeAnimationKind {
    ThemeAnimationKind(rawValue: themeID) ?? .custom
  }
}

struct ThemeAnimationSpec: Sendable {
  let kind: ThemeAnimationKind
  let clampedLevel: Int
  let styleName: String
  let primaryHex: String
  let secondaryHex: String
  let cadenceHz: Double
  let particleCount: Int

  var primaryColor: Color { Color(hex: primaryHex) }
  var secondaryColor: Color { Color(hex: secondaryHex) }

  static func spec(themeID: String, level: Int) -> ThemeAnimationSpec {
    let kind = ThemeAnimationKind.from(themeID: themeID)
    let lv = max(0, min(13, level))
    let cadence = 0.42 + Double(lv) * 0.165 // strictly rising 0.42 -> 2.565 Hz (poised & silky)
    let particles = max(3, 4 + lv * 2)
    let info = meta(kind: kind, level: lv)
    return ThemeAnimationSpec(
      kind: kind,
      clampedLevel: lv,
      styleName: info.name,
      primaryHex: info.p,
      secondaryHex: info.s,
      cadenceHz: cadence,
      particleCount: particles
    )
  }

  private static func meta(kind: ThemeAnimationKind, level lv: Int) -> (name: String, p: String, s: String) {
    switch kind {
    case .vehicles:
      let names = [
        "驻车涡轮呼吸", "步伐律动尘雾", "合金双轮光影", "电弧滑行尾迹",
        "压弯疾驰火花", "流线超跑破风", "双涡轮尾焰流", "高铁光轨疾掠",
        "方程式贴地火花", "磁浮共振波纹", "高空云迹拉烟", "音爆马赫环",
        "等离子激波锥", "星海跃迁发射",
      ]
      let colors: [(String, String)] = [
        ("#A8C7DF", "#DCE7F2"), ("#B5D6CC", "#E0ECE8"), ("#BDD9E6", "#E5EFF5"), ("#C5CEEA", "#E4E8F5"),
        ("#E2CCA8", "#EFE8DC"), ("#C8DCEB", "#E8EFF4"), ("#E5BDB7", "#F2E2E0"), ("#CBDCE8", "#ECF2F7"),
        ("#E4BFC2", "#F2E4E5"), ("#B2D5E0", "#DFEBF0"), ("#D6E2EE", "#F2F5F8"), ("#DFD2BE", "#ECE5D9"),
        ("#E6C2CA", "#F3E4E7"), ("#E8C4CC", "#E5EEF5"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .animals:
      let names = [
        "静谧月牙萤雾", "琥珀螺壳露光", "碧波水纹焦散", "林间秋叶流萤",
        "草野灵跃晨雾", "灵狐九尾流焰", "月影霜狼啸风", "骏马踏云飞蹄",
        "猎豹金影流光", "雨燕羽翼破空", "游隼俯冲音锥", "剑鱼深海荧光",
        "金雕振翅曜羽", "鲲鹏扶摇星海",
      ]
      let colors: [(String, String)] = [
        ("#B8C5D4", "#DCE7F0"), ("#C2D9BE", "#E4EFE2"), ("#B5D9D2", "#DEEEEC"), ("#E2CFB3", "#F1E8D9"),
        ("#CBE0CF", "#ECF3EE"), ("#E5C7B5", "#F3E5DB"), ("#C5D5E8", "#E8EEF5"), ("#E2D1B8", "#F1E7DB"),
        ("#E6D5B0", "#F3ECD9"), ("#BBD9EA", "#E3EFF6"), ("#C9CEF0", "#E8EAF7"), ("#B2D7DF", "#DFEFF3"),
        ("#E5D2AE", "#F2E8D6"), ("#CBE1EB", "#ECE6D4"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .beaufort:
      let names = [
        "镜面云雾微息", "丝羽轻风拂动", "柔波涟漪轻舞", "清流风带旋叶",
        "双层气流微涌", "斜风破浪飞沫", "强风疾掠碎雨", "风洞涡流穿梭",
        "急雨斜线狂涌", "曲率烈风压环", "怒号狂风火花", "双旋暴风雷闪",
        "螺旋飓风云眼", "超强台风雷眼",
      ]
      let colors: [(String, String)] = [
        ("#BDD9EC", "#E4EFF7"), ("#BFE0E6", "#E2F0ED"), ("#B5D5EB", "#DFEEF0"), ("#B2DBD5", "#DFEEF2"),
        ("#BBD7EA", "#E3E7F5"), ("#C0D6EE", "#E6EEF7"), ("#BCCCEB", "#E4E8F5"), ("#C4C8EA", "#E4EBF7"),
        ("#CDC6EA", "#E6EFF7"), ("#D8C5E4", "#EFE4EE"), ("#E2C3D8", "#F1E5DF"), ("#CBC8EA", "#ECE8DC"),
        ("#BDD7EC", "#F0E2E6"), ("#E5C4CC", "#EFE8DC"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .cosmos:
      let names = [
        "深空星云呼吸", "星尘薄雾缓旋", "炽热陨星划空", "双尾彗星掠影",
        "月球轨道巡航", "环状行星凌光", "恒星日冕耀斑", "脉冲星双极光",
        "新星云壳膨爆", "类星体吸积盘", "超新星冲击波", "中子星磁力线",
        "黑洞引力透镜", "奇点大爆炸",
      ]
      let colors: [(String, String)] = [
        ("#BCC8D8", "#E3EBF3"), ("#C4DCF0", "#EAE7F5"), ("#DFC9B7", "#E6EBF0"), ("#C3E0E8", "#F0E8D6"),
        ("#C8D8EE", "#ECEFF4"), ("#E2D3B8", "#E2ECF5"), ("#E6D4B2", "#F3ECD9"), ("#BEE0E8", "#EBF3F7"),
        ("#D5C8EC", "#E5EEF5"), ("#DEC6DA", "#EFE4EE"), ("#E4C6CE", "#F2EBD9"), ("#C8E0EE", "#EFF5F9"),
        ("#E0CBB4", "#EAE4F2"), ("#E6D2D8", "#F3EEF0"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .cultivation:
      let names = [
        "莲华静息灵雾", "灵气旋入丹田", "八卦筑基法阵", "金丹周天运转",
        "元婴灵瓣双旋", "九品莲台曼陀", "炼虚裂隙符文", "阴阳太极合体",
        "六柄飞剑御阵", "紫金天雷渡劫", "真仙祥云金轮", "三日金仙法轮",
        "太乙星盘仙绫", "大罗金柱飞升",
      ]
      let colors: [(String, String)] = [
        ("#C2E2DC", "#EAF1F2"), ("#B4D9D5", "#E0EEF2"), ("#BDDAC9", "#EDE6D4"), ("#E2D6B5", "#EFE8D6"),
        ("#E6DCB8", "#DFECE5"), ("#E3C7D5", "#F0E8D6"), ("#C6CCF0", "#E2EFF2"), ("#DCE5EF", "#CFE2EE"),
        ("#C0DCF0", "#F0EAD6"), ("#D4C5E8", "#F0E9D8"), ("#EAE1C4", "#F6F2E8"), ("#E3D2B2", "#F2EBD8"),
        ("#C3DFD0", "#F0E9D4"), ("#E8DFC2", "#DCEAF2"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .wuxia:
      let names = [
        "止水墨韵涟漪", "单弧初窥剑意", "双弧登堂挥剑", "太极笔意游走",
        "内息流火绵长", "十字剑光掠影", "竹叶剑气纷飞", "返璞震环剑影",
        "宗师御意剑环", "群刃流风成阵", "天人万剑归一", "灵柱破地惊霄",
        "剑意破碎虚空", "武圣雷墨风暴",
      ]
      let colors: [(String, String)] = [
        ("#CBD4DF", "#E5EBF0"), ("#D6E0EA", "#DCEAF2"), ("#BDC9D6", "#DFEEF2"), ("#BDD9CC", "#EAEFF2"),
        ("#E0CEB3", "#EFE5D8"), ("#D8E6F0", "#CFE2EE"), ("#C5DFCA", "#EAEFF0"), ("#DFE6EE", "#C7D2DE"),
        ("#E4D7B5", "#F2EFE8"), ("#BEDCE4", "#EFEBD9"), ("#C8D6EC", "#E8E3F2"), ("#E2CFAF", "#DCEAF2"),
        ("#E2D6DC", "#ECE0E3"), ("#E4C8C6", "#F0E5E2"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .magic:
      let names = [
        "冥想浮晶萤火", "学徒三角符阵", "见习方阵微光", "一环元素星阵",
        "二环双旋奥阵", "三环星曜法阵", "四环六芒炼成", "五环双星逆旋",
        "六环八芒辉阵", "七环天体魔阵", "八环奥能弧电", "九环三重星冕",
        "传奇星冕棱爆", "禁咒奇点崩鸣",
      ]
      let colors: [(String, String)] = [
        ("#C5CCF0", "#E2EFF5"), ("#C0D4EE", "#EAE6F5"), ("#BBD9EC", "#E6E2F2"), ("#E2CBB5", "#F0E9D8"),
        ("#C4D6EE", "#E4E6F5"), ("#D5C4EC", "#DFEEF2"), ("#E2C4D8", "#EAE2F2"), ("#D1C6EC", "#F0EAD8"),
        ("#B9DCE2", "#EFE2EA"), ("#DFCEBA", "#EAE2F2"), ("#C2DAEC", "#EFE3EA"), ("#E4D9BC", "#EAE3F2"),
        ("#E4C6DA", "#DFEEF2"), ("#E8D4DF", "#F2E6EC"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .gaming:
      let names = [
        "战术雷达待命", "黑铁浮雕战盾", "青铜锋芒扫光", "白银镜盾跃芒",
        "黄金翼盾耀光", "铂金菱芒流辉", "翡翠双翼升阶", "钻石棱晶环绕",
        "大师星辉战徽", "宗师烈焰王冠", "王者羽翼脉冲", "国服聚光战杯",
        "职业霓虹双束", "世界冠军圣杯",
      ]
      let colors: [(String, String)] = [
        ("#B8C3D0", "#DCE7F0"), ("#C4CDD8", "#E3E8EE"), ("#D8C3A8", "#EFE6D6"), ("#DCE4EE", "#D3E0EE"),
        ("#E5D7B2", "#F1EAD8"), ("#C4E0E8", "#EBF3F7"), ("#B5DACB", "#DFEFE8"), ("#C8D6EE", "#E8E2F2"),
        ("#D6C5EC", "#F0E3EB"), ("#E3C2CB", "#F0E8D6"), ("#E4D3B6", "#F0E3E6"), ("#C0DEE6", "#F0EBD8"),
        ("#E2C6D8", "#DCEAF2"), ("#E7D8BE", "#F0E3EC"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .engineer:
      let names = [
        "醇香咖啡氤氲", "荧光终端光标", "代码矩阵微光", "分支提交流动",
        "多线合并节点", "矩阵代码瀑布", "霓虹字符疾落", "微服务跃迁包",
        "分布式总线网", "星环雷达同步", "集群脉冲协同", "全息地球弧线",
        "跨洋光缆星图", "四维超立方体",
      ]
      let colors: [(String, String)] = [
        ("#D8C8B6", "#DCE7F0"), ("#B8DFC6", "#DFEEF0"), ("#B5DBD0", "#DCE8F2"), ("#C0DAEE", "#EFE3EA"),
        ("#D1C4EA", "#DFEFE8"), ("#B8DCBE", "#E2F0E4"), ("#B4DCD4", "#DDEEF2"), ("#C2DAEC", "#F0E9D8"),
        ("#C4C8EC", "#DFEEF2"), ("#B8DCE4", "#EAE3F2"), ("#E2D0B4", "#DCEAF2"), ("#BFDDF0", "#DFEFE8"),
        ("#C8CCF0", "#F0EBD8"), ("#C2DCE8", "#EFE2E5"),
      ]
      return (names[lv], colors[lv].0, colors[lv].1)

    case .custom:
      let names = [
        "晶核静息微光", "星棱初启", "双轨微旋", "三芒流辉",
        "菱阵共鸣", "五芒绽放", "六角光环", "轨道星雨",
        "脉冲棱镜", "双环跃动", "超频星爆", "极光聚能",
        "幻彩裂变", "超限耀星",
      ]
      return (names[lv], "#BFD8EC", lv >= 9 ? "#E3C8D0" : "#D5CBEB")
    }
  }
}

/// Cinema-grade volumetric GPU animation stage supporting all 9 built-in themes + custom themes
/// across every speed level 0 (idle) through 13 (overdrive), encased in a sapphire crystal lens.
struct ThemeStageAnimationView: View {
  let themeID: String
  let level: Int
  var heat: Double = 0
  var overdrive: Double = 0
  var accent: Color = .cyan
  var intensity: Double = 1.0
  var animating: Bool = true
  /// Fixed phase in seconds for deterministic previews/snapshots.
  var staticPhase: Double? = nil

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme

  private var spec: ThemeAnimationSpec {
    ThemeAnimationSpec.spec(themeID: themeID, level: level)
  }

  private var shouldAnimate: Bool {
    staticPhase == nil && animating && !reduceMotion && intensity > 0
  }

  var body: some View {
    let currentSpec = spec
    let interval = currentSpec.clampedLevel == 0 ? (1.0 / 20.0) : (1.0 / 30.0)
    TimelineView(.animation(minimumInterval: interval, paused: !shouldAnimate)) { timeline in
      let rawT = staticPhase ?? (shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 1.25)
      Canvas { ctx, size in
        let renderer = ThemeStageRenderer(
          spec: currentSpec,
          time: rawT,
          heat: max(0, min(1, heat)),
          overdrive: max(0, min(1, overdrive)),
          accent: accent,
          intensity: max(0, min(2.0, intensity)),
          isDark: colorScheme == .dark
        )
        renderer.draw(in: &ctx, size: size)
      }
    }
    .clipShape(Circle())
    .drawingGroup(opaque: false)
    .allowsHitTesting(false)
  }
}

// MARK: - 4-Layer Volumetric Renderer

private struct ThemeStageRenderer {
  let spec: ThemeAnimationSpec
  let time: Double
  let heat: Double
  let overdrive: Double
  let accent: Color
  let intensity: Double
  let isDark: Bool

  var lv: Int { spec.clampedLevel }
  var primary: Color { isDark ? spec.primaryColor : Self.deepenForLight(hex: spec.primaryHex, darken: 0.58) }
  var secondary: Color { isDark ? spec.secondaryColor : Self.deepenForLight(hex: spec.secondaryHex, darken: 0.68) }
  var ink: Color { isDark ? .white : Color(red: 0.16, green: 0.22, blue: 0.34) }
  var phase: Double { time * spec.cadenceHz }

  /// Shifts airy Morandi pastel hexes into crisp mineral tones legible on bright porcelain surfaces.
  static func deepenForLight(hex: String, darken: Double = 0.58, boostSat: Double = 1.28) -> Color {
    let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
    var val: UInt64 = 0
    guard clean.count == 6, Scanner(string: clean).scanHexInt64(&val) else {
      return Color(red: 0.24, green: 0.52, blue: 0.72)
    }
    let r0 = Double((val >> 16) & 0xFF) / 255.0
    let g0 = Double((val >> 8) & 0xFF) / 255.0
    let b0 = Double(val & 0xFF) / 255.0
    let maxC = max(r0, g0, b0)
    let minC = min(r0, g0, b0)
    let delta = maxC - minC
    var hue = 0.0
    if delta > 1e-5 {
      if maxC == r0 { hue = ((g0 - b0) / delta).truncatingRemainder(dividingBy: 6.0) }
      else if maxC == g0 { hue = (b0 - r0) / delta + 2.0 }
      else { hue = (r0 - g0) / delta + 4.0 }
      hue /= 6.0
      if hue < 0 { hue += 1.0 }
    }
    let sat = maxC > 1e-5 ? delta / maxC : 0.0
    let newSat = min(0.72, max(sat * boostSat, sat > 0.05 ? 0.34 : 0.18))
    let newBri = min(0.74, max(0.32, maxC * darken))
    return Color(hue: hue, saturation: newSat, brightness: newBri)
  }

  func draw(in ctx: inout GraphicsContext, size: CGSize) {
    let s = min(size.width, size.height)
    guard s > 4 else { return }
    let c = CGPoint(x: size.width / 2, y: size.height / 2)
    let r = s * 0.495
    let disk = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))

    // LAYER 1: Adaptive porcelain-pearl (Light) or slate-midnight (Dark) stage backdrop
    let breath = 0.5 + 0.5 * sin(phase * 1.1)
    if isDark {
      ctx.fill(
        disk,
        with: .radialGradient(
          Gradient(colors: [
            primary.opacity(0.13 + 0.06 * heat + 0.02 * breath),
            secondary.opacity(0.05 + 0.03 * heat),
            Color(red: 0.035, green: 0.048, blue: 0.082),
            Color(red: 0.018, green: 0.024, blue: 0.045),
          ]),
          center: CGPoint(x: c.x - r * 0.12, y: c.y - r * 0.16),
          startRadius: 0,
          endRadius: r * 1.12
        )
      )
    } else {
      ctx.fill(
        disk,
        with: .radialGradient(
          Gradient(colors: [
            Color(red: 0.975, green: 0.985, blue: 0.996),
            Color(red: 0.925, green: 0.950, blue: 0.980),
            Color(red: 0.875, green: 0.910, blue: 0.958),
          ]),
          center: CGPoint(x: c.x - r * 0.18, y: c.y - r * 0.22),
          startRadius: 0,
          endRadius: r * 1.15
        )
      )
      ctx.fill(
        disk,
        with: .radialGradient(
          Gradient(colors: [
            primary.opacity(0.18 + 0.08 * heat + 0.02 * breath),
            secondary.opacity(0.08 + 0.04 * heat),
            .clear,
          ]),
          center: CGPoint(x: c.x - r * 0.10, y: c.y - r * 0.14),
          startRadius: 0,
          endRadius: r * 1.05
        )
      )
    }

    // LAYER 2 & 3: Refined minimalist theme centerpiece
    switch spec.kind {
    case .vehicles: drawVehicles(in: &ctx, c: c, s: s)
    case .animals: drawAnimals(in: &ctx, c: c, s: s)
    case .beaufort: drawBeaufort(in: &ctx, c: c, s: s)
    case .cosmos: drawCosmos(in: &ctx, c: c, s: s)
    case .cultivation: drawCultivation(in: &ctx, c: c, s: s)
    case .wuxia: drawWuxia(in: &ctx, c: c, s: s)
    case .magic: drawMagic(in: &ctx, c: c, s: s)
    case .gaming: drawGaming(in: &ctx, c: c, s: s)
    case .engineer: drawEngineer(in: &ctx, c: c, s: s)
    case .custom: drawCustom(in: &ctx, c: c, s: s)
    }

    // Whisper-thin pearl rim shimmer at high speed
    if lv >= 12 || overdrive > 0.25 {
      let fR = r * 0.94
      ctx.stroke(
        Path(ellipseIn: CGRect(x: c.x - fR, y: c.y - fR, width: fR * 2, height: fR * 2)),
        with: .color(isDark ? Color.white.opacity(0.14 + 0.06 * sin(phase * 2.5)) : primary.opacity(0.28 + 0.08 * sin(phase * 2.5))),
        lineWidth: max(0.55, s * 0.009)
      )
    }

    // LAYER 4: Soft sapphire watch-crystal dome reflection & subtle vignette
    ctx.stroke(
      disk,
      with: .radialGradient(
        Gradient(colors: [.clear, .clear, Color.black.opacity(isDark ? 0.38 : 0.08)]),
        center: c,
        startRadius: r * 0.68,
        endRadius: r
      ),
      lineWidth: r * 0.24
    )
    var sheen = Path()
    sheen.addEllipse(in: CGRect(x: c.x - r * 0.72, y: c.y - r * 0.88, width: r * 1.44, height: r * 0.78))
    ctx.fill(
      sheen,
      with: .linearGradient(
        Gradient(colors: [
          Color.white.opacity(isDark ? 0.13 : 0.52),
          Color.white.opacity(isDark ? 0.02 : 0.08),
          .clear,
        ]),
        startPoint: CGPoint(x: c.x, y: c.y - r * 0.92),
        endPoint: CGPoint(x: c.x, y: c.y - r * 0.14)
      )
    )
    var rim = Path()
    rim.addArc(center: c, radius: r * 0.955, startAngle: .degrees(205), endAngle: .degrees(325), clockwise: false)
    ctx.stroke(rim, with: .color(Color.white.opacity(isDark ? 0.22 : 0.85)), style: StrokeStyle(lineWidth: max(0.6, s * 0.010), lineCap: .round))
  }

  // MARK: - Minimalist Primitives

  private func glowLayer(in ctx: inout GraphicsContext, blur: CGFloat, _ body: (inout GraphicsContext) -> Void) {
    ctx.drawLayer { layer in
      layer.blendMode = isDark ? .plusLighter : .normal
      layer.opacity = isDark ? 0.42 : 0.32
      let gentle = blur * (isDark ? 0.55 : 0.45)
      if gentle > 0.3 { layer.addFilter(.blur(radius: gentle)) }
      body(&layer)
    }
  }

  private func addLayer(in ctx: inout GraphicsContext, _ body: (inout GraphicsContext) -> Void) {
    ctx.drawLayer { layer in
      layer.blendMode = isDark ? .plusLighter : .normal
      layer.opacity = isDark ? 0.78 : 0.86
      body(&layer)
    }
  }

  private func drawLensFlare(_ ctx: inout GraphicsContext, at pt: CGPoint, radius: CGFloat, color: Color, rotation: Double = 0) {
    let r = radius * 0.62
    glowLayer(in: &ctx, blur: r * 0.35) { g in
      g.fill(Path(ellipseIn: CGRect(x: pt.x - r * 0.72, y: pt.y - r * 0.72, width: r * 1.44, height: r * 1.44)),
             with: .color(color.opacity(isDark ? 0.45 : 0.32)))
    }
    addLayer(in: &ctx) { g in
      let star = starPath(center: pt, outerR: r * 1.4, innerR: r * 0.12, points: 4, rotation: rotation)
      g.fill(star, with: .color(isDark ? Color.white.opacity(0.76) : primary.opacity(0.75)))
      let diag = starPath(center: pt, outerR: r * 0.72, innerR: r * 0.08, points: 4, rotation: rotation + .pi / 4)
      g.fill(diag, with: .color(color.opacity(0.40)))
      if !isDark {
        let dotR = max(0.8, r * 0.16)
        g.fill(Path(ellipseIn: CGRect(x: pt.x - dotR, y: pt.y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(.white))
      }
    }
  }

  private func drawOrb3D(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, light: Color, mid: Color, dark: Color) {
    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
    let resolvedDark = isDark ? dark : primary.opacity(0.85)
    ctx.fill(
      Path(ellipseIn: rect),
      with: .radialGradient(
        Gradient(colors: [light, mid, resolvedDark]),
        center: CGPoint(x: center.x - radius * 0.34, y: center.y - radius * 0.34),
        startRadius: radius * 0.05,
        endRadius: radius * 1.25
      )
    )
    // Fresnel rim light
    ctx.stroke(Path(ellipseIn: rect.insetBy(dx: 0.6, dy: 0.6)),
               with: .linearGradient(Gradient(colors: [Color.white.opacity(isDark ? 0.55 : 0.85), .clear, light.opacity(0.35)]),
                                     startPoint: CGPoint(x: rect.minX, y: rect.minY),
                                     endPoint: CGPoint(x: rect.maxX, y: rect.maxY)),
               lineWidth: max(0.8, radius * 0.08))
  }

  private func drawTaperedArc(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, startAngle: Double, span: Double, maxWidth: CGFloat, color: Color, tipColor: Color? = nil) {
    let resolvedTip = tipColor ?? ink
    let segs = 18
    for i in 0..<segs {
      let t0 = Double(i) / Double(segs)
      let t1 = Double(i + 1) / Double(segs)
      let a0 = startAngle + t0 * span
      let a1 = startAngle + t1 * span
      var p = Path()
      p.move(to: CGPoint(x: center.x + CGFloat(cos(a0)) * radius, y: center.y + CGFloat(sin(a0)) * radius))
      p.addLine(to: CGPoint(x: center.x + CGFloat(cos(a1)) * radius, y: center.y + CGFloat(sin(a1)) * radius))
      let w = max(0.5, maxWidth * 0.58 * CGFloat(sin(t0 * .pi)))
      ctx.stroke(p, with: .color(i > segs - 4 ? resolvedTip.opacity(0.78) : color.opacity(0.15 + 0.55 * t0)),
                 style: StrokeStyle(lineWidth: w, lineCap: .round))
    }
  }

  private func drawStarfield(_ ctx: inout GraphicsContext, c: CGPoint, s: CGFloat, count: Int, warp: Bool = false) {
    let n = max(6, count / 2)
    for i in 0..<n {
      let seed = Double(i * 73 + 19)
      let a = seed * 2.39996
      let rr = s * CGFloat(0.12 + (seed.truncatingRemainder(dividingBy: 35.0)) / 100.0)
      let twinkle = 0.20 + 0.40 * (0.5 + 0.5 * sin(phase * 1.8 + seed))
      if warp {
        let scroll = (phase * 0.78 + seed * 0.031).truncatingRemainder(dividingBy: 1.0)
        let r0 = s * CGFloat(0.08 + scroll * 0.39)
        let r1 = r0 + s * CGFloat(0.025 + scroll * 0.07)
        var streak = Path()
        streak.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * r0, y: c.y + CGFloat(sin(a)) * r0))
        streak.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * r1, y: c.y + CGFloat(sin(a)) * r1))
        ctx.stroke(streak, with: .color(ink.opacity(scroll * 0.48)), style: StrokeStyle(lineWidth: max(0.55, s * 0.007), lineCap: .round))
      } else {
        let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rr, y: c.y + CGFloat(sin(a)) * rr)
        let sz = s * CGFloat(i % 6 == 0 ? 0.011 : 0.0065)
        ctx.fill(Path(ellipseIn: CGRect(x: pt.x - sz, y: pt.y - sz, width: sz * 2, height: sz * 2)),
                 with: .color(ink.opacity(twinkle)))
      }
    }
  }

  private func drawBolt(_ ctx: inout GraphicsContext, from: CGPoint, to: CGPoint, segs: Int, jitter: CGFloat, color: Color, width: CGFloat, seed: Double = 0) {
    var p = Path()
    p.move(to: from)
    for i in 1..<segs {
      let t = CGFloat(i) / CGFloat(segs)
      let off = CGFloat(sin(phase * 14.0 + Double(i) * 4.3 + seed)) * jitter * 0.72
      p.addLine(to: CGPoint(x: from.x + (to.x - from.x) * t + off, y: from.y + (to.y - from.y) * t + off * 0.35))
    }
    p.addLine(to: to)
    let w = width * 0.55
    glowLayer(in: &ctx, blur: w * 2.2) { g in
      g.stroke(p, with: .color(color.opacity(0.48)), style: StrokeStyle(lineWidth: w * 2.2, lineCap: .round, lineJoin: .round))
    }
    addLayer(in: &ctx) { g in
      g.stroke(p, with: .color(ink.opacity(0.75)), style: StrokeStyle(lineWidth: max(0.6, w * 0.9), lineCap: .round, lineJoin: .round))
    }
  }

  private func polyPath(center: CGPoint, radius: CGFloat, sides: Int, rotation: Double) -> Path {
    var p = Path()
    for i in 0..<sides {
      let a = rotation + Double(i) * (2 * .pi / Double(sides))
      let pt = CGPoint(x: center.x + CGFloat(cos(a)) * radius, y: center.y + CGFloat(sin(a)) * radius)
      if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return p
  }

  private func starPath(center: CGPoint, outerR: CGFloat, innerR: CGFloat, points: Int, rotation: Double) -> Path {
    var p = Path()
    for i in 0..<(points * 2) {
      let r = i % 2 == 0 ? outerR : innerR
      let a = rotation + Double(i) * (.pi / Double(points))
      let pt = CGPoint(x: center.x + CGFloat(cos(a)) * r, y: center.y + CGFloat(sin(a)) * r)
      if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    p.closeSubpath()
    return p
  }

  private func drawLightStreaks(_ ctx: inout GraphicsContext, c: CGPoint, s: CGFloat, count: Int, angle: Double, color: Color) {
    let dx = CGFloat(cos(angle)), dy = CGFloat(sin(angle))
    let px = -dy, py = dx
    let n = max(2, count / 3)
    addLayer(in: &ctx) { g in
      for i in 0..<n {
        let seed = Double(i * 41 + 11)
        let lane = CGFloat((seed.truncatingRemainder(dividingBy: 82.0)) / 82.0 - 0.5) * s * 0.72
        let scroll = (phase * (0.85 + Double(i % 3) * 0.25) + seed * 0.019).truncatingRemainder(dividingBy: 1.0)
        let along = CGFloat(0.50 - scroll) * s * 1.0
        let len = s * CGFloat(0.14 + Double(i % 3) * 0.04)
        let p1 = CGPoint(x: c.x + dx * along + px * lane, y: c.y + dy * along + py * lane)
        let p2 = CGPoint(x: p1.x + dx * len, y: p1.y + dy * len)
        var path = Path()
        path.move(to: p1); path.addLine(to: p2)
        let alpha = sin(scroll * .pi) * 0.34
        g.stroke(path, with: .linearGradient(Gradient(colors: [.clear, color.opacity(alpha), ink.opacity(alpha * 0.55)]), startPoint: p1, endPoint: p2),
                 style: StrokeStyle(lineWidth: max(0.6, s * 0.008), lineCap: .round))
      }
    }
  }

  // MARK: - 1. Vehicles (豪华超跑与航天驾驶舱)

  private func drawVehicles(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    if lv == 0 {
      // Precision glowing cockpit turbine/radar sweep
      glowLayer(in: &ctx, blur: s * 0.04) { g in
        let r = s * 0.25
        g.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
                 with: .color(primary.opacity(0.6)), lineWidth: s * 0.03)
      }
      var cone = Path()
      let sa = phase * 0.9
      cone.move(to: c)
      cone.addArc(center: c, radius: s * 0.34, startAngle: .radians(sa - 0.8), endAngle: .radians(sa), clockwise: false)
      cone.closeSubpath()
      addLayer(in: &ctx) { g in
        g.fill(cone, with: .conicGradient(Gradient(colors: [.clear, primary.opacity(0.6)]), center: c, angle: .radians(sa - 0.8)))
      }
      for k in 0..<6 {
        let a = sa * 0.4 + Double(k) * (.pi / 3)
        var blade = Path()
        blade.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.09, y: c.y + CGFloat(sin(a)) * s * 0.09))
        blade.addQuadCurve(to: CGPoint(x: c.x + CGFloat(cos(a + 0.55)) * s * 0.24, y: c.y + CGFloat(sin(a + 0.55)) * s * 0.24),
                           control: CGPoint(x: c.x + CGFloat(cos(a + 0.1)) * s * 0.18, y: c.y + CGFloat(sin(a + 0.1)) * s * 0.18))
        ctx.stroke(blade, with: .color(ink.opacity(0.32)), style: StrokeStyle(lineWidth: s * 0.025, lineCap: .round))
      }
      drawOrb3D(&ctx, center: c, radius: s * 0.10, light: .white, mid: primary, dark: Color(hex: "#0C4A6E"))
      return
    }

    if lv <= 3 {
      // Luminous alloy gyro-wheel & horizon light grid (walk/bike/ev)
      drawLightStreaks(&ctx, c: c, s: s, count: 4 + lv, angle: 0, color: secondary)
      let wy = c.y + s * 0.04
      let wR = s * 0.24
      glowLayer(in: &ctx, blur: s * 0.035) { g in
        g.stroke(Path(ellipseIn: CGRect(x: c.x - wR, y: wy - wR, width: wR * 2, height: wR * 2)),
                 with: .color(primary.opacity(0.85)), lineWidth: s * 0.045)
      }
      // Wet asphalt reflection line
      var road = Path()
      road.move(to: CGPoint(x: c.x - s * 0.44, y: wy + wR + s * 0.02))
      road.addLine(to: CGPoint(x: c.x + s * 0.44, y: wy + wR + s * 0.02))
      ctx.stroke(road, with: .linearGradient(Gradient(colors: [.clear, primary.opacity(0.8), .clear]), startPoint: CGPoint(x: c.x - s * 0.44, y: wy), endPoint: CGPoint(x: c.x + s * 0.44, y: wy)), lineWidth: s * 0.022)

      // Brushed alloy spinning spokes
      for i in 0..<8 {
        let a = phase * (2.5 + Double(lv)) + Double(i) * (.pi / 4)
        var sp = Path()
        sp.move(to: CGPoint(x: c.x, y: wy))
        sp.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * wR * 0.92, y: wy + CGFloat(sin(a)) * wR * 0.92))
        ctx.stroke(sp, with: .color(ink.opacity(0.55)), style: StrokeStyle(lineWidth: s * 0.015, lineCap: .round))
      }
      ctx.stroke(Path(ellipseIn: CGRect(x: c.x - wR, y: wy - wR, width: wR * 2, height: wR * 2)),
                 with: .color(ink.opacity(0.85)), lineWidth: s * 0.022)
      drawOrb3D(&ctx, center: CGPoint(x: c.x, y: wy), radius: s * 0.068, light: .white, mid: secondary, dark: Color(hex: "#0F172A"))
      if lv == 3 {
        drawBolt(&ctx, from: CGPoint(x: c.x - wR, y: wy), to: CGPoint(x: c.x - s * 0.45, y: wy - s * 0.04), segs: 5, jitter: s * 0.04, color: secondary, width: s * 0.016)
      }
      return
    }

    if lv <= 9 {
      // Sculpted aerodynamic 3D-shaded supercar / bullet train / maglev with headlight cone & wet reflection
      let roadY = c.y + s * 0.14
      let bob = lv == 9 ? CGFloat(sin(phase * 3.2)) * s * 0.024 : CGFloat(sin(phase * 6.0)) * s * 0.008
      let cy = c.y - s * 0.01 + bob

      drawLightStreaks(&ctx, c: c, s: s, count: 6 + lv / 2, angle: 0, color: secondary)

      // Subtle LED headlight beam
      glowLayer(in: &ctx, blur: s * 0.04) { g in
        var beam = Path()
        beam.move(to: CGPoint(x: c.x + s * 0.25, y: cy + s * 0.03))
        beam.addLine(to: CGPoint(x: c.x + s * 0.48, y: cy - s * 0.10))
        beam.addLine(to: CGPoint(x: c.x + s * 0.48, y: cy + s * 0.15))
        beam.closeSubpath()
        g.fill(beam, with: .linearGradient(Gradient(colors: [.white.opacity(0.26), secondary.opacity(0.14), .clear]), startPoint: CGPoint(x: c.x + s * 0.25, y: cy), endPoint: CGPoint(x: c.x + s * 0.48, y: cy)))
      }

      // Slim tail-light streak
      glowLayer(in: &ctx, blur: s * 0.03) { g in
        let fl = s * CGFloat(0.14 + 0.05 * sin(phase * 12.0))
        var tail = Path()
        tail.move(to: CGPoint(x: c.x - s * 0.28, y: cy + s * 0.03))
        tail.addLine(to: CGPoint(x: c.x - s * 0.28 - fl, y: cy + s * 0.03))
        g.stroke(tail, with: .linearGradient(Gradient(colors: [.white.opacity(0.75), secondary.opacity(0.65), primary.opacity(0)]), startPoint: CGPoint(x: c.x - s * 0.28, y: cy), endPoint: CGPoint(x: c.x - s * 0.28 - fl, y: cy)),
                 style: StrokeStyle(lineWidth: s * 0.038, lineCap: .round))
      }

      // Wet road glowing reflection / Maglev plasma coils
      if lv == 9 {
        glowLayer(in: &ctx, blur: s * 0.025) { g in
          var wave = Path()
          for i in 0...32 {
            let t = CGFloat(i) / 32.0
            let x = c.x - s * 0.42 + t * s * 0.84
            let y = roadY + s * 0.04 + CGFloat(sin(Double(t) * 14.0 - phase * 7.0)) * s * 0.03
            if i == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
          }
          g.stroke(wave, with: .color(secondary), style: StrokeStyle(lineWidth: s * 0.03, lineCap: .round))
        }
      } else {
        glowLayer(in: &ctx, blur: s * 0.035) { g in
          var refl = Path()
          refl.addEllipse(in: CGRect(x: c.x - s * 0.34, y: roadY, width: s * 0.68, height: s * 0.09))
          g.fill(refl, with: .color(primary.opacity(0.45)))
        }
      }

      // 3D-shaded aerodynamic body
      var body = Path()
      if lv == 7 || lv == 9 {
        body.move(to: CGPoint(x: c.x - s * 0.38, y: cy + s * 0.09))
        body.addLine(to: CGPoint(x: c.x - s * 0.38, y: cy - s * 0.07))
        body.addLine(to: CGPoint(x: c.x + s * 0.12, y: cy - s * 0.09))
        body.addQuadCurve(to: CGPoint(x: c.x + s * 0.36, y: cy + s * 0.09), control: CGPoint(x: c.x + s * 0.30, y: cy - s * 0.07))
        body.closeSubpath()
      } else {
        body.move(to: CGPoint(x: c.x - s * 0.30, y: cy + s * 0.09))
        body.addLine(to: CGPoint(x: c.x - s * 0.27, y: cy - s * 0.03))
        body.addQuadCurve(to: CGPoint(x: c.x - s * 0.05, y: cy - s * 0.13), control: CGPoint(x: c.x - s * 0.18, y: cy - s * 0.10))
        body.addQuadCurve(to: CGPoint(x: c.x + s * 0.16, y: cy - s * 0.05), control: CGPoint(x: c.x + s * 0.06, y: cy - s * 0.14))
        body.addQuadCurve(to: CGPoint(x: c.x + s * 0.32, y: cy + s * 0.04), control: CGPoint(x: c.x + s * 0.26, y: cy - s * 0.04))
        body.addLine(to: CGPoint(x: c.x + s * 0.31, y: cy + s * 0.09))
        body.closeSubpath()
      }
      ctx.fill(body, with: .linearGradient(Gradient(colors: [.white.opacity(0.78), primary.opacity(0.72), (isDark ? Color(red: 0.12, green: 0.15, blue: 0.22) : primary.opacity(0.45))]),
                                           startPoint: CGPoint(x: c.x, y: cy - s * 0.13), endPoint: CGPoint(x: c.x, y: cy + s * 0.10)))
      ctx.stroke(body, with: .color(ink.opacity(0.45)), lineWidth: max(0.65, s * 0.009))

      // Glowing canopy visor
      var glass = Path()
      glass.move(to: CGPoint(x: c.x - s * 0.10, y: cy - s * 0.04))
      glass.addQuadCurve(to: CGPoint(x: c.x + s * 0.14, y: cy - s * 0.03), control: CGPoint(x: c.x + s * 0.03, y: cy - s * 0.11))
      glass.closeSubpath()
      ctx.fill(glass, with: .linearGradient(Gradient(colors: [Color(hex: "#0F172A"), secondary.opacity(0.6)]), startPoint: CGPoint(x: c.x - s * 0.1, y: cy - s * 0.1), endPoint: CGPoint(x: c.x + s * 0.14, y: cy - s * 0.03)))

      // Glowing wheels (for wheeled levels)
      if lv != 9 && lv != 7 {
        for wx in [c.x - s * 0.17, c.x + s * 0.17] {
          let wr = s * 0.068
          drawOrb3D(&ctx, center: CGPoint(x: wx, y: cy + s * 0.095), radius: wr, light: Color(white: 0.35), mid: Color(white: 0.10), dark: .black)
          ctx.stroke(Path(ellipseIn: CGRect(x: wx - wr * 0.6, y: cy + s * 0.095 - wr * 0.6, width: wr * 1.2, height: wr * 1.2)),
                     with: .color(secondary.opacity(0.9)), lineWidth: s * 0.014)
        }
      }
      drawLensFlare(&ctx, at: CGPoint(x: c.x + s * 0.29, y: cy + s * 0.03), radius: s * 0.045, color: .white)
      return
    }

    if lv <= 12 {
      // High-altitude supersonic fighter / hypersonic dart with Mach shock diamonds
      drawLightStreaks(&ctx, c: c, s: s, count: 10, angle: 0.08, color: secondary)
      let cy = c.y + CGFloat(sin(phase * 3.0)) * s * 0.018

      // Volumetric afterburner with Mach diamonds
      let jetLen = s * CGFloat(0.28 + 0.09 * sin(phase * 22.0))
      glowLayer(in: &ctx, blur: s * 0.04) { g in
        var plume = Path()
        plume.move(to: CGPoint(x: c.x - s * 0.12, y: cy - s * 0.045))
        plume.addLine(to: CGPoint(x: c.x - s * 0.12 - jetLen, y: cy))
        plume.addLine(to: CGPoint(x: c.x - s * 0.12, y: cy + s * 0.045))
        plume.closeSubpath()
        g.fill(plume, with: .linearGradient(Gradient(colors: [.white, secondary, primary.opacity(0)]), startPoint: CGPoint(x: c.x - s * 0.12, y: cy), endPoint: CGPoint(x: c.x - s * 0.12 - jetLen, y: cy)))
      }
      for d in 0..<3 {
        let dx = c.x - s * 0.16 - CGFloat(d) * s * 0.068
        let dr = s * CGFloat(0.036 - Double(d) * 0.008)
        let dia = starPath(center: CGPoint(x: dx, y: cy), outerR: dr, innerR: dr * 0.45, points: 4, rotation: 0)
        addLayer(in: &ctx) { g in g.fill(dia, with: .color(.white.opacity(0.9))) }
      }

      // Slim bow-shock cone
      if lv >= 11 {
        glowLayer(in: &ctx, blur: s * 0.035) { g in
          var cone = Path()
          cone.move(to: CGPoint(x: c.x + s * 0.36, y: cy))
          cone.addQuadCurve(to: CGPoint(x: c.x - s * 0.18, y: cy - s * 0.28), control: CGPoint(x: c.x + s * 0.14, y: cy - s * 0.22))
          cone.move(to: CGPoint(x: c.x + s * 0.36, y: cy))
          cone.addQuadCurve(to: CGPoint(x: c.x - s * 0.18, y: cy + s * 0.28), control: CGPoint(x: c.x + s * 0.14, y: cy + s * 0.22))
          g.stroke(cone, with: .color(secondary.opacity(0.72)), style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round))
        }
      }

      // Sculpted metallic delta-wing fuselage
      var jet = Path()
      jet.move(to: CGPoint(x: c.x + s * 0.34, y: cy))
      jet.addLine(to: CGPoint(x: c.x - s * 0.18, y: cy - s * 0.22))
      jet.addLine(to: CGPoint(x: c.x - s * 0.12, y: cy))
      jet.addLine(to: CGPoint(x: c.x - s * 0.18, y: cy + s * 0.22))
      jet.closeSubpath()
      ctx.fill(jet, with: .linearGradient(Gradient(colors: [.white.opacity(0.84), Color(hex: "#A8B5C4"), (isDark ? Color(hex: "#283244") : Color(hex: "#64748B"))]),
                                          startPoint: CGPoint(x: c.x, y: cy - s * 0.20), endPoint: CGPoint(x: c.x, y: cy + s * 0.20)))
      ctx.stroke(jet, with: .color(ink.opacity(0.55)), lineWidth: max(0.65, s * 0.009))
      drawLensFlare(&ctx, at: CGPoint(x: c.x + s * 0.33, y: cy), radius: s * 0.045, color: secondary)
      return
    }

    // Lv.13: Refined Orbital Rocket launch with pearl-champagne plume
    drawStarfield(&ctx, c: c, s: s, count: 18, warp: true)
    let vib = CGFloat(sin(phase * 18.0)) * s * 0.006
    let cx = c.x + vib
    let cy = c.y - s * 0.05

    glowLayer(in: &ctx, blur: s * 0.05) { g in
      let plumeH = s * CGFloat(0.24 + 0.05 * sin(phase * 14.0))
      var fire = Path()
      fire.move(to: CGPoint(x: cx - s * 0.075, y: cy + s * 0.14))
      fire.addQuadCurve(to: CGPoint(x: cx, y: cy + s * 0.14 + plumeH), control: CGPoint(x: cx - s * 0.12, y: cy + s * 0.26))
      fire.addQuadCurve(to: CGPoint(x: cx + s * 0.075, y: cy + s * 0.14), control: CGPoint(x: cx + s * 0.12, y: cy + s * 0.26))
      g.fill(fire, with: .linearGradient(Gradient(colors: [.white.opacity(0.88), Color(hex: "#EFE4CA"), primary.opacity(0.75), .clear]), startPoint: CGPoint(x: cx, y: cy + s * 0.12), endPoint: CGPoint(x: cx, y: cy + s * 0.14 + plumeH)))
    }
    var core = Path()
    core.move(to: CGPoint(x: cx - s * 0.032, y: cy + s * 0.14))
    core.addQuadCurve(to: CGPoint(x: cx, y: cy + s * 0.30), control: CGPoint(x: cx - s * 0.035, y: cy + s * 0.24))
    core.addQuadCurve(to: CGPoint(x: cx + s * 0.032, y: cy + s * 0.14), control: CGPoint(x: cx + s * 0.035, y: cy + s * 0.24))
    addLayer(in: &ctx) { g in g.fill(core, with: .color(isDark ? Color.white.opacity(0.78) : primary.opacity(0.75))) }

    // Single subtle sonic shock ring
    let w = (phase * 0.85).truncatingRemainder(dividingBy: 1.0)
    let rw = s * CGFloat(0.16 + w * 0.48)
    ctx.stroke(Path(ellipseIn: CGRect(x: cx - rw / 2, y: cy + s * 0.21 - rw * 0.09, width: rw, height: rw * 0.18)),
               with: .color(secondary.opacity((1 - w) * 0.42)), lineWidth: max(0.65, s * 0.011))

    // Side booster fins
    var fins = Path()
    fins.move(to: CGPoint(x: cx - s * 0.075, y: cy + s * 0.04))
    fins.addLine(to: CGPoint(x: cx - s * 0.15, y: cy + s * 0.16))
    fins.addLine(to: CGPoint(x: cx - s * 0.06, y: cy + s * 0.14))
    fins.move(to: CGPoint(x: cx + s * 0.075, y: cy + s * 0.04))
    fins.addLine(to: CGPoint(x: cx + s * 0.15, y: cy + s * 0.16))
    fins.addLine(to: CGPoint(x: cx + s * 0.06, y: cy + s * 0.14))
    ctx.fill(fins, with: .color(primary.opacity(0.78)))

    // Sculpted 3D metallic rocket hull
    var hull = Path()
    hull.move(to: CGPoint(x: cx, y: cy - s * 0.30))
    hull.addQuadCurve(to: CGPoint(x: cx + s * 0.084, y: cy + s * 0.15), control: CGPoint(x: cx + s * 0.115, y: cy - s * 0.08))
    hull.addLine(to: CGPoint(x: cx - s * 0.084, y: cy + s * 0.15))
    hull.addQuadCurve(to: CGPoint(x: cx, y: cy - s * 0.30), control: CGPoint(x: cx - s * 0.115, y: cy - s * 0.08))
    ctx.fill(hull, with: .linearGradient(Gradient(colors: [.white.opacity(0.9), Color(hex: "#CBD5E1"), (isDark ? Color(hex: "#475569") : Color(hex: "#94A3B8"))]),
                                         startPoint: CGPoint(x: cx - s * 0.09, y: cy), endPoint: CGPoint(x: cx + s * 0.09, y: cy)))
    drawOrb3D(&ctx, center: CGPoint(x: cx, y: cy - s * 0.08), radius: s * 0.032, light: .white, mid: secondary, dark: (isDark ? Color(hex: "#334155") : Color(hex: "#64748B")))
    drawLensFlare(&ctx, at: CGPoint(x: cx, y: cy + s * 0.16), radius: s * 0.048, color: Color(hex: "#EFE4CA"))
  }

  // MARK: - 2. Animals (东方灵兽光影与自然意境)

  private func drawAnimals(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    if lv == 0 {
      // Luminous 3D crescent moon over misty hills & drifting fireflies
      drawStarfield(&ctx, c: c, s: s, count: 14)
      let moonC = CGPoint(x: c.x, y: c.y - s * 0.05)
      let mr = s * 0.20
      glowLayer(in: &ctx, blur: s * 0.06) { g in
        g.fill(Path(ellipseIn: CGRect(x: moonC.x - mr, y: moonC.y - mr, width: mr * 2, height: mr * 2)),
               with: .color(Color(hex: "#BAE6FD").opacity(0.65)))
      }
      var moon = Path()
      moon.addArc(center: moonC, radius: mr, startAngle: .degrees(-45), endAngle: .degrees(240), clockwise: false)
      moon.addArc(center: CGPoint(x: moonC.x + mr * 0.42, y: moonC.y - mr * 0.28), radius: mr * 0.84, startAngle: .degrees(220), endAngle: .degrees(-20), clockwise: true)
      ctx.fill(moon, with: .linearGradient(Gradient(colors: [.white, Color(hex: "#BAE6FD"), primary]), startPoint: CGPoint(x: moonC.x - mr, y: moonC.y - mr), endPoint: CGPoint(x: moonC.x + mr, y: moonC.y + mr)))
      // Misty hills silhouette
      var hill = Path()
      hill.move(to: CGPoint(x: c.x - s * 0.5, y: c.y + s * 0.5))
      hill.addQuadCurve(to: CGPoint(x: c.x + s * 0.5, y: c.y + s * 0.5), control: CGPoint(x: c.x, y: c.y + s * 0.08))
      ctx.fill(hill, with: .color((isDark ? Color(red: 0.02, green: 0.05, blue: 0.12).opacity(0.9) : primary.opacity(0.28))))
      // Drifting glowing fireflies
      addLayer(in: &ctx) { g in
        for i in 0..<6 {
          let fx = c.x + CGFloat(sin(phase * 0.9 + Double(i) * 1.9)) * s * 0.30
          let fy = c.y + s * 0.05 + CGFloat(cos(phase * 1.1 + Double(i) * 2.3)) * s * 0.18
          let fr = s * CGFloat(0.016 + 0.008 * sin(phase * 3 + Double(i)))
          g.fill(Path(ellipseIn: CGRect(x: fx - fr, y: fy - fr, width: fr * 2, height: fr * 2)), with: .color(Color(hex: "#FEF08A").opacity(0.85)))
        }
      }
      return
    }

    if lv <= 2 {
      // Iridescent glowing nautilus / water caustic ripples
      glowLayer(in: &ctx, blur: s * 0.04) { g in
        for i in 0..<3 {
          let w = (phase * 0.55 + Double(i) * 0.33).truncatingRemainder(dividingBy: 1.0)
          let rr = s * CGFloat(0.10 + w * 0.34)
          g.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                   with: .color(secondary.opacity((1 - w) * 0.65)), lineWidth: s * 0.022)
        }
      }
      let shellR = s * 0.21
      drawOrb3D(&ctx, center: c, radius: shellR, light: .white.opacity(0.8), mid: primary.opacity(0.7), dark: Color(red: 0.03, green: 0.12, blue: 0.16))
      var spiral = Path()
      for i in 0..<48 {
        let t = Double(i) / 47.0
        let a = t * 5.0 * .pi + phase * 0.7
        let rr = shellR * CGFloat(t * 0.92)
        let pt = CGPoint(x: c.x + CGFloat(cos(a)) * rr, y: c.y + CGFloat(sin(a)) * rr)
        if i == 0 { spiral.move(to: pt) } else { spiral.addLine(to: pt) }
      }
      ctx.stroke(spiral, with: .color(ink.opacity(0.85)), style: StrokeStyle(lineWidth: s * 0.02, lineCap: .round))
      return
    }

    if lv <= 8 {
      // Slimmer silk glowing spirit beast aura
      drawLightStreaks(&ctx, c: c, s: s, count: 4 + lv / 2, angle: 0, color: secondary)
      let tails = lv == 5 ? 3 : 2
      glowLayer(in: &ctx, blur: s * 0.032) { g in
        for i in 0..<tails {
          let spread = (Double(i) - Double(tails - 1) / 2.0) * 0.11
          var rib = Path()
          rib.move(to: CGPoint(x: c.x + s * 0.22, y: c.y - s * 0.02))
          for k in 1...16 {
            let t = CGFloat(k) / 16.0
            let x = c.x + s * 0.22 - t * s * 0.62
            let y = c.y + CGFloat(sin(Double(t) * 5.6 - phase * 3.4 + Double(i) * 0.9)) * s * (0.05 + t * 0.10) + CGFloat(spread) * s * t
            rib.addLine(to: CGPoint(x: x, y: y))
          }
          g.stroke(rib, with: .linearGradient(Gradient(colors: [.white.opacity(0.85), primary, secondary.opacity(0)]),
                                              startPoint: CGPoint(x: c.x + s * 0.22, y: c.y), endPoint: CGPoint(x: c.x - s * 0.40, y: c.y)),
                   style: StrokeStyle(lineWidth: s * CGFloat(0.031 - Double(abs(i - tails / 2)) * 0.005), lineCap: .round))
        }
      }
      addLayer(in: &ctx) { g in
        for i in 0..<tails {
          let spread = (Double(i) - Double(tails - 1) / 2.0) * 0.11
          var rib = Path()
          rib.move(to: CGPoint(x: c.x + s * 0.22, y: c.y - s * 0.02))
          for k in 1...16 {
            let t = CGFloat(k) / 16.0
            let x = c.x + s * 0.22 - t * s * 0.62
            let y = c.y + CGFloat(sin(Double(t) * 5.6 - phase * 3.4 + Double(i) * 0.9)) * s * (0.05 + t * 0.10) + CGFloat(spread) * s * t
            rib.addLine(to: CGPoint(x: x, y: y))
          }
          g.stroke(rib, with: .linearGradient(Gradient(colors: [ink.opacity(0.72), ink.opacity(0.12), .clear]),
                                              startPoint: CGPoint(x: c.x + s * 0.22, y: c.y), endPoint: CGPoint(x: c.x - s * 0.40, y: c.y)),
                   style: StrokeStyle(lineWidth: s * 0.011, lineCap: .round))
        }
      }
      drawLensFlare(&ctx, at: CGPoint(x: c.x + s * 0.22, y: c.y - s * 0.02), radius: s * 0.08, color: primary)
      return
    }

    if lv == 11 {
      // Deep-ocean bioluminescent rays + sleek metallic swordfish silhouette + bubbles
      glowLayer(in: &ctx, blur: s * 0.06) { g in
        var ray = Path()
        ray.move(to: CGPoint(x: c.x - s * 0.15, y: c.y - s * 0.5))
        ray.addLine(to: CGPoint(x: c.x + s * 0.25, y: c.y - s * 0.5))
        ray.addLine(to: CGPoint(x: c.x + s * 0.05, y: c.y + s * 0.5))
        ray.addLine(to: CGPoint(x: c.x - s * 0.35, y: c.y + s * 0.5))
        ray.closeSubpath()
        g.fill(ray, with: .linearGradient(Gradient(colors: [secondary.opacity(0.55), .clear]), startPoint: CGPoint(x: c.x, y: c.y - s * 0.5), endPoint: CGPoint(x: c.x, y: c.y + s * 0.5)))
      }
      var fish = Path()
      fish.move(to: CGPoint(x: c.x + s * 0.42, y: c.y))
      fish.addLine(to: CGPoint(x: c.x + s * 0.14, y: c.y - s * 0.03))
      fish.addQuadCurve(to: CGPoint(x: c.x - s * 0.22, y: c.y), control: CGPoint(x: c.x - s * 0.02, y: c.y - s * 0.14))
      fish.addLine(to: CGPoint(x: c.x - s * 0.38, y: c.y - s * 0.13))
      fish.addLine(to: CGPoint(x: c.x - s * 0.30, y: c.y))
      fish.addLine(to: CGPoint(x: c.x - s * 0.38, y: c.y + s * 0.13))
      fish.addLine(to: CGPoint(x: c.x - s * 0.22, y: c.y))
      fish.addQuadCurve(to: CGPoint(x: c.x + s * 0.14, y: c.y + s * 0.02), control: CGPoint(x: c.x - s * 0.02, y: c.y + s * 0.11))
      fish.closeSubpath()
      ctx.fill(fish, with: .linearGradient(Gradient(colors: [.white, primary, (isDark ? Color(hex: "#083344") : primary.opacity(0.55))]), startPoint: CGPoint(x: c.x, y: c.y - s * 0.12), endPoint: CGPoint(x: c.x, y: c.y + s * 0.12)))
      for i in 0..<8 {
        let up = (phase * 0.7 + Double(i) * 0.13).truncatingRemainder(dividingBy: 1.0)
        let bx = c.x - s * 0.32 + CGFloat(i % 4) * s * 0.12
        let by = c.y + s * 0.30 - CGFloat(up) * s * 0.62
        ctx.stroke(Path(ellipseIn: CGRect(x: bx - s * 0.022, y: by - s * 0.022, width: s * 0.044, height: s * 0.044)), with: .color(ink.opacity((1 - up) * 0.65)), lineWidth: 1)
      }
      return
    }

    // Lv.9, 10, 12, 13: Sculpted multi-feather sweeping wings (swift / falcon / golden eagle / mythic Kunpeng)
    let isMythic = lv >= 12
    let flap = sin(phase * (isMythic ? 2.1 : 3.6))
    let tipY = c.y - CGFloat(flap) * s * (isMythic ? 0.19 : 0.14)
    if isMythic {
      drawStarfield(&ctx, c: c, s: s, count: 18)
      glowLayer(in: &ctx, blur: s * 0.06) { g in
        g.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.24, y: c.y - s * 0.24, width: s * 0.48, height: s * 0.48)),
               with: .color(secondary.opacity(0.45)))
      }
    }
    let featherLayers = 2
    for side in [-1.0, 1.0] {
      for layer in 0..<featherLayers {
        let lFrac = CGFloat(layer) / CGFloat(max(1, featherLayers))
        let span = s * (0.41 - lFrac * 0.10)
        let lift = CGFloat(side)
        var wing = Path()
        wing.move(to: CGPoint(x: c.x, y: c.y + s * 0.06 - lFrac * s * 0.04))
        wing.addQuadCurve(
          to: CGPoint(x: c.x + lift * span, y: tipY + lFrac * s * 0.13),
          control: CGPoint(x: c.x + lift * span * 0.45, y: c.y - s * (0.26 - lFrac * 0.05) - CGFloat(flap) * s * 0.05)
        )
        wing.addQuadCurve(
          to: CGPoint(x: c.x, y: c.y + s * 0.13 - lFrac * s * 0.02),
          control: CGPoint(x: c.x + lift * span * 0.42, y: c.y - s * (0.04 - lFrac * 0.05))
        )
        wing.closeSubpath()
        let col = layer % 2 == 0 ? primary : secondary
        glowLayer(in: &ctx, blur: s * 0.022) { g in g.fill(wing, with: .color(col.opacity(0.28))) }
        ctx.fill(wing, with: .linearGradient(Gradient(colors: [.white.opacity(0.68), col.opacity(0.72), col.opacity(0.10)]),
                                             startPoint: CGPoint(x: c.x + lift * span, y: tipY),
                                             endPoint: CGPoint(x: c.x, y: c.y + s * 0.10)))
        ctx.stroke(wing, with: .color(ink.opacity(0.36)), style: StrokeStyle(lineWidth: max(0.55, s * 0.008)))
      }
    }
    drawLensFlare(&ctx, at: CGPoint(x: c.x, y: c.y + s * 0.02), radius: s * (isMythic ? 0.10 : 0.06), color: .white, rotation: phase * 0.5)
  }

  // MARK: - 3. Beaufort (真实气象云图与螺旋台风)

  private func drawBeaufort(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    if lv >= 11 {
      // Minimalist airy logarithmic mist spirals
      let arms = 3
      glowLayer(in: &ctx, blur: s * 0.04) { g in
        for a in 0..<arms {
          var sp = Path()
          for i in 0...32 {
            let t = CGFloat(i) / 32.0
            let ang = phase * (lv == 13 ? 2.4 : 1.7) + Double(a) * (2 * .pi / Double(arms)) + Double(t) * 3.6
            let rr = s * (0.09 + t * 0.36)
            let pt = CGPoint(x: c.x + CGFloat(cos(ang)) * rr, y: c.y + CGFloat(sin(ang)) * rr)
            if i == 0 { sp.move(to: pt) } else { sp.addLine(to: pt) }
          }
          g.stroke(sp, with: .linearGradient(Gradient(colors: [.white.opacity(0.75), primary, secondary.opacity(0)]), startPoint: c, endPoint: CGPoint(x: c.x + s * 0.40, y: c.y)),
                   style: StrokeStyle(lineWidth: s * 0.036, lineCap: .round))
        }
      }
      addLayer(in: &ctx) { g in
        for a in 0..<arms {
          var sp = Path()
          for i in 0...32 {
            let t = CGFloat(i) / 32.0
            let ang = phase * (lv == 13 ? 2.4 : 1.7) + Double(a) * (2 * .pi / Double(arms)) + Double(t) * 3.6
            let rr = s * (0.09 + t * 0.35)
            let pt = CGPoint(x: c.x + CGFloat(cos(ang)) * rr, y: c.y + CGFloat(sin(ang)) * rr)
            if i == 0 { sp.move(to: pt) } else { sp.addLine(to: pt) }
          }
          g.stroke(sp, with: .color(ink.opacity(0.42)), style: StrokeStyle(lineWidth: max(0.65, s * 0.009), lineCap: .round))
        }
      }
      let eyeR = s * 0.095
      ctx.fill(Path(ellipseIn: CGRect(x: c.x - eyeR, y: c.y - eyeR, width: eyeR * 2, height: eyeR * 2)), with: .color(isDark ? Color(red: 0.02, green: 0.03, blue: 0.06) : Color(red: 0.86, green: 0.90, blue: 0.95)))
      ctx.stroke(Path(ellipseIn: CGRect(x: c.x - eyeR, y: c.y - eyeR, width: eyeR * 2, height: eyeR * 2)), with: .color(ink.opacity(0.36)), lineWidth: max(0.65, s * 0.010))
      return
    }

    // Minimalist silk wind streamlines
    let bands = min(4, 2 + lv / 3)
    glowLayer(in: &ctx, blur: s * 0.028) { g in
      for b in 0..<bands {
        let yBase = c.y + (CGFloat(b) - CGFloat(bands - 1) / 2.0) * s * 0.14
        var wave = Path()
        for i in 0...28 {
          let t = CGFloat(i) / 28.0
          let x = c.x - s * 0.42 + t * s * 0.84
          let amp = s * CGFloat(0.026 + Double(lv) * 0.004)
          let y = yBase + CGFloat(sin(Double(t) * (4.0 + Double(lv) * 0.25) - phase * (1.5 + Double(b) * 0.22))) * amp
          if i == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
        }
        g.stroke(wave, with: .linearGradient(Gradient(colors: [.clear, b % 2 == 0 ? primary : secondary, .clear]), startPoint: CGPoint(x: c.x - s * 0.42, y: yBase), endPoint: CGPoint(x: c.x + s * 0.42, y: yBase)),
                 style: StrokeStyle(lineWidth: s * CGFloat(0.020 + Double(lv) * 0.0016), lineCap: .round))
      }
    }
    addLayer(in: &ctx) { g in
      for b in 0..<bands {
        let yBase = c.y + (CGFloat(b) - CGFloat(bands - 1) / 2.0) * s * 0.14
        var wave = Path()
        for i in 0...28 {
          let t = CGFloat(i) / 28.0
          let x = c.x - s * 0.42 + t * s * 0.84
          let amp = s * CGFloat(0.026 + Double(lv) * 0.004)
          let y = yBase + CGFloat(sin(Double(t) * (4.0 + Double(lv) * 0.25) - phase * (1.5 + Double(b) * 0.22))) * amp
          if i == 0 { wave.move(to: CGPoint(x: x, y: y)) } else { wave.addLine(to: CGPoint(x: x, y: y)) }
        }
        g.stroke(wave, with: .linearGradient(Gradient(colors: [.clear, ink.opacity(0.62), .clear]), startPoint: CGPoint(x: c.x - s * 0.42, y: yBase), endPoint: CGPoint(x: c.x + s * 0.42, y: yBase)),
                 style: StrokeStyle(lineWidth: max(0.65, s * 0.0085), lineCap: .round))
      }
    }
  }

  // MARK: - 4. Cosmos (韦伯级深空天体物理)

  private func drawCosmos(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    drawStarfield(&ctx, c: c, s: s, count: lv == 13 ? 28 : 20, warp: lv == 13)

    if lv <= 1 {
      // Shimmering nebula & central hero star with diffraction flare
      glowLayer(in: &ctx, blur: s * 0.09) { g in
        g.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.28, y: c.y - s * 0.20, width: s * 0.56, height: s * 0.40)),
               with: .color(primary.opacity(0.45)))
      }
      drawLensFlare(&ctx, at: c, radius: s * 0.12, color: secondary, rotation: phase * 0.25)
      return
    }

    if lv <= 3 {
      // Blazing comet / atmospheric meteor with glowing dual plasma + dust tails
      let hx = c.x + s * 0.15, hy = c.y - s * 0.11
      glowLayer(in: &ctx, blur: s * 0.045) { g in
        var tail = Path()
        tail.move(to: CGPoint(x: hx, y: hy))
        tail.addQuadCurve(to: CGPoint(x: c.x - s * 0.40, y: c.y + s * 0.24), control: CGPoint(x: c.x - s * 0.12, y: c.y - s * 0.02))
        g.stroke(tail, with: .linearGradient(Gradient(colors: [.white, primary, .clear]), startPoint: CGPoint(x: hx, y: hy), endPoint: CGPoint(x: c.x - s * 0.40, y: c.y + s * 0.24)),
                 style: StrokeStyle(lineWidth: s * 0.13, lineCap: .round))
      }
      if lv == 3 {
        var ion = Path()
        ion.move(to: CGPoint(x: hx, y: hy))
        ion.addLine(to: CGPoint(x: c.x - s * 0.42, y: c.y + s * 0.10))
        addLayer(in: &ctx) { g in
          g.stroke(ion, with: .linearGradient(Gradient(colors: [Color(hex: "#E0F2FE"), Color(hex: "#38BDF8"), .clear]), startPoint: CGPoint(x: hx, y: hy), endPoint: CGPoint(x: c.x - s * 0.42, y: c.y + s * 0.10)),
                   style: StrokeStyle(lineWidth: s * 0.032, lineCap: .round))
        }
      }
      drawLensFlare(&ctx, at: CGPoint(x: hx, y: hy), radius: s * 0.10, color: secondary)
      return
    }

    if lv <= 5 {
      // 3D sphere-shaded ringed planet with atmospheric Fresnel glow & depth-sorted Saturn rings
      let pR = s * (lv == 5 ? 0.165 : 0.125)
      var t = CGAffineTransform.identity
      t = t.translatedBy(x: c.x, y: c.y).rotated(by: -0.34).translatedBy(x: -c.x, y: -c.y)

      // Back ring arc
      var backRing = Path()
      backRing.addArc(center: c, radius: s * 0.36, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
      var flatten = CGAffineTransform.identity
      flatten = flatten.translatedBy(x: c.x, y: c.y).scaledBy(x: 1, y: 0.34).translatedBy(x: -c.x, y: -c.y)
      ctx.stroke(backRing.applying(flatten).applying(t), with: .color(primary.opacity(0.62)), style: StrokeStyle(lineWidth: s * (lv == 5 ? 0.055 : 0.018), lineCap: .round))

      // Back planet atmosphere bloom + 3D sphere
      glowLayer(in: &ctx, blur: s * 0.05) { g in
        g.fill(Path(ellipseIn: CGRect(x: c.x - pR * 1.15, y: c.y - pR * 1.15, width: pR * 2.3, height: pR * 2.3)),
               with: .color(secondary.opacity(0.55)))
      }
      drawOrb3D(&ctx, center: c, radius: pR, light: .white, mid: primary, dark: Color(red: 0.03, green: 0.05, blue: 0.14))

      // Front ring arc
      var frontRing = Path()
      frontRing.addArc(center: c, radius: s * 0.36, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
      addLayer(in: &ctx) { g in
        g.stroke(frontRing.applying(flatten).applying(t), with: .color(primary.opacity(0.88)), style: StrokeStyle(lineWidth: s * (lv == 5 ? 0.055 : 0.020), lineCap: .round))
      }
      // Orbiting illuminated moon
      let ma = phase * 1.8
      let moonPos = CGPoint(x: c.x + CGFloat(cos(ma)) * s * 0.36, y: c.y + CGFloat(sin(ma)) * s * 0.36).applying(flatten).applying(t)
      drawOrb3D(&ctx, center: moonPos, radius: s * 0.038, light: .white, mid: Color(hex: "#CBD5E1"), dark: (isDark ? Color(hex: "#1E293B") : Color(hex: "#94A3B8")))
      return
    }

    if lv == 6 {
      // Soft solar sphere with gentle corona
      let sR = s * 0.20
      glowLayer(in: &ctx, blur: s * 0.06) { g in
        g.fill(starPath(center: c, outerR: s * (0.33 + 0.03 * CGFloat(sin(phase * 2.2))), innerR: s * 0.21, points: 10, rotation: phase * 0.35),
               with: .color(primary.opacity(0.42)))
      }
      drawOrb3D(&ctx, center: c, radius: sR, light: .white, mid: secondary, dark: primary)
      return
    }

    if lv == 7 || lv == 11 {
      // Pulsar / Neutron star with relativistic lighthouse gamma beams & magnetic loops
      let ba = phase * (lv == 11 ? 3.2 : 2.1)
      let len = s * 0.46
      glowLayer(in: &ctx, blur: s * 0.045) { g in
        var b = Path()
        b.move(to: CGPoint(x: c.x - CGFloat(cos(ba)) * len, y: c.y - CGFloat(sin(ba)) * len))
        b.addLine(to: CGPoint(x: c.x + CGFloat(cos(ba)) * len, y: c.y + CGFloat(sin(ba)) * len))
        g.stroke(b, with: .color(secondary.opacity(0.95)), style: StrokeStyle(lineWidth: s * 0.11, lineCap: .round))
      }
      addLayer(in: &ctx) { g in
        var b = Path()
        b.move(to: CGPoint(x: c.x - CGFloat(cos(ba)) * len, y: c.y - CGFloat(sin(ba)) * len))
        b.addLine(to: CGPoint(x: c.x + CGFloat(cos(ba)) * len, y: c.y + CGFloat(sin(ba)) * len))
        g.stroke(b, with: .color(.white.opacity(0.95)), style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round))
      }
      if lv == 11 {
        for side in [-1.0, 1.0] {
          let lr = s * 0.22
          ctx.stroke(Path(ellipseIn: CGRect(x: c.x + CGFloat(side) * s * 0.15 - lr * 0.65, y: c.y - lr, width: lr * 1.3, height: lr * 2)),
                     with: .color(primary.opacity(0.7)), lineWidth: s * 0.016)
        }
      }
      drawLensFlare(&ctx, at: c, radius: s * 0.14, color: secondary, rotation: ba)
      return
    }

    if lv == 12 {
      // Minimalist champagne-gold black hole with delicate photon ring
      let eh = s * 0.155
      let diskGold = Color(hex: "#E5D4B8")
      let ringPearl = Color(hex: "#F1E9D8")
      glowLayer(in: &ctx, blur: s * 0.04) { g in
        var jet = Path()
        jet.move(to: CGPoint(x: c.x, y: c.y - s * 0.42))
        jet.addLine(to: CGPoint(x: c.x, y: c.y + s * 0.42))
        g.stroke(jet, with: .linearGradient(Gradient(colors: [.clear, secondary, .white, secondary, .clear]), startPoint: CGPoint(x: c.x, y: c.y - s * 0.42), endPoint: CGPoint(x: c.x, y: c.y + s * 0.42)),
                 style: StrokeStyle(lineWidth: s * 0.030, lineCap: .round))
        g.stroke(Path(ellipseIn: CGRect(x: c.x - eh * 1.07, y: c.y - eh * 1.07, width: eh * 2.14, height: eh * 2.14)),
                 with: .color(diskGold.opacity(0.75)), lineWidth: s * 0.026)
        g.stroke(Path(ellipseIn: CGRect(x: c.x - s * 0.39, y: c.y - s * 0.078, width: s * 0.78, height: s * 0.156)),
                 with: .color(diskGold.opacity(0.68)), style: StrokeStyle(lineWidth: s * 0.032))
      }
      ctx.fill(Path(ellipseIn: CGRect(x: c.x - eh, y: c.y - eh, width: eh * 2, height: eh * 2)), with: .color(isDark ? .black : Color(red: 0.14, green: 0.18, blue: 0.26)))
      addLayer(in: &ctx) { g in
        g.stroke(Path(ellipseIn: CGRect(x: c.x - eh, y: c.y - eh, width: eh * 2, height: eh * 2)),
                 with: .color(ringPearl.opacity(0.9)), lineWidth: max(0.8, s * 0.012))
        var frontDisk = Path()
        frontDisk.addArc(center: c, radius: s * 0.39, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        var flat = CGAffineTransform.identity
        flat = flat.translatedBy(x: c.x, y: c.y).scaledBy(x: 1, y: 0.20).translatedBy(x: -c.x, y: -c.y)
        g.stroke(frontDisk.applying(flat), with: .linearGradient(Gradient(colors: [.clear, .white, diskGold, .clear]),
                                                                startPoint: CGPoint(x: c.x - s * 0.39, y: c.y), endPoint: CGPoint(x: c.x + s * 0.39, y: c.y)),
                 style: StrokeStyle(lineWidth: s * 0.018, lineCap: .round))
      }
      return
    }

    // Lv.8, 9, 10, 13: Crisp fine expanding rings + refined glint
    glowLayer(in: &ctx, blur: s * 0.036) { g in
      let rings = lv == 13 ? 3 : 2
      for i in 0..<rings {
        let w = (phase * 0.72 + Double(i) / Double(rings)).truncatingRemainder(dividingBy: 1.0)
        let rr = s * CGFloat(0.10 + w * 0.34)
        g.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                 with: .color((i % 2 == 0 ? primary : secondary).opacity((1 - w) * 0.75)), lineWidth: max(0.9, s * 0.018))
      }
    }
    drawLensFlare(&ctx, at: c, radius: s * 0.14, color: secondary, rotation: phase * 0.55)
  }

  // MARK: - 5. Cultivation (电影级仙侠灵气法阵)

  private func drawCultivation(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    if lv == 0 {
      // Unfolding luminous jade lotus petals in mist
      glowLayer(in: &ctx, blur: s * 0.045) { g in
        for i in 0..<6 {
          let a = phase * 0.4 + Double(i) * (.pi / 3)
          let pc = CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.13, y: c.y + CGFloat(sin(a)) * s * 0.13)
          g.fill(Path(ellipseIn: CGRect(x: pc.x - s * 0.09, y: pc.y - s * 0.09, width: s * 0.18, height: s * 0.18)),
                 with: .color(primary.opacity(0.42)))
        }
      }
      drawOrb3D(&ctx, center: c, radius: s * 0.10, light: .white, mid: primary, dark: Color(hex: "#064E3B"))
      return
    }

    if lv == 7 {
      // 3D-shaded luminous Yin-Yang Taiji inside swirling dual Qi streams
      let tr = s * 0.25
      let rot = phase * 1.4
      glowLayer(in: &ctx, blur: s * 0.05) { g in
        g.stroke(Path(ellipseIn: CGRect(x: c.x - tr, y: c.y - tr, width: tr * 2, height: tr * 2)),
                 with: .color(primary.opacity(0.8)), lineWidth: s * 0.04)
      }
      var whiteHalf = Path()
      whiteHalf.addArc(center: c, radius: tr, startAngle: .radians(rot), endAngle: .radians(rot + .pi), clockwise: false)
      whiteHalf.closeSubpath()
      ctx.fill(Path(ellipseIn: CGRect(x: c.x - tr, y: c.y - tr, width: tr * 2, height: tr * 2)), with: .color(isDark ? Color(red: 0.02, green: 0.04, blue: 0.10) : Color(red: 0.18, green: 0.24, blue: 0.36)))
      ctx.fill(whiteHalf, with: .color(.white.opacity(0.92)))
      let p1 = CGPoint(x: c.x + CGFloat(cos(rot + .pi / 2)) * tr * 0.5, y: c.y + CGFloat(sin(rot + .pi / 2)) * tr * 0.5)
      let p2 = CGPoint(x: c.x - CGFloat(cos(rot + .pi / 2)) * tr * 0.5, y: c.y - CGFloat(sin(rot + .pi / 2)) * tr * 0.5)
      ctx.fill(Path(ellipseIn: CGRect(x: p1.x - tr * 0.5, y: p1.y - tr * 0.5, width: tr, height: tr)), with: .color(.white.opacity(0.92)))
      ctx.fill(Path(ellipseIn: CGRect(x: p2.x - tr * 0.5, y: p2.y - tr * 0.5, width: tr, height: tr)), with: .color(isDark ? Color(red: 0.02, green: 0.04, blue: 0.10) : Color(red: 0.18, green: 0.24, blue: 0.36)))
      drawOrb3D(&ctx, center: p1, radius: tr * 0.17, light: Color(hex: "#38BDF8"), mid: Color(hex: "#0F172A"), dark: .black)
      drawOrb3D(&ctx, center: p2, radius: tr * 0.17, light: .white, mid: Color(hex: "#FEF08A"), dark: Color(hex: "#F59E0B"))
      return
    }

    if lv == 8 {
      // 6 glowing flying spirit swords orbiting with curved trails
      for i in 0..<6 {
        let a = phase * 2.0 + Double(i) * (.pi / 3)
        drawTaperedArc(&ctx, center: c, radius: s * 0.30, startAngle: a - 0.85, span: 0.85, maxWidth: s * 0.04, color: primary)
        let tip = CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.30, y: c.y + CGFloat(sin(a)) * s * 0.30)
        drawLensFlare(&ctx, at: tip, radius: s * 0.036, color: secondary, rotation: a)
      }
      drawOrb3D(&ctx, center: c, radius: s * 0.11, light: .white, mid: secondary, dark: primary)
      return
    }

    if lv == 9 {
      // Serene hex barrier + single delicate lightning arc
      let domeR = s * 0.24
      glowLayer(in: &ctx, blur: s * 0.03) { g in
        g.stroke(polyPath(center: c, radius: domeR, sides: 6, rotation: phase * 0.32), with: .color(secondary.opacity(0.68)), lineWidth: s * 0.016)
      }
      drawBolt(&ctx, from: CGPoint(x: c.x - s * 0.16, y: c.y - s * 0.44), to: CGPoint(x: c.x, y: c.y - domeR * 0.82), segs: 5, jitter: s * 0.04, color: primary, width: s * 0.014, seed: 1)
      drawOrb3D(&ctx, center: c, radius: s * 0.085, light: .white, mid: primary, dark: Color(hex: "#3B4258"))
      return
    }

    if lv == 13 {
      // Slender pearl-mist ascension pillar
      glowLayer(in: &ctx, blur: s * 0.045) { g in
        let beam = CGRect(x: c.x - s * 0.07, y: c.y - s * 0.46, width: s * 0.14, height: s * 0.92)
        g.fill(Path(beam), with: .linearGradient(Gradient(colors: [.clear, primary.opacity(0.5), .white.opacity(0.65), primary.opacity(0.5), .clear]), startPoint: CGPoint(x: beam.minX, y: c.y), endPoint: CGPoint(x: beam.maxX, y: c.y)))
      }
      for k in 0..<2 {
        drawTaperedArc(&ctx, center: c, radius: s * 0.30, startAngle: phase * 1.8 + Double(k) * .pi, span: 1.5, maxWidth: s * 0.028, color: k == 0 ? secondary : primary)
      }
      drawLensFlare(&ctx, at: c, radius: s * 0.12, color: Color(hex: "#EFE6CE"), rotation: phase * 0.5)
      return
    }

    // Minimalist sacred mandala rings
    let rings = min(2, 1 + lv / 5)
    glowLayer(in: &ctx, blur: s * 0.025) { g in
      for k in 0..<rings {
        let rr = s * CGFloat(0.22 + Double(k) * 0.105)
        let dir = k % 2 == 0 ? 1.0 : -1.0
        g.stroke(polyPath(center: c, radius: rr, sides: k == 0 ? 6 : 8, rotation: phase * dir * 0.6),
                 with: .color((k % 2 == 0 ? primary : secondary).opacity(0.75)), lineWidth: s * 0.015)
      }
    }
    addLayer(in: &ctx) { g in
      for k in 0..<rings {
        let rr = s * CGFloat(0.22 + Double(k) * 0.105)
        let dir = k % 2 == 0 ? 1.0 : -1.0
        g.stroke(polyPath(center: c, radius: rr, sides: k == 0 ? 6 : 8, rotation: phase * dir * 0.6),
                 with: .color(ink.opacity(0.55)), lineWidth: max(0.65, s * 0.008))
      }
    }
    drawOrb3D(&ctx, center: c, radius: s * 0.10, light: .white, mid: primary, dark: (isDark ? Color(hex: "#334155") : Color(hex: "#64748B")))
  }

  // MARK: - 6. Wuxia (写意水墨与凌厉剑光)

  private func drawWuxia(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    // Organic ink-wash mountain mist
    glowLayer(in: &ctx, blur: s * 0.075) { g in
      g.fill(Path(ellipseIn: CGRect(x: c.x - s * 0.38, y: c.y + s * 0.04, width: s * 0.76, height: s * 0.36)),
             with: .color(primary.opacity(0.22)))
    }
    if lv == 0 {
      for i in 0..<2 {
        let w = (phase * 0.55 + Double(i) * 0.5).truncatingRemainder(dividingBy: 1.0)
        let rr = s * CGFloat(0.08 + w * 0.32)
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)),
                   with: .color(ink.opacity((1 - w) * 0.55)), lineWidth: s * 0.016)
      }
      drawOrb3D(&ctx, center: c, radius: s * 0.048, light: .white, mid: primary, dark: Color(hex: "#0F172A"))
      return
    }
    if lv == 12 {
      // Shattering dimensional void fracture cracks
      for i in 0..<5 {
        let a = Double(i) * (2 * .pi / 5.0) + 0.35
        let target = CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.44, y: c.y + CGFloat(sin(a)) * s * 0.44)
        drawBolt(&ctx, from: c, to: target, segs: 5, jitter: s * 0.055, color: i % 2 == 0 ? secondary : primary, width: s * 0.02, seed: Double(i))
      }
      drawLensFlare(&ctx, at: c, radius: s * 0.12, color: .white)
      return
    }
    // Zen calligraphic crescent sword-light slashes
    let slashes = min(3, 1 + lv / 4)
    glowLayer(in: &ctx, blur: s * 0.024) { g in
      for i in 0..<slashes {
        let a = phase * (1.4 + Double(lv) * 0.08) + Double(i) * (2 * .pi / Double(slashes))
        drawTaperedArc(&g, center: c, radius: s * CGFloat(0.24 + Double(i % 2) * 0.08), startAngle: a, span: 1.45, maxWidth: s * 0.042, color: i % 2 == 0 ? primary : secondary)
      }
    }
    addLayer(in: &ctx) { g in
      for i in 0..<slashes {
        let a = phase * (1.4 + Double(lv) * 0.08) + Double(i) * (2 * .pi / Double(slashes))
        drawTaperedArc(&g, center: c, radius: s * CGFloat(0.24 + Double(i % 2) * 0.08), startAngle: a, span: 1.45, maxWidth: s * 0.014, color: ink)
      }
    }
    if lv >= 9 {
      drawLensFlare(&ctx, at: c, radius: s * 0.13, color: secondary, rotation: phase * 1.4)
    }
  }

  // MARK: - 7. Magic (奇异博士级奥术星环与粒子火花)

  private func drawMagic(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    if lv == 0 {
      // Faceted glowing levitating arcane prism crystal
      let bob = CGFloat(sin(phase * 1.4)) * s * 0.03
      let crystal = polyPath(center: CGPoint(x: c.x, y: c.y + bob), radius: s * 0.19, sides: 4, rotation: .pi / 2)
      glowLayer(in: &ctx, blur: s * 0.05) { g in g.fill(crystal, with: .color(primary.opacity(0.85))) }
      ctx.fill(crystal, with: .linearGradient(Gradient(colors: [.white, primary, secondary]), startPoint: CGPoint(x: c.x, y: c.y - s * 0.20), endPoint: CGPoint(x: c.x, y: c.y + s * 0.20)))
      drawLensFlare(&ctx, at: CGPoint(x: c.x, y: c.y + bob - s * 0.05), radius: s * 0.075, color: .white)
      return
    }
    let sides = min(8, 3 + lv / 2)
    let tiers = lv >= 9 ? 2 : 1
    glowLayer(in: &ctx, blur: s * 0.026) { g in
      for t in 0..<tiers {
        let rr = s * CGFloat(0.21 + Double(t) * 0.115)
        let dir = t % 2 == 0 ? 1.0 : -1.0
        let col = t % 2 == 0 ? primary : secondary
        g.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(col.opacity(0.85)), lineWidth: s * 0.014)
        g.stroke(polyPath(center: c, radius: rr, sides: sides, rotation: phase * dir * (0.7 + Double(t) * 0.22)), with: .color(col.opacity(0.82)), lineWidth: s * 0.014)
      }
    }
    // Fine watchmaker-engraved geometric core & 4 serene orbiting micro-stars
    addLayer(in: &ctx) { g in
      for t in 0..<tiers {
        let rr = s * CGFloat(0.21 + Double(t) * 0.115)
        let dir = t % 2 == 0 ? 1.0 : -1.0
        g.stroke(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(ink.opacity(0.55)), style: StrokeStyle(lineWidth: max(0.6, s * 0.008), dash: [s * 0.032, s * 0.022]))
        g.stroke(polyPath(center: c, radius: rr, sides: sides, rotation: phase * dir * (0.7 + Double(t) * 0.22)), with: .color(ink.opacity(0.62)), lineWidth: max(0.6, s * 0.008))
      }
      for i in 0..<4 {
        let a = phase * 1.15 + Double(i) * (.pi / 2.0)
        let outR = s * CGFloat(0.24 + Double(tiers) * 0.09)
        let pt = CGPoint(x: c.x + CGFloat(cos(a)) * outR, y: c.y + CGFloat(sin(a)) * outR)
        let rDot = max(1.0, s * 0.012)
        g.fill(Path(ellipseIn: CGRect(x: pt.x - rDot, y: pt.y - rDot, width: rDot * 2, height: rDot * 2)), with: .color(ink.opacity(0.75)))
      }
    }
    drawLensFlare(&ctx, at: c, radius: s * 0.085, color: secondary, rotation: phase * 0.7)
  }

  // MARK: - 8. Gaming (3A 电竞金属浮雕徽章)

  private func drawGaming(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    if lv == 0 {
      // Tactical matchmaking radar cone
      glowLayer(in: &ctx, blur: s * 0.035) { g in
        let r = s * 0.29
        g.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(primary), lineWidth: s * 0.024)
      }
      var sweep = Path(); sweep.move(to: c)
      sweep.addArc(center: c, radius: s * 0.29, startAngle: .radians(phase * 1.8 - 0.9), endAngle: .radians(phase * 1.8), clockwise: false)
      sweep.closeSubpath()
      addLayer(in: &ctx) { g in
        g.fill(sweep, with: .conicGradient(Gradient(colors: [.clear, secondary.opacity(0.7)]), center: c, angle: .radians(phase * 1.8 - 0.9)))
      }
      drawOrb3D(&ctx, center: c, radius: s * 0.055, light: .white, mid: secondary, dark: Color(hex: "#0F172A"))
      return
    }
    // Volumetric stage wings at Gold+
    if lv >= 4 {
      let spread = CGFloat(min(1.0, Double(lv - 3) / 6.0))
      for side in [-1.0, 1.0] {
        let sx = CGFloat(side)
        var w = Path()
        w.move(to: CGPoint(x: c.x + sx * s * 0.14, y: c.y - s * 0.02))
        w.addLine(to: CGPoint(x: c.x + sx * s * (0.28 + 0.14 * spread), y: c.y - s * 0.18))
        w.addLine(to: CGPoint(x: c.x + sx * s * (0.23 + 0.11 * spread), y: c.y + s * 0.10))
        w.closeSubpath()
        glowLayer(in: &ctx, blur: s * 0.022) { g in g.fill(w, with: .color(secondary.opacity(0.45))) }
        ctx.fill(w, with: .linearGradient(Gradient(colors: [.white.opacity(0.78), secondary.opacity(0.75), primary.opacity(0.6)]), startPoint: CGPoint(x: c.x + sx * s * 0.36, y: c.y - s * 0.18), endPoint: CGPoint(x: c.x, y: c.y + s * 0.1)))
      }
    }
    // True 3D bevel-shaded split metallic shield
    var leftHalf = Path()
    leftHalf.move(to: CGPoint(x: c.x, y: c.y - s * 0.23))
    leftHalf.addLine(to: CGPoint(x: c.x - s * 0.19, y: c.y - s * 0.13))
    leftHalf.addLine(to: CGPoint(x: c.x - s * 0.15, y: c.y + s * 0.10))
    leftHalf.addLine(to: CGPoint(x: c.x, y: c.y + s * 0.26))
    leftHalf.closeSubpath()
    var rightHalf = Path()
    rightHalf.move(to: CGPoint(x: c.x, y: c.y - s * 0.23))
    rightHalf.addLine(to: CGPoint(x: c.x + s * 0.19, y: c.y - s * 0.13))
    rightHalf.addLine(to: CGPoint(x: c.x + s * 0.15, y: c.y + s * 0.10))
    rightHalf.addLine(to: CGPoint(x: c.x, y: c.y + s * 0.26))
    rightHalf.closeSubpath()
    ctx.fill(leftHalf, with: .linearGradient(Gradient(colors: [.white.opacity(0.84), primary.opacity(0.78)]), startPoint: CGPoint(x: c.x - s * 0.18, y: c.y - s * 0.20), endPoint: CGPoint(x: c.x, y: c.y + s * 0.22)))
    ctx.fill(rightHalf, with: .linearGradient(Gradient(colors: [primary.opacity(0.72), (isDark ? Color(red: 0.16, green: 0.18, blue: 0.25) : primary.opacity(0.45))]), startPoint: CGPoint(x: c.x, y: c.y - s * 0.20), endPoint: CGPoint(x: c.x + s * 0.18, y: c.y + s * 0.22)))

    // Crown at GM+ (pale champagne-gold)
    if lv >= 9 {
      var crown = Path()
      crown.move(to: CGPoint(x: c.x - s * 0.12, y: c.y - s * 0.25))
      crown.addLine(to: CGPoint(x: c.x - s * 0.14, y: c.y - s * 0.36))
      crown.addLine(to: CGPoint(x: c.x - s * 0.05, y: c.y - s * 0.30))
      crown.addLine(to: CGPoint(x: c.x, y: c.y - s * 0.39))
      crown.addLine(to: CGPoint(x: c.x + s * 0.05, y: c.y - s * 0.30))
      crown.addLine(to: CGPoint(x: c.x + s * 0.14, y: c.y - s * 0.36))
      crown.addLine(to: CGPoint(x: c.x + s * 0.12, y: c.y - s * 0.25))
      crown.closeSubpath()
      glowLayer(in: &ctx, blur: s * 0.022) { g in g.fill(crown, with: .color(Color(hex: "#ECE0C8").opacity(0.55))) }
      ctx.fill(crown, with: .linearGradient(Gradient(colors: [.white.opacity(0.92), Color(hex: "#ECE0C8"), Color(hex: "#C4B08A")]), startPoint: CGPoint(x: c.x, y: c.y - s * 0.39), endPoint: CGPoint(x: c.x, y: c.y - s * 0.25)))
    }
    drawLensFlare(&ctx, at: c, radius: s * 0.08, color: secondary)
  }

  // MARK: - 9. Engineer (Apple Keynote 全息科技视觉)

  private func drawEngineer(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    if lv == 0 {
      // Backlit 3D ceramic coffee mug + volumetric curling steam clouds
      let mugRect = CGRect(x: c.x - s * 0.17, y: c.y - s * 0.02, width: s * 0.29, height: s * 0.24)
      ctx.fill(RoundedRectangle(cornerRadius: s * 0.05).path(in: mugRect),
               with: .linearGradient(Gradient(colors: [.white.opacity(0.9), primary, Color(red: 0.22, green: 0.16, blue: 0.12)]),
                                     startPoint: CGPoint(x: mugRect.minX, y: mugRect.midY), endPoint: CGPoint(x: mugRect.maxX, y: mugRect.midY)))
      var handle = Path()
      handle.addArc(center: CGPoint(x: mugRect.maxX, y: mugRect.midY), radius: s * 0.07, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
      ctx.stroke(handle, with: .color(primary), style: StrokeStyle(lineWidth: s * 0.035, lineCap: .round))
      glowLayer(in: &ctx, blur: s * 0.025) { g in
        for i in 0..<2 {
          let sx = c.x - s * 0.07 + CGFloat(i) * s * 0.10
          var steam = Path()
          for k in 0...12 {
            let t = CGFloat(k) / 12.0
            let y = c.y - s * 0.05 - t * s * 0.24
            let x = sx + CGFloat(sin(phase * 1.4 + Double(i) * 1.6 + Double(t) * 4.0)) * s * 0.028
            if k == 0 { steam.move(to: CGPoint(x: x, y: y)) } else { steam.addLine(to: CGPoint(x: x, y: y)) }
          }
          g.stroke(steam, with: .linearGradient(Gradient(colors: [ink.opacity(0.45), .clear]), startPoint: CGPoint(x: sx, y: c.y - s * 0.05), endPoint: CGPoint(x: sx, y: c.y - s * 0.29)),
                   style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round))
        }
      }
      return
    }

    if lv <= 2 {
      // Minimalist frosted terminal screen
      let box = RoundedRectangle(cornerRadius: s * 0.07).path(in: CGRect(x: c.x - s * 0.30, y: c.y - s * 0.22, width: s * 0.60, height: s * 0.44))
      ctx.fill(box, with: .color((isDark ? Color(red: 0.04, green: 0.07, blue: 0.08).opacity(0.75) : primary.opacity(0.14))))
      ctx.stroke(box, with: .color(primary.opacity(0.45)), lineWidth: max(0.7, s * 0.012))
      var prompt = Path()
      prompt.move(to: CGPoint(x: c.x - s * 0.18, y: c.y - s * 0.09))
      prompt.addLine(to: CGPoint(x: c.x - s * 0.06, y: c.y))
      prompt.addLine(to: CGPoint(x: c.x - s * 0.18, y: c.y + s * 0.09))
      glowLayer(in: &ctx, blur: s * 0.02) { g in
        g.stroke(prompt, with: .color(primary), style: StrokeStyle(lineWidth: s * 0.030, lineCap: .round, lineJoin: .round))
      }
      addLayer(in: &ctx) { g in
        g.stroke(prompt, with: .color(ink.opacity(0.82)), style: StrokeStyle(lineWidth: max(0.8, s * 0.014), lineCap: .round, lineJoin: .round))
        if sin(phase * 3.8) > -0.2 {
          var cur = Path()
          cur.move(to: CGPoint(x: c.x + s * 0.02, y: c.y + s * 0.09))
          cur.addLine(to: CGPoint(x: c.x + s * 0.18, y: c.y + s * 0.09))
          g.stroke(cur, with: .color(secondary), style: StrokeStyle(lineWidth: s * 0.024, lineCap: .round))
        }
      }
      return
    }

    if lv <= 4 {
      // Minimalist Git branch topology
      glowLayer(in: &ctx, blur: s * 0.02) { g in
        var main = Path(); main.move(to: CGPoint(x: c.x - s * 0.34, y: c.y + s * 0.09)); main.addLine(to: CGPoint(x: c.x + s * 0.34, y: c.y + s * 0.09))
        g.stroke(main, with: .color(primary), style: StrokeStyle(lineWidth: s * 0.024, lineCap: .round))
        var feat = Path(); feat.move(to: CGPoint(x: c.x - s * 0.22, y: c.y + s * 0.09))
        feat.addQuadCurve(to: CGPoint(x: c.x, y: c.y - s * 0.13), control: CGPoint(x: c.x - s * 0.14, y: c.y - s * 0.13))
        feat.addLine(to: CGPoint(x: c.x + s * 0.14, y: c.y - s * 0.13))
        feat.addQuadCurve(to: CGPoint(x: c.x + s * 0.24, y: c.y + s * 0.09), control: CGPoint(x: c.x + s * 0.24, y: c.y - s * 0.13))
        g.stroke(feat, with: .color(secondary), style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round))
      }
      let nodes = [CGPoint(x: c.x - s * 0.22, y: c.y + s * 0.09), CGPoint(x: c.x, y: c.y - s * 0.13), CGPoint(x: c.x + s * 0.14, y: c.y - s * 0.13), CGPoint(x: c.x + s * 0.24, y: c.y + s * 0.09)]
      for (idx, pt) in nodes.enumerated() {
        drawLensFlare(&ctx, at: pt, radius: idx == Int(phase * 1.4) % 4 ? s * 0.052 : s * 0.030, color: idx % 2 == 0 ? primary : secondary)
      }
      return
    }

    if lv <= 6 {
      // Calm fine code-rain
      let cols = 6
      glowLayer(in: &ctx, blur: s * 0.018) { g in
        for col in 0..<cols {
          let x = c.x - s * 0.34 + CGFloat(col) / CGFloat(cols - 1) * s * 0.68
          let scroll = (phase * (0.65 + Double(col % 3) * 0.22) + Double(col) * 0.29).truncatingRemainder(dividingBy: 1.0)
          let hy = c.y - s * 0.38 + CGFloat(scroll) * s * 0.76
          var rain = Path(); rain.move(to: CGPoint(x: x, y: max(c.y - s * 0.42, hy - s * 0.26))); rain.addLine(to: CGPoint(x: x, y: hy))
          g.stroke(rain, with: .linearGradient(Gradient(colors: [.clear, primary, ink.opacity(0.75)]), startPoint: CGPoint(x: x, y: hy - s * 0.26), endPoint: CGPoint(x: x, y: hy)),
                   style: StrokeStyle(lineWidth: s * 0.018, lineCap: .round, dash: [s * 0.032, s * 0.024]))
        }
      }
      return
    }

    if lv <= 10 {
      // 3D glowing microservice constellation with luminous packet beams
      let nodes = lv >= 9 ? 6 : 5
      let pts = (0..<nodes).map { i -> CGPoint in
        let a = phase * 0.45 + Double(i) * (2 * .pi / Double(nodes))
        return CGPoint(x: c.x + CGFloat(cos(a)) * s * 0.30, y: c.y + CGFloat(sin(a)) * s * 0.30)
      }
      glowLayer(in: &ctx, blur: s * 0.024) { g in
        for i in 0..<nodes {
          var e = Path(); e.move(to: c); e.addLine(to: pts[i]); e.addLine(to: pts[(i + 1) % nodes])
          g.stroke(e, with: .color(primary.opacity(0.75)), lineWidth: s * 0.020)
        }
      }
      for i in 0..<nodes {
        let pktT = CGFloat((phase * 1.5 + Double(i) * 0.21).truncatingRemainder(dividingBy: 1.0))
        let pkt = CGPoint(x: c.x + (pts[i].x - c.x) * pktT, y: c.y + (pts[i].y - c.y) * pktT)
        drawLensFlare(&ctx, at: pkt, radius: s * 0.032, color: secondary)
        drawOrb3D(&ctx, center: pts[i], radius: s * 0.044, light: .white, mid: primary, dark: Color(hex: "#0F172A"))
      }
      drawLensFlare(&ctx, at: c, radius: s * 0.095, color: .white)
      return
    }

    if lv <= 12 {
      // 3D backlit holographic globe with Fresnel atmosphere & orbiting data satellites
      let gr = s * 0.30
      glowLayer(in: &ctx, blur: s * 0.045) { g in
        g.fill(Path(ellipseIn: CGRect(x: c.x - gr, y: c.y - gr, width: gr * 2, height: gr * 2)),
               with: .color(primary.opacity(0.45)))
      }
      drawOrb3D(&ctx, center: c, radius: gr, light: primary.opacity(0.4), mid: (isDark ? Color(red: 0.04, green: 0.14, blue: 0.28) : primary.opacity(0.32)), dark: Color(red: 0.01, green: 0.03, blue: 0.08))
      for i in 0..<3 {
        let ew = gr * CGFloat(abs(cos(phase * 0.75 + Double(i) * (.pi / 3))))
        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - ew, y: c.y - gr, width: ew * 2, height: gr * 2)),
                   with: .color(primary.opacity(0.6)), lineWidth: max(0.7, s * 0.012))
      }
      drawTaperedArc(&ctx, center: c, radius: gr * 1.15, startAngle: phase * 1.6, span: 1.3, maxWidth: s * 0.028, color: secondary)
      drawLensFlare(&ctx, at: CGPoint(x: c.x + CGFloat(cos(phase * 1.6 + 1.3)) * gr * 1.15, y: c.y + CGFloat(sin(phase * 1.6 + 1.3)) * gr * 1.15), radius: s * 0.04, color: .white)
      return
    }

    // Lv.13: Slim architectural Tesseract Hypercube wireframe
    let outer = polyPath(center: c, radius: s * 0.32, sides: 4, rotation: phase * 0.75)
    let inner = polyPath(center: c, radius: s * 0.16, sides: 4, rotation: -phase * 1.1)
    glowLayer(in: &ctx, blur: s * 0.024) { g in
      g.stroke(outer, with: .color(primary), lineWidth: s * 0.018)
      g.stroke(inner, with: .color(secondary), lineWidth: s * 0.016)
      for i in 0..<4 {
        let oa = phase * 0.75 + Double(i) * (.pi / 2)
        let ia = -phase * 1.1 + Double(i) * (.pi / 2)
        var link = Path()
        link.move(to: CGPoint(x: c.x + CGFloat(cos(oa)) * s * 0.32, y: c.y + CGFloat(sin(oa)) * s * 0.32))
        link.addLine(to: CGPoint(x: c.x + CGFloat(cos(ia)) * s * 0.16, y: c.y + CGFloat(sin(ia)) * s * 0.16))
        g.stroke(link, with: .color(ink.opacity(0.85)), lineWidth: s * 0.014)
      }
    }
    addLayer(in: &ctx) { g in
      g.stroke(outer, with: .color(ink.opacity(0.68)), lineWidth: max(0.65, s * 0.009))
      g.stroke(inner, with: .color(ink.opacity(0.68)), lineWidth: max(0.65, s * 0.009))
    }
    drawLensFlare(&ctx, at: c, radius: s * 0.085, color: secondary, rotation: phase * 0.6)
  }

  // MARK: - 10. Custom (自定义主题)

  private func drawCustom(in ctx: inout GraphicsContext, c: CGPoint, s: CGFloat) {
    let sides = min(9, 3 + lv / 2)
    glowLayer(in: &ctx, blur: s * 0.035) { g in
      g.stroke(polyPath(center: c, radius: s * 0.28, sides: sides, rotation: phase * 0.9), with: .color(primary), lineWidth: s * 0.036)
      if lv >= 4 {
        g.stroke(starPath(center: c, outerR: s * 0.24, innerR: s * 0.11, points: max(4, sides - 1), rotation: -phase * 1.3), with: .color(secondary), lineWidth: s * 0.028)
      }
    }
    drawTaperedArc(&ctx, center: c, radius: s * 0.35, startAngle: phase * 1.4, span: 1.4, maxWidth: s * 0.032, color: secondary)
    drawLensFlare(&ctx, at: c, radius: s * 0.10, color: .white, rotation: phase * 0.6)
  }
}

/// Minimalist, needle-free, fresh-toned 270° outer speedometer ring.
/// Uses an airy inner hairline, 31 rounded radial ticks, and a whisper-slim outer progress arc
/// with a sky -> mint -> warm apricot -> peach coral -> sakura coral gradient.
struct HeroSpeedometerBezelView: View {
  /// Relative diameter of the inner ThemeStageAnimationView so it fits strictly inside the retainer aperture.
  static let innerStageRatio: CGFloat = 0.68

  static func freshColor(forFrac frac: Double, dark: Bool, overdrive: Double = 0) -> Color {
    SpeedometerBezelRenderer.freshColor(forFrac: frac, dark: dark, overdrive: overdrive)
  }

  let heat: Double
  var overdrive: Double = 0
  let accent: Color
  var animating: Bool = true
  var isActive: Bool = false
  var staticPhase: Double? = nil

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var contrast

  private var shouldAnimate: Bool {
    staticPhase == nil && animating && !reduceMotion
  }

  var body: some View {
    let clampedHeat = max(0, min(1, heat))
    let clampedOver = max(0, min(1, overdrive))
    let dark = (colorScheme == .dark)
    let highContrast = (contrast == .increased)
    TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 1.0 / 12.0, paused: !shouldAnimate)) { timeline in
      let t = staticPhase ?? (shouldAnimate ? timeline.date.timeIntervalSinceReferenceDate : 0)
      Canvas { ctx, size in
        let renderer = SpeedometerBezelRenderer(
          heat: clampedHeat,
          overdrive: clampedOver,
          accent: accent,
          time: t,
          isActive: isActive,
          animated: shouldAnimate || staticPhase != nil,
          dark: dark,
          highContrast: highContrast
        )
        renderer.draw(in: &ctx, size: size)
      }
    }
    .drawingGroup(opaque: false)
    .allowsHitTesting(false)
  }
}

private struct SpeedometerBezelRenderer {
  let heat: Double
  let overdrive: Double
  let accent: Color
  let time: Double
  let isActive: Bool
  let animated: Bool
  let dark: Bool
  let highContrast: Bool

  func draw(in ctx: inout GraphicsContext, size: CGSize) {
    let s = min(size.width, size.height)
    guard s > 20 else { return }
    let c = CGPoint(x: size.width / 2, y: size.height / 2)

    let innerRingR = s * 0.344
    let minorInnerR = s * 0.422
    let majorInnerR = s * 0.404
    let tickOuterR = s * 0.464
    let guideR = s * 0.484

    // Subtle inner framing hairline keeping the stage strictly separated
    let innerLineColor = dark
      ? Color.white.opacity(highContrast ? 0.28 : 0.16)
      : Color.black.opacity(highContrast ? 0.22 : 0.10)
    ctx.stroke(
      Path(ellipseIn: CGRect(x: c.x - innerRingR, y: c.y - innerRingR, width: innerRingR * 2, height: innerRingR * 2)),
      with: .color(innerLineColor),
      style: StrokeStyle(lineWidth: max(0.75, s * 0.007))
    )

    // Whisper-slim outer 270° guide arc (bottom 90° left completely open & clean)
    var guideArc = Path()
    guideArc.addArc(center: c, radius: guideR, startAngle: .degrees(135), endAngle: .degrees(405), clockwise: false)
    let guideColor = dark
      ? Color.white.opacity(highContrast ? 0.24 : 0.14)
      : Color.black.opacity(highContrast ? 0.22 : 0.11)
    ctx.stroke(
      guideArc,
      with: .color(guideColor),
      style: StrokeStyle(lineWidth: max(0.8, s * 0.008), lineCap: .round)
    )

    let activeFrac = max(0.0, min(1.0, heat))

    // Sleek outer fresh-gradient progress trace (no needle, no orbiting dot)
    if activeFrac > 0.005 {
      let steps = 24
      let traceWidth = max(1.5, s * 0.014)
      if dark {
        ctx.drawLayer { g in
          g.blendMode = .plusLighter
          for i in 0..<steps {
            let f0 = activeFrac * Double(i) / Double(steps)
            let f1 = activeFrac * Double(i + 1) / Double(steps)
            let fMid = (f0 + f1) * 0.5
            let a0 = 135.0 + f0 * 270.0
            let a1 = 135.0 + f1 * 270.0 + (i < steps - 1 ? 0.7 : 0.0)
            var seg = Path()
            seg.addArc(center: c, radius: guideR, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
            g.stroke(
              seg,
              with: .color(Self.freshColor(forFrac: fMid, dark: true, overdrive: overdrive).opacity(0.22)),
              style: StrokeStyle(lineWidth: traceWidth * 2.2, lineCap: .round)
            )
          }
        }
      }
      for i in 0..<steps {
        let f0 = activeFrac * Double(i) / Double(steps)
        let f1 = activeFrac * Double(i + 1) / Double(steps)
        let fMid = (f0 + f1) * 0.5
        let a0 = 135.0 + f0 * 270.0
        let a1 = 135.0 + f1 * 270.0 + (i < steps - 1 ? 0.7 : 0.0)
        var seg = Path()
        seg.addArc(center: c, radius: guideR, startAngle: .degrees(a0), endAngle: .degrees(a1), clockwise: false)
        ctx.stroke(
          seg,
          with: .color(Self.freshColor(forFrac: fMid, dark: dark, overdrive: overdrive)),
          style: StrokeStyle(lineWidth: traceWidth, lineCap: .round)
        )
      }
    }

    // 31 minimalist radial ticks (0...30, every 9°, major every 5th tick)
    let totalTicks = 30
    let frontierIndex = heat > 0.01 ? Int((activeFrac * Double(totalTicks)).rounded(.down)) : -1
    let frontierPulse = (isActive && animated) ? (0.72 + 0.28 * sin(time * 3.8)) : 1.0

    for i in 0...totalTicks {
      let frac = Double(i) / Double(totalTicks)
      let deg = 135.0 + frac * 270.0
      let rad = deg * .pi / 180.0
      let cosT = CGFloat(cos(rad))
      let sinT = CGFloat(sin(rad))
      let isMajor = (i % 5 == 0)
      let isRedZone = frac >= 0.80
      let isLit = (heat > 0.01 && frac <= activeFrac)
      let innerR = isMajor ? majorInnerR : minorInnerR
      let lw = max(isMajor ? 1.4 : 1.0, s * (isMajor ? 0.0165 : 0.0105))

      var tick = Path()
      tick.move(to: CGPoint(x: c.x + cosT * innerR, y: c.y + sinT * innerR))
      tick.addLine(to: CGPoint(x: c.x + cosT * tickOuterR, y: c.y + sinT * tickOuterR))

      if isLit {
        let baseCol = Self.freshColor(forFrac: frac, dark: dark, overdrive: overdrive)
        let alpha = (i == frontierIndex) ? frontierPulse : 1.0
        if dark {
          ctx.drawLayer { g in
            g.blendMode = .plusLighter
            g.stroke(tick, with: .color(baseCol.opacity(0.24 * alpha)), style: StrokeStyle(lineWidth: lw * 1.9, lineCap: .round))
          }
        }
        ctx.stroke(tick, with: .color(baseCol.opacity(alpha)), style: StrokeStyle(lineWidth: lw, lineCap: .round))
      } else {
        let unlit: Color
        if isRedZone {
          unlit = Self.freshColor(forFrac: 0.95, dark: dark, overdrive: 0).opacity(isMajor ? 0.42 : 0.26)
        } else if dark {
          unlit = Color.white.opacity(isMajor ? (highContrast ? 0.38 : 0.24) : (highContrast ? 0.22 : 0.13))
        } else {
          unlit = Color.black.opacity(isMajor ? (highContrast ? 0.34 : 0.20) : (highContrast ? 0.20 : 0.11))
        }
        ctx.stroke(tick, with: .color(unlit), style: StrokeStyle(lineWidth: lw, lineCap: .round))
      }
    }
  }

  /// Fresh sky -> mint -> warm apricot -> peach coral -> sakura coral gradient.
  static func freshColor(forFrac frac: Double, dark: Bool, overdrive: Double) -> Color {
    let f = max(0.0, min(1.0, frac))
    let stops: [(Double, Double, Double, Double)] = dark ? [
      (0.00, 0.427, 0.835, 0.980), // #6DD5FA glacier sky
      (0.30, 0.369, 0.886, 0.722), // #5EE2B8 fresh mint
      (0.60, 0.965, 0.824, 0.545), // #F6D28B soft warm apricot
      (0.82, 0.969, 0.620, 0.529), // #F79E87 fresh peach-coral
      (1.00, 0.953, 0.478, 0.588), // #F37A96 fresh sakura-coral
    ] : [
      (0.00, 0.169, 0.706, 0.910), // #2BB4E8 clear sky
      (0.30, 0.133, 0.780, 0.604), // #22C79A crisp mint
      (0.60, 0.910, 0.659, 0.282), // #E8A848 warm apricot
      (0.82, 0.922, 0.467, 0.369), // #EB775E peach-coral
      (1.00, 0.894, 0.345, 0.478), // #E4587A sakura-coral
    ]
    var lower = stops[0]
    var upper = stops[stops.count - 1]
    for i in 0..<(stops.count - 1) {
      if f >= stops[i].0 && f <= stops[i + 1].0 {
        lower = stops[i]
        upper = stops[i + 1]
        break
      }
    }
    let span = max(0.0001, upper.0 - lower.0)
    let t = (f - lower.0) / span
    var r = lower.1 + (upper.1 - lower.1) * t
    var g = lower.2 + (upper.2 - lower.2) * t
    var b = lower.3 + (upper.3 - lower.3) * t
    if overdrive > 0 {
      let o = min(1.0, overdrive) * 0.45
      r = min(1.0, r + 0.14 * o)
      g = min(1.0, g + 0.08 * o)
      b = min(1.0, b + 0.24 * o) // subtle pearl-lavender lift
    }
    return Color(red: r, green: g, blue: b)
  }
}
