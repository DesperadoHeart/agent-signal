import AppKit
import SwiftUI

/// Native AppKit vibrancy surface respecting macOS appearance and Reduce Transparency.
struct MacVisualEffectView: NSViewRepresentable {
  let material: NSVisualEffectView.Material
  var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
  var state: NSVisualEffectView.State = .followsWindowActiveState

  func makeNSView(context: Context) -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.material = material
    view.blendingMode = blendingMode
    view.state = state
    return view
  }

  func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
    nsView.material = material
    nsView.blendingMode = blendingMode
    nsView.state = state
  }
}

struct MacVibrantBackground: View {
  let material: NSVisualEffectView.Material
  var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  var body: some View {
    if reduceTransparency {
      Color(nsColor: .windowBackgroundColor)
    } else {
      MacVisualEffectView(material: material, blendingMode: blendingMode)
    }
  }
}

/// Pass-through container keeping layout spacing consistent without lifting glass layers over button content.
struct MacGlassContainer<Content: View>: View {
  var spacing: CGFloat? = nil
  @ViewBuilder let content: () -> Content

  var body: some View {
    content()
  }
}

/// Signature prism-glow frosted glass stage locked exclusively to the 棱镜流光 style.
/// GPU-cached via `.drawingGroup()` so resting windows stay near-zero CPU.
struct MacFrostedStage: View {
  var preset: BlurStylePreset = .prismGlow
  let strength: Double
  let accent: Color
  var heat: Double = 0.2
  var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var clampedStrength: CGFloat {
    CGFloat(max(0.3, min(1.6, strength)))
  }

  private var orbPalette: (primary: Color, secondary: Color, tertiary: Color, alpha: Double, blur: CGFloat) {
    let dark = (colorScheme == .dark)
    let boost = heat * (reduceMotion ? 0.04 : 0.14)
    return (Color(hex: "#EC4899"), Color(hex: "#06B6D4"), Color(hex: "#8B5CF6"), (dark ? 0.34 : 0.24) + boost, 52 * clampedStrength)
  }

  var body: some View {
    ZStack {
      MacVibrantBackground(material: .fullScreenUI, blendingMode: blendingMode)
      if !reduceTransparency {
        let p = orbPalette
        // Native zero-buffer radial prism glow (mathematically soft like Gaussian blur, 0 offscreen IOSurface!).
        GeometryReader { geo in
          let w = geo.size.width
          let h = geo.size.height
          ZStack {
            RadialGradient(
              colors: [p.primary.opacity(p.alpha * 0.92), p.primary.opacity(p.alpha * 0.35), .clear],
              center: UnitPoint(x: 0.24, y: 0.16),
              startRadius: 8,
              endRadius: max(220, w * 0.62)
            )
            RadialGradient(
              colors: [p.secondary.opacity(p.alpha * 0.80), p.secondary.opacity(p.alpha * 0.28), .clear],
              center: UnitPoint(x: 0.82, y: 0.58),
              startRadius: 8,
              endRadius: max(200, w * 0.56)
            )
            RadialGradient(
              colors: [p.tertiary.opacity(p.alpha * 0.68), p.tertiary.opacity(p.alpha * 0.22), .clear],
              center: UnitPoint(x: 0.28, y: 0.88),
              startRadius: 8,
              endRadius: max(190, w * 0.52)
            )
            RadialGradient(
              colors: [Color.white.opacity(colorScheme == .dark ? 0.08 : 0.30), .clear],
              center: UnitPoint(x: 0.5, y: 0.06),
              startRadius: 4,
              endRadius: max(120, w * 0.48)
            )
          }
          .frame(width: w, height: h)
        }
        .clipped()

        // Top-edge soft glass sheen
        LinearGradient(
          colors: [
            Color.white.opacity(colorScheme == .dark ? 0.09 : 0.28),
            Color.clear,
          ],
          startPoint: .top,
          endPoint: UnitPoint(x: 0.5, y: 0.32)
        )
      }
    }
    .allowsHitTesting(false)
  }
}

