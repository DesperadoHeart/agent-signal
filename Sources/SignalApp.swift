import AppKit
import SwiftUI
import Combine

extension SignalState {
  var color: Color {
    switch self {
    case .running: return Color(red: 1, green: 0.73, blue: 0.22)
    case .attention, .interrupted: return Color(red: 1, green: 0.28, blue: 0.34)
    case .completed: return Color(red: 0.21, green: 0.94, blue: 0.67)
    default: return Color(red: 0.49, green: 0.56, blue: 0.65)
    }
  }
  var symbol: String {
    switch self {
    case .running: return "waveform.path"
    case .attention: return "hand.raised.fill"
    case .interrupted: return "exclamationmark.triangle.fill"
    case .completed: return "checkmark"
    default: return "minus"
    }
  }
}

private let pale = Color(red: 0.87, green: 0.92, blue: 0.98)
private let muted = Color(red: 0.48, green: 0.56, blue: 0.65)
private let cyan = Color(red: 0.39, green: 0.86, blue: 0.95)

struct SignalView: View {
  @ObservedObject var settings: WindowSettings
  var hub: HubCoordinator? = nil
  var previewSessions: [SignalSnapshot]? = nil
  var onCollapse: () -> Void = {}
  var onOpenDashboard: (() -> Void)? = nil
  var interactive = true

  var body: some View {
    if let hub {
      SignalHubObservedView(
        settings: settings,
        hub: hub,
        hubSettings: hub.settings,
        previewSessions: previewSessions,
        onCollapse: onCollapse,
        onOpenDashboard: onOpenDashboard,
        interactive: interactive
      )
    } else {
      SignalCanvasView(
        settings: settings,
        hub: nil,
        hubSettings: nil,
        liveSessions: previewSessions ?? [],
        blurStrength: 1.0,
        appearance: .dark,
        hubOutputTPS: 0,
        onCollapse: onCollapse,
        onOpenDashboard: onOpenDashboard,
        interactive: interactive
      )
    }
  }
}

private struct SignalHubObservedView: View {
  @ObservedObject var settings: WindowSettings
  @ObservedObject var hub: HubCoordinator
  @ObservedObject var hubSettings: HubSettings
  var previewSessions: [SignalSnapshot]?
  var onCollapse: () -> Void
  var onOpenDashboard: (() -> Void)?
  var interactive: Bool

  var body: some View {
    SignalCanvasView(
      settings: settings,
      hub: hub,
      hubSettings: hubSettings,
      liveSessions: previewSessions ?? hub.trafficLightSnapshots,
      blurStrength: hubSettings.blurStrength,
      appearance: hubSettings.appearance,
      hubOutputTPS: hub.outputTPS,
      onCollapse: onCollapse,
      onOpenDashboard: onOpenDashboard,
      interactive: interactive
    )
  }
}

private struct SignalCanvasView: View {
  @ObservedObject var settings: WindowSettings
  var hub: HubCoordinator?
  var hubSettings: HubSettings?
  let liveSessions: [SignalSnapshot]
  let blurStrength: Double
  let appearance: AppearanceMode
  let hubOutputTPS: Double
  var onCollapse: () -> Void
  var onOpenDashboard: (() -> Void)?
  var interactive: Bool

  @State private var showSettings = false
  @Environment(\.colorScheme) private var envColorScheme
  @Environment(\.colorSchemeContrast) private var contrast

  private var effectiveDark: Bool {
    if !interactive || hub == nil { return true }
    switch appearance {
    case .dark: return true
    case .light: return false
    case .auto: return envColorScheme == .dark
    }
  }

  private var sessions: [SignalSnapshot] {
    if let demo = settings.demoState {
      return [SignalSnapshot(thread: ThreadRecord(id: "preview", title: "会话状态预览", path: "", project: "Demo"), state: demo)]
    }
    return liveSessions
  }

  private var focusedState: SignalState {
    if let demo = settings.demoState { return demo }
    return sessions.min { HubTrafficLightTracker.sortOrder(for: $0.state) < HubTrafficLightTracker.sortOrder(for: $1.state) }?.state ?? .unknown
  }

  private var stageAccent: Color {
    switch focusedState {
    case .running, .attention, .interrupted, .completed:
      return focusedState.color
    default:
      return cyan
    }
  }

  private var totalSpeedText: String {
    if settings.demoState == nil && hubOutputTPS > 0 {
      return "Total \(SpeedNumberFormatter.formatTPS(hubOutputTPS)) tok/s"
    }
    return totalOutputSpeedText(sessions)
  }

  private var lampDiameter: CGFloat {
    (settings.lightsOnly ? 84 : 94) * settings.scale
  }

  private var minimumBoardWidth: CGFloat {
    settings.boardSize.width * settings.scale
  }