/// Legacy alias keeping existing callers working seamlessly.
struct MacAuroraBackdrop: View {
  let accent: Color
  var heat: Double = 0.2
  var body: some View {
    MacFrostedStage(preset: .prismGlow, strength: 1.0, accent: accent, heat: heat)
  }
}

/// Applies frosted glass material strictly behind content so button icons and text are never occluded.
struct MacLiquidGlassModifier: ViewModifier {
  var tint: Color? = nil
  var cornerRadius: CGFloat = 12
  var interactive: Bool = false
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.colorScheme) private var colorScheme

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    if reduceTransparency {
      content
        .background(shape.fill(Color(nsColor: .controlBackgroundColor)).allowsHitTesting(false))
        .overlay(
          shape
            .stroke(Color.primary.opacity(contrast == .increased ? 0.45 : 0.16), lineWidth: contrast == .increased ? 1.1 : 0.75)
            .allowsHitTesting(false)
        )
    } else {
      content
        .background(
          ZStack {
            // Single-pass translucent glass over the window's behind-window NSVisualEffectView
            // (eliminates nested CABackdropLayer allocations per card while preserving frosted depth).
            shape.fill(colorScheme == .dark ? Color.white.opacity(0.065) : Color.white.opacity(0.58))
            if let tint {
              shape.fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.12))
              shape.fill(
                RadialGradient(
                  colors: [tint.opacity(colorScheme == .dark ? 0.24 : 0.16), .clear],
                  center: .topLeading,
                  startRadius: 4,
                  endRadius: 180
                )
              )
            }
            internalGlassSheen(shape: shape)
          }
          .clipShape(shape)
          .allowsHitTesting(false)
        )
        .overlay(
          specularRim(shape: shape)
            .allowsHitTesting(false)
        )
        .shadow(
          color: interactive ? .clear : Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06),
          radius: interactive ? 0 : 7,
          y: interactive ? 0 : 2
        )
    }
  }

  private func internalGlassSheen(shape: RoundedRectangle) -> some View {
    shape
      .fill(
        LinearGradient(
          colors: [
            Color.white.opacity(colorScheme == .dark ? 0.11 : 0.30),
            Color.white.opacity(colorScheme == .dark ? 0.03 : 0.08),
            Color.clear,
            Color.white.opacity(colorScheme == .dark ? 0.02 : 0.06),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )
      )
      .allowsHitTesting(false)
  }

  private func specularRim(shape: RoundedRectangle) -> some View {
    shape
      .stroke(
        LinearGradient(
          colors: [
            Color.white.opacity(contrast == .increased ? 0.80 : (colorScheme == .dark ? 0.48 : 0.78)),
            tint?.opacity(0.36) ?? Color.white.opacity(colorScheme == .dark ? 0.14 : 0.28),
            Color.white.opacity(colorScheme == .dark ? 0.12 : 0.24),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        ),
        lineWidth: contrast == .increased ? 1.15 : 0.9
      )
      .allowsHitTesting(false)
  }
}

extension View {
  func macLiquidGlass(tint: Color? = nil, cornerRadius: CGFloat = 12, interactive: Bool = false) -> some View {
    modifier(MacLiquidGlassModifier(tint: tint, cornerRadius: cornerRadius, interactive: interactive))
  }
}

/// Native Liquid Glass card container with internal frosted sheen and specular rim.
struct MacCard<Content: View>: View {
  var padding: CGFloat = 12
  var cornerRadius: CGFloat = 14
  var accentBorder: Color? = nil
  var tint: Color? = nil
  @ViewBuilder let content: () -> Content

  var body: some View {
    content()
      .padding(padding)
      .frame(maxWidth: .infinity, alignment: .leading)
      .macLiquidGlass(tint: tint, cornerRadius: cornerRadius, interactive: false)
      .overlay {
        if let accentBorder {
          RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .stroke(accentBorder, lineWidth: 1.0)
            .allowsHitTesting(false)
        }
      }
  }
}

/// Compact interactive frosted glass icon button with Gaussian hover halo, tooltip, and VoiceOver label.
struct MacCompactIconButton: View {
  let systemImage: String
  let label: String
  var isActive: Bool = false
  var activeColor: Color = .accentColor
  let action: () -> Void
  @State private var isHovered = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  var body: some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 12, weight: isActive ? .semibold : .medium))
        .foregroundStyle(isActive ? activeColor : (isHovered ? .primary : .primary.opacity(0.84)))
        .frame(width: 28, height: 26)
        .background {
          if (isActive || isHovered) && !reduceTransparency {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
              .fill((isActive ? activeColor : Color.accentColor).opacity(isActive ? 0.34 : 0.20))
              .blur(radius: 6)
              .allowsHitTesting(false)
          }
        }
        .macLiquidGlass(
          tint: isActive ? activeColor.opacity(0.34) : (isHovered ? Color.primary.opacity(0.12) : nil),
          cornerRadius: 8,
          interactive: true
        )
        .scaleEffect(isHovered && !reduceMotion ? 1.05 : 1.0)
        .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.72), value: isHovered)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help(label)
    .accessibilityLabel(label)
    .onHover { isHovered = $0 }
  }
}

/// Frosted glass capsule/pill action button with Gaussian glow, crisp rim, and auto-sized label.
struct MacGlassActionButton: View {
  enum Role {
    case secondary
    case prominent(Color)
    case destructive
  }

  let title: String
  var systemImage: String? = nil
  var role: Role = .secondary
  var compact: Bool = false
  let action: () -> Void

  @State private var isHovered = false
  @State private var isPressed = false
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isEnabled) private var isEnabled

  private var accentColor: Color? {
    switch role {
    case .secondary: return nil
    case .prominent(let color): return color
    case .destructive: return Color.red
    }
  }

  private var textColor: Color {
    switch role {
    case .secondary:
      return isHovered ? .primary : .primary.opacity(0.88)
    case .prominent:
      return .white
    case .destructive:
      return .red
    }
  }

  private var cornerRadius: CGFloat { compact ? 8 : 9 }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    Button(action: action) {
      HStack(spacing: compact ? 4 : 5) {
        if let systemImage {
          Image(systemName: systemImage)
            .font(.system(size: compact ? 10.5 : 11.5, weight: .semibold))
        }
        Text(title)
          .font(compact ? .caption.weight(.medium) : .callout.weight(.medium))
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)
      }
      .foregroundStyle(textColor)
      .padding(.horizontal, compact ? 11 : 13)
      .padding(.vertical, compact ? 5 : 6)
      .background {
        ZStack {
          if let accent = accentColor, isHovered && !reduceTransparency && isEnabled {
            shape
              .fill(accent.opacity(0.38))
              .blur(radius: 7)
              .padding(-1)
          }
          if reduceTransparency {
            shape.fill(prominentFillFallback)
          } else {
            switch role {
            case .secondary:
              shape.fill(colorScheme == .dark ? Color.white.opacity(isHovered ? 0.14 : 0.08) : Color.white.opacity(isHovered ? 0.80 : 0.62))
            case .prominent(let color):
              shape.fill(
                LinearGradient(
                  colors: [color.opacity(isHovered ? 0.96 : 0.86), color.opacity(isHovered ? 0.82 : 0.72)],
                  startPoint: .topLeading,
                  endPoint: .bottomTrailing
                )
              )
            case .destructive:
              shape.fill(Color.red.opacity(isHovered ? 0.22 : 0.13))
            }
            shape.fill(
              LinearGradient(
                colors: [Color.white.opacity(colorScheme == .dark ? 0.18 : 0.34), .clear],
                startPoint: .top,
                endPoint: .center
              )
            )
          }
        }
        .allowsHitTesting(false)
      }
      .overlay {
        shape
          .stroke(
            LinearGradient(
              colors: rimColors,
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: contrast == .increased ? 1.15 : 0.85
          )
          .allowsHitTesting(false)
      }
      .shadow(
        color: shadowColor,
        radius: isHovered ? 8 : 4,
        y: isHovered ? 2.5 : 1
      )
      .scaleEffect(isPressed && !reduceMotion ? 0.965 : (isHovered && !reduceMotion ? 1.02 : 1.0))
      .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.72), value: isHovered)
      .opacity(isEnabled ? 1.0 : 0.45)
      .contentShape(shape)
    }
    .buttonStyle(.plain)
    .fixedSize(horizontal: true, vertical: false)
    .onHover { isHovered = $0 }
    .simultaneousGesture(
      DragGesture(minimumDistance: 0)
        .onChanged { _ in if !isPressed { isPressed = true } }
        .onEnded { _ in isPressed = false }
    )
  }

  private var prominentFillFallback: Color {
    switch role {
    case .secondary: return Color(nsColor: .controlBackgroundColor)
    case .prominent(let c): return c
    case .destructive: return Color.red.opacity(0.16)
    }
  }

  private var rimColors: [Color] {
    switch role {
    case .secondary:
      return [
        Color.white.opacity(contrast == .increased ? 0.78 : (colorScheme == .dark ? 0.46 : 0.78)),
        Color.white.opacity(colorScheme == .dark ? 0.12 : 0.26),
      ]
    case .prominent(let c):
      return [Color.white.opacity(0.65), c.opacity(0.35), Color.white.opacity(0.22)]
    case .destructive:
      return [Color.red.opacity(0.55), Color.red.opacity(0.22)]
    }
  }

  private var shadowColor: Color {
    switch role {
    case .secondary: return Color.black.opacity(colorScheme == .dark ? 0.20 : 0.08)
    case .prominent(let c): return c.opacity(isHovered ? 0.42 : 0.26)
    case .destructive: return Color.red.opacity(isHovered ? 0.28 : 0.12)
    }
  }
}