  var body: some View {
    GeometryReader { proxy in
      ZStack {
        stageBackdrop(size: proxy.size)
        VStack(spacing: settings.lightsOnly ? 6 : 16) {
          header.frame(height: settings.lightsOnly ? 24 : 42)
          if sessions.isEmpty {
            emptyState
          } else if interactive {
            ScrollView([.horizontal, .vertical]) {
              sessionBoard.frame(
                minWidth: max(minimumBoardWidth, proxy.size.width - (settings.lightsOnly ? 20 : 44)),
                alignment: .topLeading
              )
            }
          } else {
            // ImageRenderer 不依赖 AppKit 滚动容器，直接绘制相同灯组内容。
            sessionBoard.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).clipped()
          }
          if !settings.lightsOnly {
            footer.frame(height: 10)
          }
        }
        .padding(settings.lightsOnly ? 10 : 22)
      }
      .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
      .overlay(outerSpecularRim)
      // 顶部操作区保持可操作尺寸，灯组内部按统一比例缩放。
      .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
      .overlay(alignment: .bottomTrailing) {
        if interactive { WindowResizeHandle(settings: settings).frame(width: 24, height: 24).padding(3) }
      }
      .contextMenu {
        if let onOpenDashboard {
          Button("打开仪表盘") { onOpenDashboard() }
        }
        if let hubSettings {
          Menu("外观模式") {
            ForEach(AppearanceMode.allCases) { mode in
              Button {
                hubSettings.appearance = mode
              } label: {
                if hubSettings.appearance == mode {
                  Label(mode.title, systemImage: "checkmark")
                } else {
                  Text(mode.title)
                }
              }
            }
          }
        }
        Divider()
        Button(settings.horizontal ? "切换为竖向排列" : "切换为横向排列") {
          settings.horizontal.toggle()
        }
        Button(settings.lightsOnly ? "显示完整信息" : "仅显示信号灯") {
          settings.lightsOnly.toggle()
        }
        if let hub {
          Button("完整设置…") { hub.onOpenSettings?() }
        }
        Divider()
        Button("收起到菜单栏") {
          let action = onCollapse
          DispatchQueue.main.async { action() }
        }
      }
    }
    // 设置锚点与列表、布局和按钮独立；隐藏恢复窗口也不复用悬停状态。
    .popover(isPresented: $showSettings, arrowEdge: .trailing) { settingsPanel }
    .preferredColorScheme(hub != nil ? appearance.colorScheme : .dark)
  }

  @ViewBuilder private func stageBackdrop(size: CGSize) -> some View {
    if interactive && hub != nil {
      MacFrostedStage(preset: .prismGlow, strength: blurStrength, accent: stageAccent, heat: focusedState == .running ? 0.35 : 0.12)
    } else {
      ZStack {
        if interactive {
          MacVibrantBackground(material: .hudWindow, blendingMode: .behindWindow)
            .opacity(0.88)
          Circle()
            .fill(stageAccent.opacity(0.24))
            .frame(width: max(180, size.width * 0.9), height: max(180, size.width * 0.9))
            .blur(radius: 38)
            .offset(x: -size.width * 0.2, y: -size.height * 0.32)
            .allowsHitTesting(false)
        }
        Color(red: 0.035, green: 0.05, blue: 0.075).opacity(interactive ? 0.72 : 1.0)
        BlueprintGrid().stroke(cyan.opacity(0.045), lineWidth: 0.5).allowsHitTesting(false)
      }
    }
  }

  private var outerSpecularRim: some View {
    let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    let highContrast = contrast == .increased
    return shape
      .stroke(
        LinearGradient(
          colors: [
            Color.white.opacity(highContrast ? 0.80 : (effectiveDark ? 0.44 : 0.76)),
            stageAccent.opacity(highContrast ? 0.48 : 0.28),
            Color.white.opacity(effectiveDark ? 0.12 : 0.24),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        ),
        lineWidth: highContrast ? 1.3 : 1.0
      )
      .drawingGroup(opaque: false)
      .allowsHitTesting(false)
  }

  private var emptyState: some View {
    VStack(spacing: settings.lightsOnly ? 6 : 12) {
      Image(systemName: "waveform.circle")
        .font(.system(size: settings.lightsOnly ? 24 : 34, weight: .ultraLight))
        .foregroundStyle(stageAccent.opacity(0.75))
      Text("等待任意 Agent 启动")
        .font(.system(size: settings.lightsOnly ? 11 : 13, weight: .medium))
        .foregroundStyle(effectiveDark ? pale : .primary)
        .multilineTextAlignment(.center)
      if !settings.lightsOnly {
        Text("已接入仪表盘全部 \(AgentSource.allCases.count) 类 Agent · 实时同步速度")
          .font(.system(size: 10))
          .foregroundStyle(effectiveDark ? muted : .secondary)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }

  private var footer: some View {
    HStack {
      Circle().fill(stageAccent).frame(width: 5, height: 5)
        .shadow(color: stageAccent.opacity(0.6), radius: 3)
      Text(settings.demoState != nil ? "DEMO / PREVIEW" : "ALL AGENTS · LIVE SYNC · ON DEVICE")
        .lineLimit(1)
        .minimumScaleFactor(0.8)
      Spacer(minLength: 4)
      Text("v\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
    }
    .font(.system(size: 8, design: .monospaced))
    .foregroundStyle(effectiveDark ? muted : .secondary)
  }

  @ViewBuilder private var sessionBoard: some View {
    if settings.horizontal {
      VStack(spacing: 12 * settings.scale) {
        ForEach(sessions) { snapshot in
          SessionSignalCard(
            snapshot: snapshot,
            horizontal: true,
            lightsOnly: settings.lightsOnly,
            showSessionTitle: settings.showSessionTitle,
            lampDiameter: lampDiameter,
            preview: settings.demoState != nil,
            interactive: interactive,
            darkSurface: effectiveDark,
            onOpenHistory: hub.map { h in { h.onOpenHistory?(nil) } },
            onOpenDashboard: onOpenDashboard,
            onCollapse: onCollapse
          )
        }
      }
    } else {
      Grid(horizontalSpacing: 10 * settings.scale, verticalSpacing: 12 * settings.scale) {
        ForEach(0..<((sessions.count + 2) / 3), id: \.self) { row in
          GridRow {
            ForEach(Array(sessions.dropFirst(row * 3).prefix(3))) { snapshot in
              SessionSignalCard(
                snapshot: snapshot,
                horizontal: false,
                lightsOnly: settings.lightsOnly,
                showSessionTitle: settings.showSessionTitle,
                lampDiameter: lampDiameter,
                preview: settings.demoState != nil,
                interactive: interactive,
                darkSurface: effectiveDark,
                onOpenHistory: hub.map { h in { h.onOpenHistory?(nil) } },
                onOpenDashboard: onOpenDashboard,
                onCollapse: onCollapse
              )
            }
          }
        }
      }
    }
  }

  private var header: some View {
    HStack(spacing: 5) {
      VStack(alignment: .leading, spacing: 3) {
        HStack(alignment: .firstTextBaseline, spacing: 7) {
          Text(settings.lightsOnly ? "AS · \(sessions.count)" : "AGENT SIGNAL")
            .font(.system(size: settings.lightsOnly ? 10 : 14, weight: .bold, design: .rounded))
            .tracking(settings.lightsOnly ? 0.8 : 2.0)
            .foregroundStyle(effectiveDark ? pale : .primary)
            .lineLimit(1)
          Text(totalSpeedText)
            .font(.system(size: settings.lightsOnly ? 10 : 12, weight: .semibold, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(stageAccent)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)
            .accessibilityLabel("执行中会话总输出速度估算 \(totalSpeedText)")
        }
        if !settings.lightsOnly {
          Text("\(sessions.count) 个会话 · 与仪表盘同步测速")
            .font(.system(size: 10))
            .foregroundStyle(effectiveDark ? muted : .secondary)
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .overlay { if interactive { WindowDragArea() } }
      .help("拖动移动窗口 · Total 与仪表盘共用测速引擎，* 表示部分会话暂无用量数据")

      MacGlassContainer(spacing: 4) {
        HStack(spacing: 4) {
          if let onOpenDashboard {
            SignalGlassIconButton(systemImage: "speedometer", label: "打开仪表盘", accent: stageAccent, darkSurface: effectiveDark, interactive: interactive) {
              onOpenDashboard()
            }
          }
          SignalGlassIconButton(systemImage: "minus", label: "收起到菜单栏", accent: stageAccent, darkSurface: effectiveDark, interactive: interactive) {
            showSettings = false
            let action = onCollapse
            DispatchQueue.main.async { action() }
          }
          SignalGlassIconButton(systemImage: "slider.horizontal.3", label: "红绿灯设置", accent: stageAccent, darkSurface: effectiveDark, isActive: showSettings, interactive: interactive) {
            showSettings.toggle()
          }
        }
      }
      .fixedSize(horizontal: true, vertical: false)
    }
  }

  private var settingsPanel: some View {
    Form {
      Section("显示") {
        Toggle("仅显示信号灯", isOn: $settings.lightsOnly)
        Toggle("显示会话标题", isOn: $settings.showSessionTitle)
        Picker("排列方向", selection: $settings.horizontal) {
          Text("竖向").tag(false)
          Text("横向").tag(true)
        }
        .pickerStyle(.segmented)
        Text("已自动接入仪表盘全部 \(AgentSource.allCases.count) 类 Agent 并共享测速引擎，无需手动指定目录。")
          .font(.caption2)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        if hub != nil {
          Button("打开完整设置…") {
            showSettings = false
            hub?.onOpenSettings?()
          }
          .fixedSize(horizontal: true, vertical: false)
        }
      }
      if let hubSettings {
        Section("外观") {
          Picker("外观模式", selection: Binding(
            get: { hubSettings.appearance },
            set: { hubSettings.appearance = $0 }
          )) {
            ForEach(AppearanceMode.allCases) { m in Text(m.title).tag(m) }
          }
          .pickerStyle(.segmented)
          LabeledContent("模糊强度") {
            HStack(spacing: 8) {
              Slider(value: Binding(
                get: { hubSettings.blurStrength },
                set: { hubSettings.blurStrength = $0 }
              ), in: 0.3...1.6, step: 0.05)
                .frame(width: 140)
              Text("\(Int((hubSettings.blurStrength * 100).rounded()))%")
                .font(.system(.caption, design: .monospaced))
                .fixedSize(horizontal: true, vertical: false)
            }
          }
        }
      }
      Section("窗口与缩放") {
        Toggle("始终置顶", isOn: $settings.pinned)
        Toggle("显示在所有桌面", isOn: $settings.allSpaces)
        LabeledContent("缩放") {
          HStack(spacing: 8) {
            Slider(value: $settings.scale, in: 0.5...5.0)
              .frame(width: 140)
            Text("\(Int((settings.scale * 100).rounded()))%")
              .font(.system(.caption, design: .monospaced))
              .fixedSize(horizontal: true, vertical: false)
          }
        }
      }
      Section("切灯提示音") {
        Toggle("开启提示音", isOn: $settings.soundEnabled)
        LabeledContent("音色") {
          HStack(spacing: 6) {
            Picker("音色", selection: $settings.soundName) {
              ForEach(["Glass", "Ping", "Pop", "Tink", "Hero", "Submarine"], id: \.self) { name in Text(name).tag(name) }
            }
            .labelsHidden()
            .frame(width: 112)
            Button("试听") { SignalAudio.shared.play(name: settings.soundName, volume: settings.soundVolume) }
              .fixedSize(horizontal: true, vertical: false)
          }
        }
        LabeledContent("音量") {
          Slider(value: $settings.soundVolume, in: 0...1)
            .frame(width: 150)
        }
      }
      Section("预览与退出") {
        Picker("界面预览", selection: Binding(get: { settings.demoState?.rawValue ?? "live" }, set: { settings.demoState = SignalState(rawValue: $0) })) {
          Text("真实监控").tag("live")
          ForEach(SignalState.allCases, id: \.self) { state in Text(state.title).tag(state.rawValue) }
        }
        Button("退出 Agent Signal", role: .destructive) { NSApp.terminate(nil) }
          .fixedSize(horizontal: true, vertical: false)
      }
    }
    .formStyle(.grouped)
    .frame(width: 360, height: 540)
  }
}

private struct SignalGlassIconButton: View {
  let systemImage: String
  let label: String
  let accent: Color
  let darkSurface: Bool
  var isActive: Bool = false
  var interactive: Bool = true
  let action: () -> Void
  @State private var isHovered = false

  var body: some View {
    Button(action: action) {
      let glyph = Image(systemName: systemImage)
        .font(.system(size: 11, weight: isActive ? .semibold : .medium))
        .foregroundStyle(isActive ? accent : (isHovered ? (darkSurface ? .white : .primary) : (darkSurface ? pale.opacity(0.92) : .secondary)))
        .frame(width: 24, height: 24)
        .contentShape(Rectangle())
      if interactive {
        glyph
          .macLiquidGlass(
            tint: isActive ? accent.opacity(0.24) : (isHovered ? Color.primary.opacity(0.10) : nil),
            cornerRadius: 7,
            interactive: true
          )
      } else {
        glyph
          .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
              .fill(Color.white.opacity(0.08))
          )
          .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
              .stroke(Color.white.opacity(0.22), lineWidth: 0.8)
              .allowsHitTesting(false)
          )
      }
    }
    .buttonStyle(.plain)
    .help(label)
    .accessibilityLabel(label)
    .onHover { isHovered = $0 }
  }
}

// 悬浮窗不激活主 App，系统无边框按钮可能被绘成 inactive；保留清晰前景色并增加悬停与按下反馈。
struct SignalControlButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    SignalControlButtonLabel(configuration: configuration)
  }
}

private struct SignalControlButtonLabel: View {
  let configuration: ButtonStyle.Configuration
  @State private var isHovered = false
  var body: some View {
    configuration.label
      .foregroundStyle(cyan)
      .opacity(configuration.isPressed ? 0.65 : 1)
      .background(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .fill(cyan.opacity(configuration.isPressed ? 0.18 : (isHovered ? 0.10 : 0)))
      )
      .contentShape(Rectangle())
      .onHover { isHovered = $0 }
  }
}

struct SessionSignalCard: View {
  let snapshot: SignalSnapshot
  let horizontal: Bool
  let lightsOnly: Bool
  let showSessionTitle: Bool
  let lampDiameter: CGFloat
  let preview: Bool
  let interactive: Bool
  var darkSurface: Bool = true
  var onOpenHistory: (() -> Void)? = nil
  var onOpenDashboard: (() -> Void)? = nil
  var onCollapse: (() -> Void)? = nil
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var isHovered = false
  private var scale: CGFloat { lampDiameter / (lightsOnly ? 84 : 94) }
  private var title: String { snapshot.thread.title.isEmpty ? "未命名会话" : snapshot.thread.title }
  private var metaLabel: String {
    if preview { return "界面预览 · 非真实任务" }
    let projectBase = URL(fileURLWithPath: snapshot.thread.project).lastPathComponent
    if !projectBase.isEmpty && projectBase != "/" && projectBase != "." { return projectBase }
    if let note = snapshot.note, !note.isEmpty { return note }
    return snapshot.speedNote ?? "Agent Signal"
  }
  private var tooltipText: String {
    var parts: [String] = [title, snapshot.state.title]
    if let model = snapshot.note, !model.isEmpty { parts.append("模型：\(model)") }
    if !snapshot.thread.project.isEmpty { parts.append("目录：\(snapshot.thread.project)") }
    if let spd = snapshot.outputTokensPerSecond, snapshot.state == .running {
      parts.append("速度：\(SpeedNumberFormatter.formatTPS(spd)) tok/s（\(snapshot.speedNote ?? "估算")）")
    } else if let note = snapshot.speedNote, !note.isEmpty {
      parts.append(note)
    }
    return parts.joined(separator: " · ")
  }
  var body: some View {
    VStack(alignment: .leading, spacing: (lightsOnly ? 7 : 12) * scale) {
      if showSessionTitle {
        Text(title)
          .font(.system(size: (lightsOnly ? 10 : 12) * scale, weight: .medium))
          .foregroundStyle(darkSurface ? pale : .primary)
          .lineLimit(1)
          .truncationMode(.tail)
          .frame(height: (lightsOnly ? 14 : 16) * scale, alignment: .leading)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      Group {
        if horizontal {
          HStack(spacing: (lightsOnly ? 12 : 25) * scale) { lamps }.frame(maxWidth: .infinity)
        } else {
          VStack(spacing: (lightsOnly ? 10 : 16) * scale) { lamps }.frame(maxWidth: .infinity)
        }
      }
      .allowsHitTesting(false)
      .overlay { if interactive { WindowDragArea() } }
      if !lightsOnly {
        Text(snapshot.state.title)
          .font(.system(size: 14 * scale, weight: .semibold))
          .frame(height: 18 * scale)
          .foregroundStyle(snapshot.state.color)
        Text(metaLabel)
          .font(.system(size: 9 * scale, design: .monospaced))
          .foregroundStyle(darkSurface ? muted : .secondary)
          .lineLimit(1)
          .frame(height: 12 * scale)
      }
    }
    .padding((lightsOnly ? 10 : 16) * scale)
    // 固定为灯组的实际宽度，长标题只截断，不能把 Grid 撑宽或影响窗口缩放。
    .frame(width: (horizontal ? lampDiameter * 3 + (lightsOnly ? 24 : 50) * scale : lampDiameter)
      + (lightsOnly ? 20 : 32) * scale)
    .modifier(SessionCardSurfaceModifier(
      interactive: interactive,
      accent: snapshot.state.color,
      emphasized: snapshot.state == .running || snapshot.state == .attention || snapshot.state == .interrupted,
      hovered: isHovered
    ))
    .onHover { isHovered = $0 }
    .contextMenu {
      if let onOpenHistory {
        Button("查看用量历史…") { onOpenHistory() }
      }
      if let onOpenDashboard {
        Button("打开仪表盘") { onOpenDashboard() }
      }
      if let onCollapse {
        Divider()
        Button("收起到菜单栏") { onCollapse() }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("\(title)，\(snapshot.state.title)")
    .help(tooltipText)
  }
  @ViewBuilder private var lamps: some View {
    ForEach([SignalState.attention, .running, .completed], id: \.self) { state in
      SignalLamp(color: state.color,
        active: snapshot.state == state || (state == .attention && snapshot.state == .interrupted),
        breathing: state == .running && !reduceMotion && interactive, symbol: state.symbol, contentScale: scale,
        outputTokensPerSecond: snapshot.outputTokensPerSecond,
        tokenSpeed: state == .running && snapshot.state == .running
          ? "\(SpeedNumberFormatter.formatTPS(snapshot.outputTokensPerSecond ?? 0)) tok/s" : nil)
        .frame(width: lampDiameter, height: lampDiameter)
        .accessibilityLabel("\(state.title) \(snapshot.state == state ? "亮" : "灭")")
    }
  }
}

private struct SessionCardSurfaceModifier: ViewModifier {
  let interactive: Bool
  let accent: Color
  let emphasized: Bool
  let hovered: Bool

  func body(content: Content) -> some View {
    if interactive {
      content
        .macLiquidGlass(
          tint: accent.opacity(emphasized ? (hovered ? 0.22 : 0.16) : (hovered ? 0.10 : 0.06)),
          cornerRadius: 16,
          interactive: false
        )
        .overlay(
          RoundedRectangle(cornerRadius: 16, style: .continuous)
            .stroke(accent.opacity(hovered ? 0.42 : (emphasized ? 0.22 : 0)), lineWidth: hovered ? 1.1 : 0.7)
            .allowsHitTesting(false)
        )
    } else {
      content
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(accent.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(.white.opacity(0.10)).allowsHitTesting(false))
    }
  }
}

struct BlueprintGrid: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    for x in stride(from: CGFloat(0), through: rect.width, by: 20) { path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: rect.height)) }
    for y in stride(from: CGFloat(0), through: rect.height, by: 20) { path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: rect.width, y: y)) }
    return path
  }
}