/// Sliding frosted glass segmented tab bar with Gaussian accent glow behind the active pill.
struct MacGlassSegmentedControl<Option: Identifiable & Hashable>: View {
  let options: [Option]
  @Binding var selection: Option
  let title: (Option) -> String
  var accent: Color = .accentColor
  var compact: Bool = false

  @Namespace private var glassThumbNS
  @State private var hoveredID: Option.ID? = nil
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let troughRadius: CGFloat = compact ? 9 : 11
    let pillRadius: CGFloat = compact ? 7 : 8.5
    let trough = RoundedRectangle(cornerRadius: troughRadius, style: .continuous)
    let pill = RoundedRectangle(cornerRadius: pillRadius, style: .continuous)

    HStack(spacing: 2) {
      ForEach(options) { opt in
        segmentedOptionButton(opt, pill: pill)
      }
    }
    .padding(3)
    .background {
      ZStack {
        if reduceTransparency {
          trough.fill(Color(nsColor: .controlBackgroundColor).opacity(0.8))
        } else {
          trough.fill(colorScheme == .dark ? Color.black.opacity(0.28) : Color.black.opacity(0.06))
        }
      }
      .clipShape(trough)
      .allowsHitTesting(false)
    }
    .overlay {
      trough
        .stroke(
          LinearGradient(
            colors: [
              Color.white.opacity(colorScheme == .dark ? 0.24 : 0.55),
              Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.08),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          ),
          lineWidth: 0.75
        )
        .allowsHitTesting(false)
    }
  }

  private func segmentedOptionButton(_ opt: Option, pill: RoundedRectangle) -> some View {
    let isSelected = (opt == selection)
    let isHovered = (hoveredID == opt.id && !isSelected)
    let labelFont: Font = compact
      ? .caption2.weight(isSelected ? .semibold : .medium)
      : .caption.weight(isSelected ? .semibold : .medium)
    let labelColor: Color = isSelected ? .primary : (isHovered ? .primary.opacity(0.9) : .secondary)
    return Button {
      if reduceMotion {
        selection = opt
      } else {
        withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
          selection = opt
        }
      }
    } label: {
      Text(title(opt))
        .font(labelFont)
        .foregroundStyle(labelColor)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .padding(.horizontal, compact ? 9 : 11)
        .padding(.vertical, compact ? 4 : 5)
        .frame(maxWidth: .infinity)
        .background {
          segmentedBackground(isSelected: isSelected, isHovered: isHovered, pill: pill)
        }
        .overlay {
          if isSelected {
            segmentedPillRim(pill: pill)
          }
        }
        .contentShape(pill)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .onHover { inside in hoveredID = inside ? opt.id : (hoveredID == opt.id ? nil : hoveredID) }
  }

  private func segmentedPillRim(pill: RoundedRectangle) -> some View {
    let topAlpha: Double = contrast == .increased ? 0.85 : (colorScheme == .dark ? 0.56 : 0.88)
    let bottomAlpha: Double = colorScheme == .dark ? 0.14 : 0.26
    let grad = LinearGradient(
      colors: [Color.white.opacity(topAlpha), accent.opacity(0.38), Color.white.opacity(bottomAlpha)],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
    return pill
      .stroke(grad, lineWidth: 0.85)
      .allowsHitTesting(false)
  }

  @ViewBuilder private func segmentedBackground(isSelected: Bool, isHovered: Bool, pill: RoundedRectangle) -> some View {
    if isSelected {
      ZStack {
        if !reduceTransparency {
          pill
            .fill(accent.opacity(colorScheme == .dark ? 0.34 : 0.22))
            .blur(radius: 5)
        }
        if reduceTransparency {
          pill.fill(Color(nsColor: .controlBackgroundColor))
        } else {
          pill.fill(colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.84))
        }
        pill.fill(accent.opacity(colorScheme == .dark ? 0.24 : 0.14))
        pill.fill(
          LinearGradient(
            colors: [Color.white.opacity(colorScheme == .dark ? 0.20 : 0.45), .clear],
            startPoint: .top,
            endPoint: .center
          )
        )
      }
      .allowsHitTesting(false)
      .matchedGeometryEffect(id: "glassActiveThumb", in: glassThumbNS)
    } else if isHovered {
      pill
        .fill(Color.primary.opacity(0.06))
        .allowsHitTesting(false)
    }
  }
}