struct SignalLamp: View {
  let color: Color
  let active: Bool
  let breathing: Bool
  let symbol: String
  var contentScale: CGFloat = 1
  var outputTokensPerSecond: Double? = nil
  var tokenSpeed: String? = nil
  @State private var phaseOrigin = Date()
  @State private var accumulatedPhase = 0.0
  @State private var period = 4.0
  private var rate: Double {
    outputTokensPerSecond.flatMap { $0.isFinite ? max(0, $0) : nil } ?? 0
  }
  private var animating: Bool { active && breathing && rate > 0 }
  private var targetPeriod: Double {
    // 速度越高周期越短；限制为 0.8–4 秒，避免快速闪烁或无样本时误示高活跃。
    return 0.8 + 3.2 * exp(-rate / 35)
  }
  var body: some View {
    ZStack {
      // Static machined bezel and recessed well (GPU-cached, never rebuilt during animation ticks)
      staticBezel
        .drawingGroup(opaque: false)
        .allowsHitTesting(false)

      // Single TimelineView (12 fps when animating, paused otherwise) wrapped in GPU .drawingGroup()
      TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !animating)) { timeline in
        let phase = animating ? accumulatedPhase + timeline.date.timeIntervalSince(phaseOrigin) / period : 0
        let pulse = animating ? (1 - cos(phase * 2 * .pi)) / 2 : 1
        animatedLensAndGlow(phase: phase, pulse: pulse)
      }
      .drawingGroup(opaque: false)
      .allowsHitTesting(false)

      // Static optical lens glass overlay (fresnel dots, dome highlight, specular rim) — GPU-cached
      staticGlassOverlay
        .drawingGroup(opaque: false)
        .allowsHitTesting(false)