/// Soft gradient hairline divider blending smoothly into frosted glass surfaces.
struct MacGlassDivider: View {
  var vertical: Bool = false
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let midColor = Color.white.opacity(colorScheme == .dark ? 0.16 : 0.42)
    let edgeColor = Color.primary.opacity(colorScheme == .dark ? 0.02 : 0.04)
    if vertical {
      Rectangle()
        .fill(LinearGradient(colors: [edgeColor, midColor, edgeColor], startPoint: .top, endPoint: .bottom))
        .frame(width: 1)
        .allowsHitTesting(false)
    } else {
      Rectangle()
        .fill(LinearGradient(colors: [edgeColor, midColor, edgeColor], startPoint: .leading, endPoint: .trailing))
        .frame(height: 1)
        .allowsHitTesting(false)
    }
  }
}

/// Translucent frosted glass capsule progress bar with luminous smooth fill and subtle tip glow.
struct MacGlassProgressBar: View {
  let value: Double
  var total: Double = 100
  let color: Color
  var height: CGFloat = 6

  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  private var fraction: CGFloat {
    guard total > 0, value.isFinite else { return 0 }
    return CGFloat(max(0, min(1, value / total)))
  }

  var body: some View {
    GeometryReader { geo in
      let w = geo.size.width
      let fillW = max(fraction > 0 ? height : 0, w * fraction)
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.09))
          .overlay(
            Capsule().stroke(Color.white.opacity(colorScheme == .dark ? 0.10 : 0.35), lineWidth: 0.5)
          )
        if fillW > 0 {
          if !reduceTransparency {
            Capsule()
              .fill(color.opacity(0.42))
              .frame(width: fillW, height: height)
              .blur(radius: 4)
          }
          Capsule()
            .fill(
              LinearGradient(
                colors: [color.opacity(0.75), color, color.opacity(0.95)],
                startPoint: .leading,
                endPoint: .trailing
              )
            )
            .overlay(
              Capsule()
                .fill(LinearGradient(colors: [Color.white.opacity(0.42), .clear], startPoint: .top, endPoint: .bottom))
                .padding(.horizontal, 1)
            )
            .frame(width: fillW, height: height)
        }
      }
    }
    .frame(height: height)
    .allowsHitTesting(false)
  }
}