      // Static speed readout overlay
      if let tokenSpeed {
        VStack(spacing: 4 * contentScale) {
          Color.clear.frame(width: 32 * contentScale, height: 26 * contentScale)
          Text(tokenSpeed).font(.system(size: 11 * contentScale, weight: .semibold, design: .monospaced))
            .monospacedDigit().foregroundStyle(.white.opacity(0.97))
            .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
            .lineLimit(1).minimumScaleFactor(0.7)
            .accessibilityLabel("输出速度估算 \(tokenSpeed)")
        }
        .padding(12 * contentScale)
        .allowsHitTesting(false)
      }
    }
    .onAppear { updateTempo() }
    .onChange(of: outputTokensPerSecond) { _ in updateTempo() }
    .onChange(of: animating) { _ in
      accumulatedPhase = 0
      phaseOrigin = Date()
      period = targetPeriod
    }
  }
  private var staticBezel: some View {
    ZStack {
      Circle().fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.045)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .overlay(
          Circle().stroke(
            LinearGradient(
              colors: [.white.opacity(active ? 0.42 : 0.22), .white.opacity(0.06)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            ),
            lineWidth: 1.0
          )
        )
      Circle().fill(.black.opacity(0.82)).padding(5)
    }
  }
  private var staticGlassOverlay: some View {
    ZStack {
      LampDotTexture(active: active).equatable()
      Circle().fill(
        LinearGradient(colors: [.white.opacity(active ? 0.26 : 0.06), .clear], startPoint: .top, endPoint: .center)
      ).padding(10)
      Circle().trim(from: 0.54, to: 0.86).stroke(.white.opacity(active ? 0.68 : 0.14), style: StrokeStyle(lineWidth: 1.6, lineCap: .round)).padding(12).rotationEffect(.degrees(5))
    }
  }
  private func updateTempo() {
    let now = Date()
    // 速度更新保留已走过的相位，避免每次日志通知都重启呼吸和波形。
    accumulatedPhase = (accumulatedPhase + now.timeIntervalSince(phaseOrigin) / period)
      .truncatingRemainder(dividingBy: 1)
    phaseOrigin = now
    period = targetPeriod
  }
  private func animatedLensAndGlow(phase: Double, pulse: Double) -> some View {
    ZStack {
      // GPU-composited halo shadow (no CGContext blur rasterization, no bounding-box growth)
      Circle()
        .stroke(color.opacity(active ? 0.25 + 0.50 * pulse : 0), lineWidth: 2)
        .padding(7)
        .shadow(color: color.opacity(active ? 0.35 + 0.55 * pulse : 0), radius: 14)
      Circle().fill(RadialGradient(colors: active ? [color.opacity(0.98), color.opacity(0.60), color.opacity(0.28)] : [color.opacity(0.08), color.opacity(0.025)], center: .init(x: 0.36, y: 0.28), startRadius: 0, endRadius: 85)).padding(8)
        .opacity(active ? 0.44 + 0.56 * pulse : 1)
        .overlay(Circle().stroke(color.opacity(active ? 0.30 + 0.48 * pulse : 0.14), lineWidth: 1).padding(8))
      VStack(spacing: 4 * contentScale) {
        Group {
          if symbol == "waveform.path", animating {
            ECGWaveform(phase: phase)
              .stroke(.white.opacity(0.95), style: StrokeStyle(lineWidth: 1.9 * contentScale,
                lineCap: .round, lineJoin: .round))
              .frame(width: 32 * contentScale, height: 26 * contentScale)
              .clipped()
          } else {
            Image(systemName: symbol).font(.system(size: 26 * contentScale, weight: .medium))
              .foregroundStyle(active ? Color.white.opacity(0.95) : color.opacity(0.14))
          }
        }
        .shadow(color: color.opacity(active ? 0.9 : 0), radius: 8)
        if tokenSpeed != nil {
          Color.clear.frame(height: 13 * contentScale)
        }
      }
      .padding(12 * contentScale)
    }
  }
}

// 灯面网点保持静态，避免动画每帧重新生成大量网点（尤其在 500% 尺寸时）。
struct LampDotTexture: View, Equatable {
  let active: Bool
  var body: some View {
      Canvas { context, size in
        for x in stride(from: CGFloat(12), to: size.width - 8, by: 5) {
          for y in stride(from: CGFloat(12), to: size.height - 8, by: 5) {
            guard hypot(x - size.width / 2, y - size.height / 2) < size.width / 2 - 12 else { continue }
            context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 1, height: 1)), with: .color(.white.opacity(active ? 0.15 : 0.035)))
          }
        }
      }
  }
}

// 波形沿水平方向连续滚动，与灯体呼吸共享同一相位和速度。
struct ECGWaveform: Shape {
  let phase: Double
  func path(in rect: CGRect) -> Path {
    let points: [(CGFloat, CGFloat)] = [(0, 0.5), (0.18, 0.5), (0.24, 0.4),
      (0.30, 0.5), (0.38, 0.5), (0.43, 0.72), (0.49, 0.12), (0.55, 0.9),
      (0.60, 0.5), (0.68, 0.5), (0.74, 0.35), (0.83, 0.5), (1, 0.5)]
    let offset = CGFloat(phase.truncatingRemainder(dividingBy: 1))
    var path = Path()
    for beat in -1...3 {
      for (index, point) in points.enumerated() {
        let position = CGPoint(x: (CGFloat(beat) + point.0 - offset) * rect.width / 1.6,
          y: point.1 * rect.height)
        if beat == -1 && index == 0 { path.move(to: position) }
        else { path.addLine(to: position) }
      }
    }
    return path
  }
}

@MainActor final class SignalAudio {
  static let shared = SignalAudio()
  private var sound: NSSound?
  func play(name: String, volume: Double) {
    guard let original = NSSound(named: NSSound.Name(name)), let next = original.copy() as? NSSound else { return }
    sound?.stop()
    next.volume = Float(max(0, min(1, volume)))
    sound = next
    next.play()
  }
}

@MainActor final class WindowSettings: ObservableObject {
  @Published var soundEnabled = UserDefaults.standard.object(forKey: "soundEnabled") as? Bool ?? true
  @Published var soundName = UserDefaults.standard.string(forKey: "soundName") ?? "Glass"
  @Published var soundVolume = UserDefaults.standard.object(forKey: "soundVolume") as? Double ?? 0.6
  @Published var lightsOnly = UserDefaults.standard.bool(forKey: "lightsOnly")
  @Published var horizontal = UserDefaults.standard.bool(forKey: "horizontal")
  @Published var showSessionTitle = UserDefaults.standard.object(forKey: "showSessionTitle") as? Bool ?? true
  @Published var sessionCount = 1
  @Published var demoState: SignalState? = nil
  var outerPadding: CGFloat { lightsOnly ? 10 : 22 }
  // 与 SessionSignalCard 的灯径、间距、padding 保持同一组尺寸；按实际行数计算，无三行截断。
  var boardSize: NSSize {
    let count = max(1, sessionCount)
    let lamp: CGFloat = lightsOnly ? 84 : 94
    let padding: CGFloat = lightsOnly ? 20 : 32
    let cardWidth = horizontal ? lamp * 3 + (lightsOnly ? 24 : 50) + padding : lamp + padding
    let cardHeight = (horizontal ? lamp : lamp * 3 + (lightsOnly ? 20 : 32))
      + padding + (lightsOnly ? 0 : 54) + (showSessionTitle ? (lightsOnly ? 21 : 28) : 0)
    let rows = horizontal ? count : (count + 2) / 3
    let columns = horizontal ? 1 : min(count, 3)
    return NSSize(width: CGFloat(columns) * cardWidth + CGFloat(columns - 1) * 10,
      height: CGFloat(rows) * cardHeight + CGFloat(rows - 1) * 12)
  }
  var fixedChromeHeight: CGFloat { lightsOnly ? 50 : 128 }
  func windowSize(at scale: CGFloat) -> NSSize {
    let board = boardSize
    return NSSize(width: board.width * scale + outerPadding * 2,
      height: (sessionCount == 0 ? 140 * scale : board.height * scale) + fixedChromeHeight)
  }
  var designSize: NSSize { windowSize(at: 1) }
  func scale(forWidth width: CGFloat) -> CGFloat {
    max(0.5, min(5, (width - outerPadding * 2) / boardSize.width))
  }
  @Published var pinned = UserDefaults.standard.object(forKey: "pinned") as? Bool ?? true
  @Published var allSpaces = UserDefaults.standard.object(forKey: "allSpaces") as? Bool ?? true
  @Published var scale = UserDefaults.standard.object(forKey: "scale") as? Double ?? 1
}

final class SignalPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { true }
  var toolbarHeight: CGFloat = 88

  private var dragStartFrame: NSRect?
  private var dragStartMouse = NSPoint.zero

  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDragged, let startFrame = dragStartFrame {
      let mouse = convertPoint(toScreen: event.locationInWindow)
      setFrameOrigin(NSPoint(x: startFrame.minX + mouse.x - dragStartMouse.x,
        y: startFrame.minY + mouse.y - dragStartMouse.y))
      return
    }
    if event.type == .leftMouseUp, dragStartFrame != nil {
      dragStartFrame = nil
      return
    }
    if event.type == .leftMouseDown, isMovable, let contentView {
      // 窗口坐标原点固定在左下角；NSHostingView 可能翻转，不能用它的 y 判断顶部按钮。
      let point = event.locationInWindow
      let bounds = NSRect(origin: .zero, size: contentView.bounds.size)
      let nearEdge = point.x < 7 || point.x > bounds.width - 7 || point.y < 7 || point.y > bounds.height - 7
      let controlsWidth: CGFloat = toolbarHeight <= 60 ? 96 : 104
      let toolbarControls = point.y > bounds.height - toolbarHeight && point.x > bounds.width - controlsWidth
      let resizeGrip = point.x > bounds.width - 36 && point.y < 36
      var hit = contentView.hitTest(contentView.convert(point, from: nil))
      var nativeControl = false
      while let view = hit {
        if view is NSControl { nativeControl = true; break }
        hit = view.superview
      }
      // 直接跟踪窗口级拖动事件，避免透明 SwiftUI/滚动容器吞掉 mouseDragged。
      // 仅拦截主面板背景；按钮、滚动条、缩放手柄仍由原控件响应。
      if bounds.contains(point), !nearEdge, !toolbarControls, !resizeGrip, !nativeControl {
        dragStartFrame = frame
        dragStartMouse = convertPoint(toScreen: event.locationInWindow)
        return
      }
    }
    super.sendEvent(event)
  }
}

// SwiftUI 的文字/背景会吞掉 mouseDown，不能依赖 isMovableByWindowBackground。
// 标题专用原生 hit region 直接交给 AppKit 执行窗口拖动，不覆盖右侧按钮。
struct WindowDragArea: NSViewRepresentable {
  func makeNSView(context: Context) -> DragView { DragView() }
  func updateNSView(_ nsView: DragView, context: Context) {}
  final class DragView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
  }
}

struct WindowResizeHandle: NSViewRepresentable {
  var settings: WindowSettings
  func makeNSView(context: Context) -> ResizeView {
    let view = ResizeView()
    view.settings = settings
    return view
  }
  func updateNSView(_ nsView: ResizeView, context: Context) { nsView.settings = settings }
  final class ResizeView: NSView {
    var settings: WindowSettings!
    private var startFrame: NSRect?
    private var startMouse = NSPoint.zero
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func draw(_ dirtyRect: NSRect) {
      NSColor.white.withAlphaComponent(0.4).setStroke()
      let path = NSBezierPath()
      for offset in [CGFloat(4), 9, 14] {
        path.move(to: NSPoint(x: bounds.maxX - offset - 5, y: 5))
        path.line(to: NSPoint(x: bounds.maxX - 5, y: offset + 5))
      }
      path.lineWidth = 1
      path.stroke()
    }
    override func mouseDown(with event: NSEvent) {
      startFrame = window?.frame
      startMouse = window?.convertPoint(toScreen: event.locationInWindow) ?? NSEvent.mouseLocation
    }
    override func mouseDragged(with event: NSEvent) {
      guard let window, let startFrame else { return }
      let mouse = window.convertPoint(toScreen: event.locationInWindow)
      let dx = mouse.x - startMouse.x
      let dy = startMouse.y - mouse.y
      // 高度包含固定操作区，不能再用窗口整体等比缩放；灯组尺寸由同一个 scale 驱动。
      let board = settings.boardSize
      let delta = abs(dx / board.width) > abs(dy / board.height) ? dx / board.width : dy / board.height
      let scale = max(0.5, min(5, settings.scale(forWidth: startFrame.width) + delta))
      let size = settings.windowSize(at: scale)
      window.setFrame(NSRect(x: startFrame.minX, y: startFrame.maxY - size.height,
        width: size.width, height: size.height), display: true)
    }
    override func mouseUp(with event: NSEvent) { startFrame = nil }
  }
}

final class DashboardFloatingPanel: NSPanel {
  override var canBecomeKey: Bool { true }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  let settings = WindowSettings()
  let hub = HubCoordinator()
  var panel: SignalPanel!
  var statusItem: NSStatusItem!
  var statusMenu: NSMenu!
  var dashboardPanel: DashboardFloatingPanel!
  let dashboardAnchor = DashboardPopoverAnchor()
  private var dashboardGlobalMonitor: Any?
  private var dashboardLocalMonitor: Any?
  var orbManager: OrbWindowManager!
  var boardPanel: NSPanel?
  var historyWindow: NSWindow?
  var shareWindow: NSWindow?
  var settingsWindow: NSWindow?
  var subscriptions: Set<AnyCancellable> = []
  private var applyingSettings = false
  private var soundGate = SessionSoundGate()
  private var showOrbs = false
  private var lastMenuBarSignature: String = ""
  private var sleepObservers: [NSObjectProtocol] = []

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    let isWindowCheck = CommandLine.arguments.contains("--window-check")