/// Subtle pointer hover background for interactive list/source rows.
struct MacHoverRowModifier: ViewModifier {
  var cornerRadius: CGFloat = 8
  @State private var isHovered = false

  func body(content: Content) -> some View {
    content
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(isHovered ? Color.primary.opacity(0.08) : .clear)
          .allowsHitTesting(false)
      )
      .contentShape(Rectangle())
      .onHover { isHovered = $0 }
  }
}

extension View {
  func macHoverRow(cornerRadius: CGFloat = 8) -> some View {
    modifier(MacHoverRowModifier(cornerRadius: cornerRadius))
  }
}

/// Consistent section header following semantic macOS typography and Bold Text support.
struct MacSectionHeader<Trailing: View>: View {
  let title: String
  var trailing: () -> Trailing

  init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
    self.title = title
    self.trailing = trailing
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 8) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: true, vertical: false)
      Spacer(minLength: 4)
      trailing()
    }
  }
}

extension MacSectionHeader where Trailing == EmptyView {
  init(_ title: String) {
    self.title = title
    self.trailing = { EmptyView() }
  }
}

/// Shared horizontal anchor so the seamless menu-bar arrow tracks the exact center of the status item.
@MainActor final class DashboardPopoverAnchor: ObservableObject {
  @Published var arrowCenterX: CGFloat = 230
}

/// Single continuous popover silhouette combining a smooth top arrow and rounded body,
/// so the 棱镜流光 backdrop and specular rim flow seamlessly right into the arrow tip.
struct MenuBarPopoverShape: Shape {
  var cornerRadius: CGFloat = 18
  var arrowWidth: CGFloat = 24
  var arrowHeight: CGFloat = 11
  var arrowCenterX: CGFloat = 230

  func path(in rect: CGRect) -> Path {
    let w = rect.width
    let h = rect.height
    let r = min(cornerRadius, min(w, h - arrowHeight) / 2)
    let ah = max(0, min(arrowHeight, h * 0.15))
    let aw = max(10, arrowWidth)
    let half = aw / 2
    let minAX = r + half + 8
    let maxAX = max(minAX, w - r - half - 8)
    let ax = min(max(arrowCenterX, minAX), maxAX)
    let topY = ah
    let tipRadius: CGFloat = 2.0

    var p = Path()
    // Start at top-left after corner arc
    p.move(to: CGPoint(x: r, y: topY))
    // Arrow left shoulder fillet
    p.addLine(to: CGPoint(x: ax - half - 3, y: topY))
    p.addQuadCurve(
      to: CGPoint(x: ax - half + 2, y: topY - 2.5),
      control: CGPoint(x: ax - half, y: topY)
    )
    // Left slope up to softly rounded apex
    p.addLine(to: CGPoint(x: ax - tipRadius, y: tipRadius))
    p.addQuadCurve(
      to: CGPoint(x: ax + tipRadius, y: tipRadius),
      control: CGPoint(x: ax, y: -tipRadius * 0.25)
    )
    // Right slope down to right shoulder fillet
    p.addLine(to: CGPoint(x: ax + half - 2, y: topY - 2.5))
    p.addQuadCurve(
      to: CGPoint(x: ax + half + 3, y: topY),
      control: CGPoint(x: ax + half, y: topY)
    )
    // Top-right corner
    p.addLine(to: CGPoint(x: w - r, y: topY))
    p.addArc(center: CGPoint(x: w - r, y: topY + r), radius: r, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
    // Bottom-right corner
    p.addLine(to: CGPoint(x: w, y: h - r))
    p.addArc(center: CGPoint(x: w - r, y: h - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
    // Bottom-left corner
    p.addLine(to: CGPoint(x: r, y: h))
    p.addArc(center: CGPoint(x: r, y: h - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
    // Top-left corner
    p.addLine(to: CGPoint(x: 0, y: topY + r))
    p.addArc(center: CGPoint(x: r, y: topY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
    p.closeSubpath()
    return p
  }
}