    panel = SignalPanel(contentRect: NSRect(x: 0, y: 0, width: 320, height: 760), styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
    panel.title = "Agent Signal"
    panel.identifier = NSUserInterfaceItemIdentifier("AgentSignal")
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.isMovable = true
    panel.isMovableByWindowBackground = false
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.contentMinSize = NSSize(width: 160, height: 380)
    panel.contentMaxSize = NSSize(width: 1600, height: 3800)
    let hostingView = NSHostingView(rootView: SignalView(
      settings: settings,
      hub: isWindowCheck ? nil : hub,
      onCollapse: { [weak self] in self?.collapseWindow() },
      onOpenDashboard: isWindowCheck ? nil : { [weak self] in self?.toggleDashboard() }
    ))
    // 布局由窗口尺寸驱动；禁止 hosting view 的理想尺寸反向锁住窗口。
    hostingView.sizingOptions = []
    panel.contentView = hostingView
    panel.center()
    panel.setFrameAutosaveName("AgentSignalWindow")
    applySettings()
    panel.delegate = self
    // 收起只隐藏窗口，菜单栏和监控继续工作；下次启动保留这个选择。
    if !UserDefaults.standard.bool(forKey: "menuBarOnly") { panel.orderFrontRegardless() }

    orbManager = OrbWindowManager(hub: hub)
    dashboardPanel = DashboardFloatingPanel(
      contentRect: NSRect(x: 0, y: 0, width: 460, height: 711),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    dashboardPanel.isOpaque = false
    dashboardPanel.backgroundColor = .clear
    dashboardPanel.hasShadow = true
    dashboardPanel.level = .popUpMenu
    dashboardPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    dashboardPanel.hidesOnDeactivate = false
    dashboardPanel.isReleasedWhenClosed = false
    let dashHosting = NSHostingView(rootView: DashboardView(hub: hub, anchor: dashboardAnchor))
    dashHosting.sizingOptions = []
    dashboardPanel.contentView = dashHosting

    hub.onOpenHistory = { [weak self] source in self?.openHistory(source: source) }
    hub.onOpenShare = { [weak self] in self?.openShare() }
    hub.onOpenSettings = { [weak self] in self?.openSettings() }
    hub.onToggleTrafficLight = { [weak self] in self?.toggleTrafficLightWindow() }
    hub.onToggleOrbs = { [weak self] in self?.toggleOrbs() }
    hub.onToggleBoard = { [weak self] in self?.toggleBoard() }
    hub.onAddOrb = { [weak self] in self?.addAndShowOrb() }
    hub.onOrbsChanged = { [weak self] in self?.orbManager.syncWindows() }

    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let menu = NSMenu()
    menu.delegate = self
    let dashItem = menu.addItem(withTitle: "打开仪表盘", action: #selector(toggleDashboard), keyEquivalent: "d")
    dashItem.tag = 1
    let tlItem = menu.addItem(withTitle: "显示红绿灯", action: #selector(toggleTrafficLightWindow), keyEquivalent: "l")
    tlItem.tag = 2
    let orbItem = menu.addItem(withTitle: "显示悬浮窗", action: #selector(toggleOrbs), keyEquivalent: "o")
    orbItem.tag = 3
    menu.addItem(withTitle: "新建悬浮窗", action: #selector(addAndShowOrb), keyEquivalent: "n")
    let boardItem = menu.addItem(withTitle: "实时排行看板", action: #selector(toggleBoard), keyEquivalent: "b")
    boardItem.tag = 4
    menu.addItem(.separator())
    menu.addItem(withTitle: "用量历史…", action: #selector(openHistoryAction), keyEquivalent: "h")
    menu.addItem(withTitle: "分享战绩…", action: #selector(openShareAction), keyEquivalent: "s")
    menu.addItem(withTitle: "设置…", action: #selector(openSettingsAction), keyEquivalent: ",")
    menu.addItem(withTitle: "重新检测", action: #selector(refresh), keyEquivalent: "r")
    menu.addItem(.separator())
    menu.addItem(withTitle: "退出 Agent Signal", action: #selector(quit), keyEquivalent: "q")
    for item in menu.items { item.target = self }
    statusMenu = menu
    if !isWindowCheck { installMainMenu() }

    if let button = statusItem.button {
      button.title = "AS"
      button.imagePosition = .imageLeading
      button.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .semibold)
      button.target = self
      button.action = #selector(statusItemClicked(_:))
      button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }
    statusItem.isVisible = true

    settings.objectWillChange.sink { [weak self] in
      DispatchQueue.main.async {
        self?.applySettings()
        self?.updateMenuBar()
      }
    }.store(in: &subscriptions)
    hub.objectWillChange.sink { [weak self] in
      DispatchQueue.main.async { self?.updateMenuBar() }
    }.store(in: &subscriptions)

    if !isWindowCheck {
      hub.start()
      showOrbs = UserDefaults.standard.bool(forKey: "hub.showOrbs")
      hub.areOrbsVisible = showOrbs
      orbManager.setVisible(showOrbs)
      registerSleepObservers()
    }
    updateMenuBar()
  }

  private func registerSleepObservers() {
    let nc = NSWorkspace.shared.notificationCenter
    let sleepNames: [NSNotification.Name] = [
      NSWorkspace.screensDidSleepNotification,
      NSWorkspace.willSleepNotification,
    ]
    let wakeNames: [NSNotification.Name] = [
      NSWorkspace.screensDidWakeNotification,
      NSWorkspace.didWakeNotification,
    ]
    for name in sleepNames {
      let token = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        Task { @MainActor in
          self?.hub.pauseForSleep()
        }
      }
      sleepObservers.append(token)
    }
    for name in wakeNames {
      let token = nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
        Task { @MainActor in
          self?.hub.resumeFromSleep()
        }
      }
      sleepObservers.append(token)
    }
  }
  func applySettings() {
    guard panel != nil, !applyingSettings else { return }
    applyingSettings = true
    defer { applyingSettings = false }
    panel.toolbarHeight = settings.lightsOnly ? 54 : 88
    panel.level = settings.pinned ? .floating : .normal
    panel.collectionBehavior = settings.allSpaces ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.moveToActiveSpace]
    // 窗口高度 = 缩放后的灯组实际高度 + 固定标题/边距，缩放和增减会话走相同链路。
    panel.resizeIncrements = NSSize(width: 1, height: 1)
    panel.contentMinSize = settings.windowSize(at: 0.5)
    panel.contentMaxSize = settings.windowSize(at: 5)
    let scale = max(0.5, min(5.0, settings.scale))
    let frame = panel.frame
    let newSize = settings.windowSize(at: scale)
    if abs(frame.width - newSize.width) > 0.5 || abs(frame.height - newSize.height) > 0.5 {
      panel.setFrame(NSRect(x: frame.minX, y: frame.maxY - newSize.height, width: newSize.width, height: newSize.height), display: true)
    }
    // 窗口检查只验证布局，不把测试开关写入用户的真实偏好。
    guard !CommandLine.arguments.contains("--window-check") else { return }
    UserDefaults.standard.set(settings.pinned, forKey: "pinned")
    UserDefaults.standard.set(settings.allSpaces, forKey: "allSpaces")
    UserDefaults.standard.set(scale, forKey: "scale")
    UserDefaults.standard.set(settings.lightsOnly, forKey: "lightsOnly")
    UserDefaults.standard.set(settings.horizontal, forKey: "horizontal")
    UserDefaults.standard.set(settings.showSessionTitle, forKey: "showSessionTitle")
    UserDefaults.standard.set(settings.soundEnabled, forKey: "soundEnabled")
    UserDefaults.standard.set(settings.soundName, forKey: "soundName")
    UserDefaults.standard.set(settings.soundVolume, forKey: "soundVolume")
  }
  func windowWillResize(_ sender: NSWindow, to frameSize: NSSize) -> NSSize {
    settings.windowSize(at: settings.scale(forWidth: frameSize.width))
  }
  func windowDidResize(_ notification: Notification) {
    guard !applyingSettings else { return }
    let scale = settings.scale(forWidth: panel.frame.width)
    if abs(settings.scale - scale) > 0.001 { settings.scale = scale }
  }
  func updateMenuBar() {
    let isWindowCheck = CommandLine.arguments.contains("--window-check")
    let sessions: [SignalSnapshot] = {
      if let demo = settings.demoState {
        return [SignalSnapshot(thread: ThreadRecord(id: "preview", title: "会话状态预览", path: "", project: "Demo"), state: demo)]
      }
      return isWindowCheck ? [] : hub.trafficLightSnapshots
    }()
    let state: SignalState = {
      if let demo = settings.demoState { return demo }
      return sessions.min { HubTrafficLightTracker.sortOrder(for: $0.state) < HubTrafficLightTracker.sortOrder(for: $1.state) }?.state ?? .unknown
    }()
    let count = settings.demoState == nil ? sessions.count : 1
    if settings.sessionCount != count { settings.sessionCount = count }
    // 收起后直接呈现总速度或可配置多维指标；展开窗口保留 AS + 数量 + 可选扩展。
    let totalSpeed: String = {
      if settings.demoState == nil && hub.outputTPS > 0 {
        return "Total \(SpeedNumberFormatter.formatTPS(hub.outputTPS)) tok/s"
      }
      return totalOutputSpeedText(sessions)
    }()
    var titleText: String
    if isWindowCheck {
      titleText = panel.isVisible ? (count > 0 ? "AS \(count)" : "AS")
        : totalOutputSpeedText(sessions, includeLabel: false)
    } else if panel.isVisible {
      titleText = count > 0 ? "AS \(count)" : "AS"
      if hub.settings.menuBarShowSpeed && hub.outputTPS > 0 {
        titleText += " · \(SpeedNumberFormatter.formatTPS(hub.outputTPS))"
      }
    } else {
      var parts: [String] = []
      if hub.settings.menuBarShowSpeed {
        let rate = hub.outputTPS > 0 ? "\(SpeedNumberFormatter.formatTPS(hub.outputTPS)) tok/s"
          : totalOutputSpeedText(sessions, includeLabel: false)
        parts.append(rate)
      }
      if hub.settings.menuBarShowCost {
        parts.append(hub.formatMoney(usd: hub.todayCostUSD))
      }
      if hub.settings.menuBarShowTraffic {
        parts.append("↓\(SpeedNumberFormatter.formatBytesPerSec(hub.traffic.rxBytesPerSec))")
      }
      if hub.settings.menuBarShowSystem {
        parts.append(String(format: "C%.0f%% M%.0f%%", hub.systemUsage.cpuPercent, hub.systemUsage.memoryPercent))
      }
      titleText = parts.isEmpty ? totalOutputSpeedText(sessions, includeLabel: false) : parts.joined(separator: " ")
    }
    let shouldPlay = soundGate.shouldPlay(sessions, connected: true, preview: settings.demoState != nil)
    if shouldPlay && settings.soundEnabled {
      SignalAudio.shared.play(name: settings.soundName, volume: settings.soundVolume)
    }
    let currentTPS: Double = {
      if isWindowCheck { return totalOutputTokensPerSecond(sessions) ?? 0 }
      if hub.outputTPS > 0 { return hub.outputTPS }
      return totalOutputTokensPerSecond(sessions) ?? 0
    }()
    let outputRedline = hub.settings.currentRedline(for: .outputSpeed)
    let gaugeProgress: Double = {
      if let demo = settings.demoState { return demo == .running ? 0.62 : 0.0 }
      if isWindowCheck { return 0.0 }
      if hub.settings.metric == .outputSpeed && hub.smoothHeat > 0.005 {
        return max(0.04, min(1.0, hub.smoothHeat))
      }
      return MenuBarSpeedGauge.progress(forTPS: currentTPS, redline: outputRedline, isRunning: state == .running)
    }()
    let gaugeOverdrive: Double = {
      if settings.demoState != nil || isWindowCheck { return 0.0 }
      if hub.settings.metric == .outputSpeed { return hub.smoothOverdrive }
      return SpeedHeatSpring.rawOverdrive(value: currentTPS, redline: outputRedline)
    }()
    let progressBucket = gaugeProgress > 0 ? max(1, Int((gaugeProgress * 100.0).rounded())) : 0
    let overdriveBucket = Int((gaugeOverdrive * 10.0).rounded())
    let tintRed = !isWindowCheck && hub.settings.menuBarShowSystem && (hub.systemUsage.cpuPercent >= 90 || hub.systemUsage.memoryPercent >= 90)
    let toolTip = "Agent Signal · \(state.title) · \(count) 个会话 · \(totalSpeed)\(settings.demoState != nil ? "（预览）" : "")"
    let sig = "\(titleText)|\(state.rawValue)|\(tintRed)|\(progressBucket)|\(overdriveBucket)|\(toolTip)"
    if sig == lastMenuBarSignature { return }
    lastMenuBarSignature = sig
    statusItem.button?.title = titleText
    statusItem.button?.contentTintColor = tintRed ? .systemRed : nil
    let image = MenuBarSpeedGauge.makeImage(
      progress: gaugeProgress,
      overdrive: gaugeOverdrive,
      state: state,
      tintRed: tintRed
    )
    statusItem.button?.image = image
    statusItem.button?.toolTip = toolTip
  }
  @objc func statusItemClicked(_ sender: NSStatusBarButton) {
    if NSApp.currentEvent?.type == .rightMouseUp {
      statusItem.menu = statusMenu
      sender.performClick(nil)
      statusItem.menu = nil
    } else {
      toggleDashboard()
    }
  }
  @objc func toggleDashboard() {
    if dashboardPanel.isVisible {
      closeDashboard()
    } else {
      showDashboard()
    }
  }

  private func showDashboard() {
    guard let button = statusItem.button, let buttonWindow = button.window else { return }
    let btnRect = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))
    let panelSize = NSSize(width: 460, height: 711)
    let screen = NSScreen.screens.first(where: { $0.frame.intersects(btnRect) })?.visibleFrame
      ?? NSScreen.main?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let rawX = btnRect.midX - panelSize.width / 2
    let clampedX = min(max(screen.minX + 8, rawX), screen.maxX - panelSize.width - 8)
    let y = max(screen.minY + 8, btnRect.minY - panelSize.height - 2)
    dashboardAnchor.arrowCenterX = btnRect.midX - clampedX
    dashboardPanel.setFrame(NSRect(x: clampedX, y: y, width: panelSize.width, height: panelSize.height), display: true)
    dashboardPanel.alphaValue = 0
    dashboardPanel.orderFrontRegardless()
    dashboardPanel.makeKey()
    hub.isDashboardVisible = true
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = 0.12
      dashboardPanel.animator().alphaValue = 1
    }
    installDashboardDismissMonitors()
  }

  func closeDashboard() {
    removeDashboardDismissMonitors()
    if dashboardPanel != nil && dashboardPanel.isVisible {
      dashboardPanel.orderOut(nil)
    }
    hub.isDashboardVisible = false
  }

  private func installDashboardDismissMonitors() {
    removeDashboardDismissMonitors()
    dashboardGlobalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
      Task { @MainActor in self?.closeDashboard() }
    }
    dashboardLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
      guard let self, self.dashboardPanel.isVisible else { return event }
      if event.type == .keyDown && event.keyCode == 53 { // Escape
        self.closeDashboard()
        return nil
      }
      if event.type == .leftMouseDown || event.type == .rightMouseDown {
        if event.window === self.dashboardPanel { return event }
        if let btnWin = self.statusItem.button?.window, event.window === btnWin { return event }
        if event.window?.className.contains("Menu") == true { return event }
        self.closeDashboard()
      }
      return event
    }
  }

  private func removeDashboardDismissMonitors() {
    if let m = dashboardGlobalMonitor { NSEvent.removeMonitor(m); dashboardGlobalMonitor = nil }
    if let m = dashboardLocalMonitor { NSEvent.removeMonitor(m); dashboardLocalMonitor = nil }
  }
  @objc func toggleTrafficLightWindow() {
    if panel.isVisible { collapseWindow() } else { showWindow() }
  }
  @objc func toggleOrbs() {
    showOrbs.toggle()
    hub.areOrbsVisible = showOrbs
    UserDefaults.standard.set(showOrbs, forKey: "hub.showOrbs")
    orbManager.setVisible(showOrbs)
  }
  @objc func addAndShowOrb() {
    hub.addOrb()
    showOrbs = true
    hub.areOrbsVisible = true
    UserDefaults.standard.set(true, forKey: "hub.showOrbs")
    orbManager.setVisible(true)
  }
  // HIG Rule 1.1 & 1.2: standard macOS main menu so ⌘,/⌘W/⌘M/⌘C/⌘V/⌘A/⌘Q work in all windows.
  private func installMainMenu() {
    let main = NSMenu()

    let appItem = NSMenuItem()
    let appMenu = NSMenu(title: "Agent Signal")
    let settingsItem = appMenu.addItem(withTitle: "设置…", action: #selector(openSettingsAction), keyEquivalent: ",")
    settingsItem.target = self
    appMenu.addItem(.separator())
    let hideItem = appMenu.addItem(withTitle: "隐藏 Agent Signal", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    hideItem.target = NSApp
    let hideOthers = appMenu.addItem(withTitle: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
    hideOthers.keyEquivalentModifierMask = [.command, .option]
    hideOthers.target = NSApp
    appMenu.addItem(.separator())
    let quitItem = appMenu.addItem(withTitle: "退出 Agent Signal", action: #selector(quit), keyEquivalent: "q")
    quitItem.target = self
    appItem.submenu = appMenu
    main.addItem(appItem)

    let editItem = NSMenuItem()
    let editMenu = NSMenu(title: "编辑")
    editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
    let redo = editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "z")
    redo.keyEquivalentModifierMask = [.command, .shift]
    editMenu.addItem(.separator())
    editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editItem.submenu = editMenu
    main.addItem(editItem)

    let windowItem = NSMenuItem()
    let windowMenu = NSMenu(title: "窗口")
    windowMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    windowMenu.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
    windowItem.submenu = windowMenu
    main.addItem(windowItem)

    NSApp.mainMenu = main
  }

  // HIG Rule 1.3: dynamically update menu titles and checkmarks to reflect current state.
  func menuWillOpen(_ menu: NSMenu) {
    guard menu === statusMenu else { return }
    if let item = menu.item(withTag: 1) {
      item.title = dashboardPanel.isVisible ? "收起仪表盘" : "打开仪表盘"
      item.state = dashboardPanel.isVisible ? .on : .off
    }
    if let item = menu.item(withTag: 2) {
      item.title = panel.isVisible ? "收起红绿灯" : "显示红绿灯"
      item.state = panel.isVisible ? .on : .off
    }
    if let item = menu.item(withTag: 3) {
      item.title = showOrbs ? "隐藏悬浮窗" : "显示悬浮窗"
      item.state = showOrbs ? .on : .off
    }
    if let item = menu.item(withTag: 4) {
      let boardVisible = boardPanel?.isVisible ?? false
      item.state = boardVisible ? .on : .off
    }
  }

  @objc func toggleBoard() {
    if let board = boardPanel, board.isVisible {
      board.orderOut(nil)
      return
    }
    if boardPanel == nil {
      let panel = NSPanel(contentRect: NSRect(x: 120, y: 200, width: 430, height: 380),
        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
      panel.isOpaque = false
      panel.backgroundColor = .clear
      panel.level = .floating
      panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
      panel.isMovableByWindowBackground = true
      panel.setFrameAutosaveName("AgentSignalBoardPanel")
      let hosting = NSHostingView(rootView: RankingBoardView(hub: hub, onClose: { [weak self] in self?.boardPanel?.orderOut(nil) }))
      hosting.sizingOptions = []
      panel.contentView = hosting
      boardPanel = panel
    }
    boardPanel?.orderFrontRegardless()
  }
  @objc func openHistoryAction() { openHistory(source: nil) }
  func openHistory(source: AgentSource?) {
    closeDashboard()
    hub.historyFilterSource = source
    if historyWindow == nil {
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 680),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
      win.title = "用量历史"
      win.titlebarAppearsTransparent = true
      win.minSize = NSSize(width: 860, height: 580)
      win.toolbarStyle = .unified
      win.collectionBehavior.insert(.fullScreenPrimary)
      win.isReleasedWhenClosed = false
      win.contentViewController = NSHostingController(rootView: HistoryWindowView(hub: hub))
      win.center()
      win.setFrameAutosaveName("AgentSignalHistoryWindow")
      historyWindow = win
    }
    NSApp.activate(ignoringOtherApps: true)
    historyWindow?.makeKeyAndOrderFront(nil)
  }
  @objc func openShareAction() { openShare() }
  func openShare() {
    closeDashboard()
    if shareWindow == nil {
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 760, height: 700),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
      win.title = "分享战绩"
      win.titlebarAppearsTransparent = true
      win.minSize = NSSize(width: 680, height: 620)
      win.toolbarStyle = .unified
      win.collectionBehavior.insert(.fullScreenPrimary)
      win.isReleasedWhenClosed = false
      win.contentViewController = NSHostingController(rootView: ShareStudioView(hub: hub))
      win.center()
      win.setFrameAutosaveName("AgentSignalShareWindow")
      shareWindow = win
    }
    NSApp.activate(ignoringOtherApps: true)
    shareWindow?.makeKeyAndOrderFront(nil)
  }
  @objc func openSettingsAction() { openSettings() }
  func openSettings() {
    closeDashboard()
    if settingsWindow == nil {
      let win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 840, height: 600),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
      win.title = "设置"
      win.titlebarAppearsTransparent = true
      win.minSize = NSSize(width: 780, height: 520)
      win.toolbarStyle = .unified
      win.collectionBehavior.insert(.fullScreenPrimary)
      win.isReleasedWhenClosed = false
      win.contentViewController = NSHostingController(rootView: SettingsWindowView(hub: hub, signalSettings: settings))
      win.center()
      win.setFrameAutosaveName("AgentSignalSettingsWindow")
      settingsWindow = win
    }
    NSApp.activate(ignoringOtherApps: true)
    settingsWindow?.makeKeyAndOrderFront(nil)
  }
  @objc func showWindow() {
    UserDefaults.standard.set(false, forKey: "menuBarOnly")
    panel.orderFrontRegardless()
    updateMenuBar()
  }
  @objc func collapseWindow() {
    UserDefaults.standard.set(true, forKey: "menuBarOnly")
    panel.orderOut(nil)
    statusItem.isVisible = true
    updateMenuBar()
  }
  @objc func refresh() {
    hub.triggerScan()
  }
  func applicationWillTerminate(_ notification: Notification) {
    closeDashboard()
    let nc = NSWorkspace.shared.notificationCenter
    for token in sleepObservers { nc.removeObserver(token) }
    sleepObservers.removeAll()
    hub.stop()
  }
  @objc func quit() { NSApp.terminate(nil) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    showWindow()
    return true
  }
}

@main struct AgentSignalMain {
  @MainActor static func main() {
    let app = NSApplication.shared
    if CommandLine.arguments.contains("--window-check") {
      let domain = Bundle.main.bundleIdentifier ?? "local.agentsignal.desktop"
      let saved = UserDefaults.standard.persistentDomain(forName: domain)
      defer {
        if let saved { UserDefaults.standard.setPersistentDomain(saved, forName: domain) }
        else { UserDefaults.standard.removePersistentDomain(forName: domain) }
      }
      let delegate = AppDelegate()
      delegate.applicationDidFinishLaunching(Notification(name: NSApplication.didFinishLaunchingNotification))
      func check(_ condition: Bool, _ message: String) {
        if !condition { fputs("FAIL: \(message)\n", stderr); exit(1) }
      }
      check(delegate.panel.styleMask.contains(.resizable), "Native resize is enabled")
      for lightsOnly in [false, true] {
        for horizontal in [false, true] {
          delegate.settings.lightsOnly = lightsOnly
          delegate.settings.horizontal = horizontal
          delegate.settings.scale = 0.75
          delegate.applySettings()
          check(abs(delegate.panel.frame.width - delegate.settings.windowSize(at: 0.75).width) < 1, "Layout width")
          check(abs(delegate.panel.frame.height - delegate.settings.windowSize(at: 0.75).height) < 1, "Layout height")
          let before = delegate.panel.frame
          delegate.panel.setFrameOrigin(NSPoint(x: before.minX + 15, y: before.minY + 10))
          check(abs(delegate.panel.frame.minX - before.minX - 15) < 1, "Window movement")
          let frame = delegate.panel.frame
          delegate.panel.setFrame(NSRect(x: frame.minX, y: frame.minY,
            width: delegate.settings.windowSize(at: 0.9).width, height: delegate.settings.windowSize(at: 0.9).height), display: false)
          delegate.windowDidResize(Notification(name: NSWindow.didResizeNotification))
          check(abs(delegate.settings.scale - 0.9) < 0.01, "Resize synchronizes slider")
        }
      }
      for lightsOnly in [false, true] {
        for horizontal in [false, true] {
          delegate.settings.lightsOnly = lightsOnly
          delegate.settings.horizontal = horizontal
          for count in [0, 1, 3, 7] {
            delegate.settings.sessionCount = count
            for scale in [0.5, 1.0, 2.0, 5.0] {
              delegate.settings.scale = scale
              delegate.applySettings()
              let size = delegate.settings.windowSize(at: scale)
              check(abs(delegate.panel.frame.width - size.width) < 1, "Multi-session scaled width")
              check(abs(delegate.panel.frame.height - size.height) < 1, "Content-driven height")
              check(abs(delegate.panel.contentMaxSize.width - delegate.settings.windowSize(at: 5).width) < 1,
                "500% native resize limit")
            }
          }
        }
      }
      delegate.settings.lightsOnly = true
      delegate.settings.horizontal = true
      delegate.settings.sessionCount = 1
      delegate.settings.showSessionTitle = false
      check(delegate.settings.windowSize(at: 1).height == 154, "One horizontal lamp group fits exactly")
      delegate.settings.horizontal = false
      check(delegate.settings.windowSize(at: 1).height == 342, "One vertical lamp group fits exactly")
      delegate.settings.showSessionTitle = true
      check(delegate.settings.windowSize(at: 1).height == 363, "Title adds height to vertical group")
      delegate.settings.horizontal = true
      check(delegate.settings.windowSize(at: 1).height == 175, "Title adds height to horizontal group")
      delegate.settings.scale = 2
      delegate.applySettings()
      check(abs(delegate.panel.frame.height - delegate.settings.windowSize(at: 2).height) < 1,
        "Title height scales with lamp group")
      delegate.collapseWindow()
      check(!delegate.panel.isVisible, "Collapse hides window")
      check(delegate.statusItem.button != nil, "Menu bar stays available")
      print("Collapsed menu bar: \(delegate.statusItem.button?.title ?? "missing")")
      delegate.showWindow()
      check(delegate.panel.isVisible, "Menu action restores window")
      delegate.panel.orderOut(nil)
      print("PASS: native window movement, resize, four layouts, collapse and restore")
      return
    }
    if let index = CommandLine.arguments.firstIndex(of: "--render-dashboard-preview"),
      CommandLine.arguments.indices.contains(index + 1) {
      app.setActivationPolicy(.accessory)
      let previewHub = HubCoordinator()
      let previewAnchor = DashboardPopoverAnchor()
      previewAnchor.arrowCenterX = 280
      let view = DashboardView(hub: previewHub, anchor: previewAnchor)
        .padding(24)
        .background(Color(red: 0.08, green: 0.09, blue: 0.13))
      let renderer = ImageRenderer(content: view)
      renderer.scale = 2
      if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let data = bitmap.representation(using: .png, properties: [:]) {
        do {
          try data.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
          return
        } catch { fputs("\(error.localizedDescription)\n", stderr); exit(1) }
      }
      fputs("Unable to render dashboard preview\n", stderr)
      exit(1)
    }
    if let index = CommandLine.arguments.firstIndex(of: "--render-orb-grid"),
      CommandLine.arguments.indices.contains(index + 1) {
      app.setActivationPolicy(.accessory)
      let heat = 0.68
      let lv = 9
      let accent = HeatColorPalette.color(forHeat: heat, overdrive: 0)
      let gridView = VStack(alignment: .leading, spacing: 14) {
        Text("AGENT SIGNAL · 5 ANIMATED FLOATING ORB STYLES")
          .font(.system(size: 14, weight: .bold, design: .rounded))
          .foregroundStyle(.white)
        HStack(spacing: 18) {
          VStack(spacing: 6) {
            LedGaugeOrbView(heat: heat, accent: accent, valueText: "184", unitText: "tok/s", titleText: "磁悬浮列车", animating: false, isActive: true, intensity: 1.0, themeID: "vehicles", level: lv, staticPhase: 2.1)
              .frame(width: 152, height: 152)
            Text("LED 仪表").font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
          }
          VStack(spacing: 6) {
            NeedleTachOrbView(heat: heat, accent: accent, valueText: "184", unitText: "tok/s", animating: false, isActive: true, intensity: 1.0, themeID: "cosmos", level: lv, staticPhase: 2.1)
              .frame(width: 152, height: 152)
            Text("指针转速表").font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
          }
          VStack(spacing: 6) {
            LiquidEnergyOrbView(heat: heat, accent: accent, valueText: "184", unitText: "tok/s", animating: false, isActive: true, intensity: 1.0, themeID: "cultivation", level: lv, staticPhase: 2.1)
              .frame(width: 152, height: 152)
            Text("能量液球").font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
          }
          VStack(spacing: 6) {
            ReactorOrbView(heat: heat, accent: accent, valueText: "184", unitText: "tok/s", animating: false, isActive: true, intensity: 1.0, themeID: "magic", level: lv, staticPhase: 2.1)
              .frame(width: 152, height: 152)
            Text("反应堆").font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
          }
          VStack(spacing: 6) {
            MinimalRingOrbView(heat: heat, accent: accent, valueText: "184", unitText: "tok/s", animating: false, isActive: true, intensity: 1.0, themeID: "engineer", level: lv, staticPhase: 2.1)
              .frame(width: 152, height: 152)
            Text("极简圆环").font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
          }
        }
      }
      .padding(24)
      .background(Color(red: 0.04, green: 0.06, blue: 0.10))
      let renderer = ImageRenderer(content: gridView)
      renderer.scale = 2
      if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let data = bitmap.representation(using: .png, properties: [:]) {
        do {
          try data.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
          return
        } catch { fputs("\(error.localizedDescription)\n", stderr); exit(1) }
      }
      fputs("Unable to render orb grid\n", stderr)
      exit(1)
    }
    if let index = CommandLine.arguments.firstIndex(of: "--render-theme-grid"),
      CommandLine.arguments.indices.contains(index + 1) {
      app.setActivationPolicy(.accessory)
      let previewLevels = [0, 4, 9, 13]
      let gridView = VStack(alignment: .leading, spacing: 14) {
        Text("AGENT SIGNAL · 9 THEMES × 4 SPEED LEVELS")
          .font(.system(size: 16, weight: .bold, design: .rounded))
          .foregroundStyle(.white)
          .padding(.bottom, 4)
        ForEach(SpeedTitleTheme.builtInThemes) { theme in
          HStack(spacing: 14) {
            Text(theme.name)
              .font(.system(size: 13, weight: .semibold))
              .foregroundStyle(.white.opacity(0.92))
              .frame(width: 82, alignment: .leading)
            ForEach(previewLevels, id: \.self) { lv in
              let heat = lv == 0 ? 0.0 : Double(lv) / 13.0
              let accent = HeatColorPalette.color(forHeat: heat, overdrive: lv >= 12 ? 0.5 : 0)
              VStack(spacing: 4) {
                ZStack {
                  ThemeStageAnimationView(
                    themeID: theme.id,
                    level: lv,
                    heat: heat,
                    overdrive: lv >= 12 ? 0.6 : 0,
                    accent: accent,
                    intensity: 1.0,
                    animating: false,
                    staticPhase: 2.4
                  )
                  .frame(width: 64, height: 64)
                  HeroSpeedometerBezelView(
                    heat: heat,
                    overdrive: lv >= 12 ? 0.6 : 0,
                    accent: accent,
                    animating: false,
                    isActive: lv > 0,
                    staticPhase: 2.4
                  )
                  .frame(width: 96, height: 96)
                }
                .frame(width: 96, height: 96)
                Text("Lv.\(lv) \(theme.label(for: lv))")
                  .font(.system(size: 10, weight: .medium))
                  .foregroundStyle(.white.opacity(0.82))
                  .lineLimit(1)
              }
              .frame(width: 106)
            }
          }
        }
      }
      .padding(24)
      .background(Color(red: 0.04, green: 0.06, blue: 0.10))
      let renderer = ImageRenderer(content: gridView)
      renderer.scale = 2
      if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let data = bitmap.representation(using: .png, properties: [:]) {
        do {
          try data.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
          return
        } catch { fputs("\(error.localizedDescription)\n", stderr); exit(1) }
      }
      fputs("Unable to render theme grid\n", stderr)
      exit(1)
    }
    if let index = CommandLine.arguments.firstIndex(of: "--render-preview"),
      CommandLine.arguments.indices.contains(index + 1) {
      app.setActivationPolicy(.accessory)
      let settings = WindowSettings()
      settings.demoState = .running
      settings.lightsOnly = CommandLine.arguments.contains("--lights-only")
      settings.horizontal = CommandLine.arguments.contains("--horizontal")
      settings.scale = 1
      var previewSessions: [SignalSnapshot]? = nil
      if CommandLine.arguments.contains("--multi") {
        settings.demoState = nil
        previewSessions = [
          SignalSnapshot(thread: ThreadRecord(id: "preview-a", title: "会话 A · 图表优化", path: "", project: "Preview"), state: .running, lastEventAt: Date()),
          SignalSnapshot(thread: ThreadRecord(id: "preview-b", title: "会话 B · 等待确认", path: "", project: "Preview"), state: .attention, lastEventAt: Date()),
          SignalSnapshot(thread: ThreadRecord(id: "preview-c", title: "会话 C · 参数设置", path: "", project: "Preview"), state: .running, lastEventAt: Date())
        ]
        settings.sessionCount = 3
      }
      let view = SignalView(settings: settings, previewSessions: previewSessions, interactive: false)
        .frame(width: settings.designSize.width, height: settings.designSize.height)
      let renderer = ImageRenderer(content: view)
      renderer.scale = 2
      if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
        let bitmap = NSBitmapImageRep(data: tiff),
        let data = bitmap.representation(using: .png, properties: [:]) {
        do {
          try data.write(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
          return
        } catch { fputs("\(error.localizedDescription)\n", stderr); exit(1) }
      }
      fputs("Unable to render preview\n", stderr)
      exit(1)
    }
    let delegate = AppDelegate()
    app.delegate = delegate
    withExtendedLifetime(delegate) { app.run() }
  }
}
