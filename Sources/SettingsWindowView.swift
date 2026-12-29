import AppKit
import SwiftUI

struct SettingsWindowView: View {
  @ObservedObject var hub: HubCoordinator
  @ObservedObject var hubSettings: HubSettings
  @ObservedObject var signalSettings: WindowSettings
  @State private var selectedTab: SettingsTab = .general
  @State private var hoveredTab: SettingsTab? = nil
  @State private var sourceSearch: String = ""
  @State private var showClearHistoryConfirm = false
  @Namespace private var sidebarTabNS
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  init(hub: HubCoordinator, signalSettings: WindowSettings) {
    self.hub = hub
    self.hubSettings = hub.settings
    self.signalSettings = signalSettings
  }

  enum SettingsTab: String, CaseIterable, Identifiable {
    case general, trafficLight, orbs, menuBar, sources, cost, lanAndQuota, about
    var id: String { rawValue }
    var title: String {
      switch self {
      case .general: return "通用"
      case .trafficLight: return "红绿灯"
      case .orbs: return "悬浮窗"
      case .menuBar: return "菜单栏"
      case .sources: return "数据来源"
      case .cost: return "费用与货币"
      case .lanAndQuota: return "局域网与额度"
      case .about: return "关于与诊断"
      }
    }
    var icon: String {
      switch self {
      case .general: return "gearshape"
      case .trafficLight: return "lightbulb.led.fill"
      case .orbs: return "circle.circle"
      case .menuBar: return "menubar.rectangle"
      case .sources: return "externaldrive.connected.to.line.below"
      case .cost: return "dollarsign.circle"
      case .lanAndQuota: return "network"
      case .about: return "info.circle"
      }
    }
    var tint: Color {
      switch self {
      case .general: return Color(hex: "#38BDF8")
      case .trafficLight: return Color(hex: "#34D399")
      case .orbs: return Color(hex: "#A78BFA")
      case .menuBar: return Color(hex: "#60A5FA")
      case .sources: return Color(hex: "#2DD4BF")
      case .cost: return Color(hex: "#F59E0B")
      case .lanAndQuota: return Color(hex: "#818CF8")
      case .about: return Color(hex: "#94A3B8")
      }
    }
  }

  var body: some View {
    ZStack {
      MacFrostedStage(
        preset: hub.settings.blurStyle,
        strength: hub.settings.blurStrength,
        accent: selectedTab.tint,
        heat: 0.25,
        blendingMode: .withinWindow
      )
      .ignoresSafeArea(.container, edges: .top)

      HStack(spacing: 0) {
        frostedSidebar
        MacGlassDivider(vertical: true)
        ScrollView(.vertical, showsIndicators: true) {
          VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
              Image(systemName: selectedTab.icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(selectedTab.tint)
                .frame(width: 28, height: 28)
                .background(
                  RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selectedTab.tint.opacity(0.18))
                )
                .overlay(
                  RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(selectedTab.tint.opacity(0.35), lineWidth: 0.8)
                )
              Text(selectedTab.title)
                .font(.title2.weight(.semibold))
                .foregroundStyle(.primary)
              Spacer()
            }
            .padding(.bottom, 2)

            switch selectedTab {
            case .general: generalTab
            case .trafficLight: trafficLightTab
            case .orbs: orbsTab
            case .menuBar: menuBarTab
            case .sources: sourcesTab
            case .cost: costTab
            case .lanAndQuota: lanAndQuotaTab
            case .about: aboutTab
            }
          }
          .padding(.horizontal, 22)
          .padding(.top, 14)
          .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      .padding(.top, 30)
    }
    .frame(minWidth: 780, minHeight: 520)
    .preferredColorScheme(hub.settings.appearance.colorScheme)
    .alert("清空本地用量历史？", isPresented: $showClearHistoryConfirm) {
      Button("取消", role: .cancel) {}
      Button("清空历史", role: .destructive) {
        hub.clearHistory()
      }
    } message: {
      Text("将删除 ~/Library/Application Support/AgentSignal/history.sqlite 中的全部历史汇总与流量记录，此操作不可撤销。")
    }
  }

  private var frostedSidebar: some View {
    VStack(alignment: .leading, spacing: 4) {
      ForEach(SettingsTab.allCases) { tab in
        let isSelected = (selectedTab == tab)
        let isHovered = (hoveredTab == tab && !isSelected)
        let count = badgeCount(for: tab)
        let pill = RoundedRectangle(cornerRadius: 10, style: .continuous)

        Button {
          if reduceMotion {
            selectedTab = tab
          } else {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
              selectedTab = tab
            }
          }
        } label: {
          HStack(spacing: 9) {
            Image(systemName: tab.icon)
              .font(.system(size: 11.5, weight: .semibold))
              .foregroundStyle(isSelected ? .white : tab.tint)
              .frame(width: 24, height: 24)
              .background(
                RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                  .fill(isSelected ? tab.tint : tab.tint.opacity(0.16))
              )
            Text(tab.title)
              .font(.callout.weight(isSelected ? .semibold : .medium))
              .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.84))
              .lineLimit(1)
              .fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: 4)
            if count > 0 {
              Text("\(count)")
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(isSelected ? tab.tint : .secondary)
                .padding(.horizontal, 6).padding(.vertical, 1.5)
                .background(
                  Capsule().fill(isSelected ? tab.tint.opacity(0.18) : Color.primary.opacity(0.08))
                )
            }
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 7)
          .background {
            sidebarRowBackground(isSelected: isSelected, isHovered: isHovered, tab: tab, pill: pill)
          }
          .overlay {
            if isSelected {
              sidebarRowRim(tab: tab, pill: pill)
            }
          }
          .contentShape(pill)
        }
        .buttonStyle(.plain)
        .onHover { inside in hoveredTab = inside ? tab : (hoveredTab == tab ? nil : hoveredTab) }
      }
      Spacer()
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 12)
    .frame(width: 214)
    .background(
      ZStack {
        if !reduceTransparency {
          Rectangle().fill(.ultraThinMaterial)
        }
        Rectangle().fill(Color.black.opacity(colorScheme == .dark ? 0.14 : 0.02))
      }
      .allowsHitTesting(false)
    )
  }

  @ViewBuilder private func sidebarRowBackground(isSelected: Bool, isHovered: Bool, tab: SettingsTab, pill: RoundedRectangle) -> some View {
    if isSelected {
      ZStack {
        if !reduceTransparency {
          pill
            .fill(tab.tint.opacity(colorScheme == .dark ? 0.30 : 0.20))
            .blur(radius: 6)
        }
        if reduceTransparency {
          pill.fill(Color(nsColor: .controlBackgroundColor))
        } else {
          pill.fill(.thinMaterial)
        }
        pill.fill(tab.tint.opacity(colorScheme == .dark ? 0.18 : 0.10))
        pill.fill(
          LinearGradient(
            colors: [Color.white.opacity(colorScheme == .dark ? 0.16 : 0.42), .clear],
            startPoint: .top,
            endPoint: .center
          )
        )
      }
      .allowsHitTesting(false)
      .matchedGeometryEffect(id: "sidebarActivePill", in: sidebarTabNS)
    } else if isHovered {
      pill.fill(Color.primary.opacity(0.06)).allowsHitTesting(false)
    }
  }

  private func sidebarRowRim(tab: SettingsTab, pill: RoundedRectangle) -> some View {
    let topAlpha: Double = contrast == .increased ? 0.80 : (colorScheme == .dark ? 0.48 : 0.82)
    let bottomAlpha: Double = colorScheme == .dark ? 0.10 : 0.24
    let grad = LinearGradient(
      colors: [Color.white.opacity(topAlpha), tab.tint.opacity(0.35), Color.white.opacity(bottomAlpha)],
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
    return pill
      .stroke(grad, lineWidth: 0.9)
      .allowsHitTesting(false)
  }

  private func badgeCount(for tab: SettingsTab) -> Int {
    switch tab {
    case .orbs: return hubSettings.orbs.count
    case .sources: return hub.detectedSources.count
    default: return 0
    }
  }

  private func settingRow<Control: View>(_ title: String, @ViewBuilder control: () -> Control) -> some View {
    HStack(spacing: 12) {
      Text(title)
        .font(.callout)
        .foregroundStyle(.primary)
      Spacer(minLength: 12)
      control()
    }
  }

  private var generalTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.06)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("外观")
          settingRow("外观模式") {
            MacGlassSegmentedControl(options: AppearanceMode.allCases, selection: $hubSettings.appearance, title: { $0.title }, accent: selectedTab.tint, compact: true)
              .frame(width: 230)
          }
          MacGlassDivider()
          settingRow("高斯模糊强度") {
            HStack(spacing: 10) {
              Slider(value: $hubSettings.blurStrength, in: 0.3...1.6, step: 0.05)
                .frame(width: 200)
              Text("\(Int((hubSettings.blurStrength * 100).rounded()))%")
                .font(.system(.callout, design: .monospaced))
                .frame(width: 46, alignment: .trailing)
            }
          }
          MacGlassDivider()
          settingRow("默认速度指标") {
            MacGlassSegmentedControl(options: OrbMetricKind.allCases, selection: $hubSettings.metric, title: { $0.title }, accent: selectedTab.tint, compact: true)
              .frame(width: 270)
          }
        }
      }

      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.05)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("红线与动效")
          settingRow("输出红线速度") {
            HStack(spacing: 10) {
              Slider(value: $hubSettings.outputRedline, in: 50...2000, step: 50)
                .frame(width: 200)
              Text("\(Int(hubSettings.outputRedline)) tok/s")
                .font(.system(.callout, design: .monospaced))
                .frame(width: 82, alignment: .trailing)
            }
          }
          MacGlassDivider()
          settingRow("总吞吐红线") {
            HStack(spacing: 10) {
              Slider(value: $hubSettings.totalRedline, in: 20_000...2_000_000, step: 20_000)
                .frame(width: 200)
              Text("\(SpeedNumberFormatter.formatTPS(hubSettings.totalRedline)) tok/s")
                .font(.system(.callout, design: .monospaced))
                .frame(width: 82, alignment: .trailing)
            }
          }
          MacGlassDivider()
          settingRow("特效强度") {
            MacGlassSegmentedControl(options: EffectsIntensity.allCases, selection: $hubSettings.effectsIntensity, title: { $0.title }, accent: selectedTab.tint, compact: true)
              .frame(width: 270)
          }
        }
      }

      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.05)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("速度称号主题与动画")
          settingRow("内置与自定义主题") {
            Picker("主题", selection: $hubSettings.selectedThemeID) {
              ForEach(SpeedTitleTheme.builtInThemes) { t in Text(t.name).tag(t.id) }
              ForEach(hubSettings.customThemes) { t in Text(t.name + "（自定义）").tag(t.id) }
            }
            .labelsHidden()
            .frame(width: 200)
          }
          MacGlassDivider()
          ThemeAnimationPreviewCard(
            theme: hubSettings.activeTheme,
            redline: hubSettings.outputRedline,
            intensity: hubSettings.effectsIntensity.multiplier
          )
          Text(hub.settings.activeTheme.levels.joined(separator: " → "))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private var trafficLightTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.06)) {
        VStack(alignment: .leading, spacing: 8) {
          MacSectionHeader("监控数据源")
          Text("红绿灯已自动接入仪表盘全部 \(AgentSource.allCases.count) 类 Agent 并共享实时测速引擎，无需手动指定目录。可在「数据来源」分页中按需启停各个来源。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("外观与窗口")
          Toggle("仅显示信号灯", isOn: $signalSettings.lightsOnly)
          MacGlassDivider()
          Toggle("显示会话标题", isOn: $signalSettings.showSessionTitle)
          MacGlassDivider()
          settingRow("灯组排列方向") {
            HStack(spacing: 2) {
              let dirBinding = Binding<OrientationOption>(
                get: { signalSettings.horizontal ? .horizontal : .vertical },
                set: { signalSettings.horizontal = ($0 == .horizontal) }
              )
              MacGlassSegmentedControl(options: OrientationOption.allCases, selection: dirBinding, title: { $0.title }, accent: selectedTab.tint, compact: true)
                .frame(width: 150)
            }
          }
          MacGlassDivider()
          Toggle("始终置顶", isOn: $signalSettings.pinned)
          MacGlassDivider()
          Toggle("显示在所有桌面", isOn: $signalSettings.allSpaces)
          MacGlassDivider()
          settingRow("容器缩放") {
            HStack(spacing: 10) {
              Slider(value: $signalSettings.scale, in: 0.5...5.0)
                .frame(width: 200)
              Text("\(Int(signalSettings.scale * 100))%")
                .font(.system(.callout, design: .monospaced))
                .frame(width: 48, alignment: .trailing)
            }
          }
        }
      }

      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("切灯提示音")
          Toggle("开启切灯提示音", isOn: $signalSettings.soundEnabled)
          MacGlassDivider()
          settingRow("音色") {
            HStack(spacing: 8) {
              Picker("音色", selection: $signalSettings.soundName) {
                ForEach(["Glass", "Ping", "Pop", "Tink", "Hero", "Submarine"], id: \.self) { Text($0).tag($0) }
              }
              .labelsHidden()
              .frame(width: 140)
              MacGlassActionButton(title: "试听", systemImage: "speaker.wave.2", role: .secondary, compact: true) {
                SignalAudio.shared.play(name: signalSettings.soundName, volume: signalSettings.soundVolume)
              }
            }
          }
          MacGlassDivider()
          settingRow("音量") {
            Slider(value: $signalSettings.soundVolume, in: 0...1)
              .frame(width: 220)
          }
        }
      }
    }
  }

  private enum OrientationOption: String, CaseIterable, Identifiable {
    case vertical, horizontal
    var id: String { rawValue }
    var title: String { self == .horizontal ? "横向" : "竖向" }
  }

  private var orbsTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.06)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("全局控制")
          Toggle("显示悬浮窗", isOn: Binding(
            get: { hub.areOrbsVisible },
            set: { desired in
              if desired != hub.areOrbsVisible { hub.onToggleOrbs?() }
            }
          ))
          HStack(spacing: 10) {
            MacGlassActionButton(title: "新建悬浮窗", systemImage: "plus", role: .prominent(selectedTab.tint), compact: true) {
              hub.addOrb()
            }
            if hubSettings.orbs.count > 1 {
              MacGlassActionButton(title: "只保留一个", role: .secondary, compact: true) {
                hubSettings.orbs = [hubSettings.orbs[0]]
              }
            }
          }
        }
      }

      ForEach(hubSettings.orbs.indices, id: \.self) { idx in
        MacCard(padding: 16, cornerRadius: 16) {
          VStack(alignment: .leading, spacing: 11) {
            MacSectionHeader("悬浮窗 #\(idx + 1)") {
              if hubSettings.orbs.count > 1 {
                MacGlassActionButton(title: "移除此悬浮窗", systemImage: "trash", role: .destructive, compact: true) {
                  hub.removeOrb(id: hubSettings.orbs[idx].id)
                }
              }
            }
            settingRow("名称") {
              TextField("名称", text: $hubSettings.orbs[idx].name)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
            }
            MacGlassDivider()
            settingRow("样式") {
              Picker("样式", selection: $hubSettings.orbs[idx].style) {
                ForEach(OrbStyleKind.allCases) { s in Text(s.title).tag(s) }
              }
              .labelsHidden()
              .frame(width: 180)
            }
            MacGlassDivider()
            settingRow("显示指标") {
              Picker("显示指标", selection: $hubSettings.orbs[idx].metric) {
                ForEach(OrbMetricKind.allCases) { m in Text(m.title).tag(m) }
              }
              .labelsHidden()
              .frame(width: 180)
            }
            MacGlassDivider()
            Toggle("始终置顶", isOn: $hubSettings.orbs[idx].pinned)
            Toggle("显示在所有桌面", isOn: $hubSettings.orbs[idx].allSpaces)
            Toggle("鼠标穿透", isOn: $hubSettings.orbs[idx].clickThrough)
            Toggle("显示玻璃名牌", isOn: $hubSettings.orbs[idx].showNameplate)
            Toggle("伴侣模式显示流量卡片", isOn: $hubSettings.orbs[idx].showTrafficChip)
          }
        }
      }
    }
  }

  private var menuBarTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.06)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("收起后菜单栏显示项")
          Toggle("显示输出速度（tok/s）", isOn: $hubSettings.menuBarShowSpeed)
          MacGlassDivider()
          Toggle("显示实时/今日费用", isOn: $hubSettings.menuBarShowCost)
          MacGlassDivider()
          Toggle("显示网络下载/上传速度", isOn: $hubSettings.menuBarShowTraffic)
          MacGlassDivider()
          Toggle("显示系统 CPU / 内存占用（≥90% 标红）", isOn: $hubSettings.menuBarShowSystem)
        }
      }
      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 6) {
          MacSectionHeader("交互说明")
          Text("左键点击菜单栏图标展开原生仪表盘 Popover；右键打开完整菜单（显示/收起红绿灯、悬浮窗、排行看板、用量历史、分享战绩、设置）。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private var filteredSources: [AgentSource] {
    let q = sourceSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else { return AgentSource.allCases }
    return AgentSource.allCases.filter {
      $0.displayName.lowercased().contains(q) || $0.rawValue.lowercased().contains(q)
    }
  }

  private var sourcesTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 12, cornerRadius: 14, tint: selectedTab.tint.opacity(0.06)) {
        HStack(spacing: 10) {
          HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
              .font(.caption)
              .foregroundStyle(.secondary)
            TextField("搜索数据来源…", text: $sourceSearch)
              .textFieldStyle(.plain)
            if !sourceSearch.isEmpty {
              Button { sourceSearch = "" } label: {
                Image(systemName: "xmark.circle.fill")
                  .font(.caption)
                  .foregroundStyle(.secondary)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, 10).padding(.vertical, 6)
          .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))

          Text("已检测 \(hub.detectedSources.count) / \(AgentSource.allCases.count)")
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: true, vertical: false)
          MacGlassActionButton(title: "立即重新扫描", systemImage: "arrow.clockwise", role: .secondary, compact: true) {
            hub.triggerScan()
          }
        }
      }

      MacCard(padding: 14, cornerRadius: 16) {
        VStack(spacing: 6) {
          ForEach(Array(filteredSources.enumerated()), id: \.element.id) { idx, source in
            let detected = hub.detectedSources.contains(source)
            HStack(spacing: 10) {
              Circle()
                .fill(source.accentColor)
                .frame(width: 8, height: 8)
                .shadow(color: detected ? source.accentColor.opacity(0.55) : .clear, radius: 3)
              Toggle(isOn: Binding(
                get: { hub.settings.enabledSources.contains(source.rawValue) },
                set: { on in
                  if on { hub.settings.enabledSources.insert(source.rawValue) }
                  else { hub.settings.enabledSources.remove(source.rawValue) }
                  hub.triggerScan()
                }
              )) {
                HStack(spacing: 6) {
                  Text(source.displayName)
                  if detected {
                    Text("已检测")
                      .font(.caption2.weight(.medium))
                      .padding(.horizontal, 6).padding(.vertical, 1)
                      .background(Capsule().fill(Color.green.opacity(0.16)))
                      .foregroundStyle(.green)
                  }
                }
              }
              Spacer()
              Toggle("包月不计费", isOn: Binding(
                get: { hub.settings.subscriptionExcludedSources.contains(source.rawValue) },
                set: { on in
                  if on { hub.settings.subscriptionExcludedSources.insert(source.rawValue) }
                  else { hub.settings.subscriptionExcludedSources.remove(source.rawValue) }
                }
              ))
              .toggleStyle(.checkbox)
              .font(.caption)
            }
            .padding(.horizontal, 6).padding(.vertical, 4)
            .macHoverRow(cornerRadius: 8)
            if idx < filteredSources.count - 1 {
              MacGlassDivider()
            }
          }
        }
      }
    }
  }

  private var costTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.06)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("联网与汇率")
          Toggle("允许联网（关闭后不请求汇率或开启局域网）", isOn: $hubSettings.networkEnabled)
          MacGlassDivider()
          settingRow("显示货币（38 种）") {
            HStack(spacing: 8) {
              Picker("货币", selection: $hubSettings.currencyCode) {
                ForEach(CurrencyCatalog.supported) { c in
                  Text("\(c.code) · \(c.name) (\(c.symbol))").tag(c.code)
                }
              }
              .labelsHidden()
              .frame(minWidth: 180, idealWidth: 220, maxWidth: 260)
              MacGlassActionButton(title: "同步汇率", systemImage: "arrow.triangle.2.circlepath", role: .secondary, compact: true) {
                hub.currency.syncIfNeeded(networkEnabled: hubSettings.networkEnabled, selectedCode: hubSettings.currencyCode, force: true)
              }
              .disabled(!hubSettings.networkEnabled)
            }
          }
        }
      }
      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 10) {
          MacSectionHeader("内置模型价格表")
          settingRow("价格表版本") {
            Text("v\(hub.pricing.tableVersion)").font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
          }
          MacGlassDivider()
          settingRow("已收录模型条目") {
            Text("\(hub.pricing.entries.count) 条").font(.system(.callout, design: .monospaced)).foregroundStyle(.secondary)
          }
          Text("涵盖 Claude Opus/Sonnet 5.6（含 Fast mode）、Gemini 4 Neon/Carbon/Hydrogen/Helium、MiniMax M4、GPT-5.x、DeepSeek、Qwen、GLM、Kimi、Grok。")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private var lanAndQuotaTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.06)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("局域网只读数据流")
          Toggle("开启局域网 HTTP JSON 服务（默认关闭）", isOn: $hubSettings.lanEnabled)
            .disabled(!hubSettings.networkEnabled)
          MacGlassDivider()
          settingRow("监听端口") {
            TextField("监听端口", value: $hubSettings.lanPort, format: .number)
              .textFieldStyle(.roundedBorder)
              .frame(width: 120)
          }
          MacGlassDivider()
          settingRow("访问码") {
            SecureField("留空表示局域网免密", text: $hubSettings.lanAccessKey)
              .textFieldStyle(.roundedBorder)
              .frame(width: 220)
          }
          MacGlassDivider()
          settingRow("运行状态") {
            Text(hub.lanServer.isRunning ? "运行中（端口 \(hub.lanServer.boundPort)）" : "未启动")
              .foregroundStyle(hub.lanServer.isRunning ? .green : .secondary)
          }
          Text("仅接受回环与 RFC1918 / Link-Local / ULA 地址，仅返回速度数字与 1 分钟曲线。")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 6) {
          MacSectionHeader("订阅额度估算")
          Text("Antigravity 已分离 Gemini 与 Claude/GPT 模型分组的 5h / 7d 窗口。本应用不读取 Claude OAuth 凭据，也不向 Anthropic 发送任何请求。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private var aboutTab: some View {
    VStack(spacing: 14) {
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.06)) {
        VStack(alignment: .leading, spacing: 10) {
          MacSectionHeader("关于")
          settingRow("应用名称") { Text("Agent Signal").foregroundStyle(.secondary) }
          MacGlassDivider()
          settingRow("版本") {
            Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "2.0.0")
              .font(.system(.callout, design: .monospaced))
              .foregroundStyle(.secondary)
          }
          MacGlassDivider()
          settingRow("数据目录") {
            Text("~/Library/Application Support/AgentSignal")
              .font(.system(.caption, design: .monospaced))
              .foregroundStyle(.secondary)
          }
          Text("独立原生 macOS 实现：完整保留原版多会话红绿灯悬浮窗，遵循 Apple HIG（系统材质、语义配色、完整键盘导航与无障碍适配）。")
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("数据与维护")
          HStack(spacing: 10) {
            MacGlassActionButton(title: "清空本地用量历史数据库…", systemImage: "trash", role: .destructive, compact: false) {
              showClearHistoryConfirm = true
            }
            MacGlassActionButton(title: "退出 Agent Signal", systemImage: "power", role: .destructive, compact: false) {
              NSApp.terminate(nil)
            }
          }
        }
      }
    }
  }
}

private struct ThemeAnimationPreviewCard: View {
  let theme: SpeedTitleTheme
  let redline: Double
  let intensity: Double

  @State private var previewLevel: Int = 6
  @State private var autoCycle: Bool = false
  @State private var cycleTimer: Timer? = nil

  private var spec: ThemeAnimationSpec {
    ThemeAnimationSpec.spec(themeID: theme.id, level: previewLevel)
  }

  private var simulatedHeat: Double {
    previewLevel == 0 ? 0.0 : Double(previewLevel) / 13.0
  }

  private var simulatedTPS: Double {
    if previewLevel == 0 { return 0 }
    return redline * TitleLadderTracker.thresholdMultipliers[min(13, previewLevel)]
  }

  private var accentColor: Color {
    HeatColorPalette.color(forHeat: simulatedHeat, overdrive: previewLevel >= 12 ? 0.5 : 0)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 16) {
        ZStack {
          ThemeStageAnimationView(
            themeID: theme.id,
            level: previewLevel,
            heat: simulatedHeat,
            overdrive: previewLevel >= 12 ? 0.6 : 0,
            accent: accentColor,
            intensity: max(0.8, intensity),
            animating: true
          )
          .frame(width: 94, height: 94)
          HeroSpeedometerBezelView(
            heat: simulatedHeat,
            overdrive: previewLevel >= 12 ? 0.6 : 0,
            accent: accentColor,
            animating: true,
            isActive: previewLevel > 0
          )
          .frame(width: 140, height: 140)
        }
        .frame(width: 140, height: 140)

        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 6) {
            Text(previewLevel == 0 ? "待机" : "Lv.\(previewLevel)")
              .font(.caption.weight(.bold).monospacedDigit())
              .foregroundStyle(.white)
              .padding(.horizontal, 7)
              .padding(.vertical, 2)
              .background(Capsule().fill(accentColor.opacity(0.85)))
              .fixedSize(horizontal: true, vertical: false)
            Text(theme.label(for: previewLevel))
              .font(.headline)
              .foregroundStyle(.primary)
              .fixedSize(horizontal: true, vertical: false)
          }
          Text("动画效果：\(spec.styleName)")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
          Text(previewLevel == 0 ? "模拟速度：0 tok/s" : "模拟速度：约 \(SpeedNumberFormatter.formatTPS(simulatedTPS)) tok/s · \(String(format: "节奏 %.1f Hz", spec.cadenceHz))")
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(.secondary)
          HStack(spacing: 10) {
            Slider(value: Binding(
              get: { Double(previewLevel) },
              set: { previewLevel = Int($0.rounded()) }
            ), in: 0...13, step: 1)
            MacGlassActionButton(
              title: autoCycle ? "停止轮播" : "自动轮播全档",
              systemImage: autoCycle ? "stop.fill" : "play.fill",
              role: autoCycle ? .prominent(accentColor) : .secondary,
              compact: true
            ) {
              autoCycle.toggle()
            }
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(0...13, id: \.self) { lv in
            let selected = lv == previewLevel
            Button {
              previewLevel = lv
            } label: {
              Text(lv == 0 ? "待机" : "Lv.\(lv)")
                .font(.caption2.weight(selected ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(selected ? .white : .secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background {
                  ZStack {
                    if selected {
                      Capsule().fill(accentColor.opacity(0.45)).blur(radius: 5)
                      Capsule().fill(accentColor.opacity(0.88))
                    } else {
                      Capsule().fill(.ultraThinMaterial)
                      Capsule().fill(Color.primary.opacity(0.05))
                    }
                  }
                  .allowsHitTesting(false)
                }
                .overlay(
                  Capsule().stroke(selected ? Color.white.opacity(0.55) : Color.white.opacity(0.16), lineWidth: 0.7)
                )
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
          }
        }
        .padding(.vertical, 2)
      }
    }
    .padding(.vertical, 4)
    .onChange(of: autoCycle) { active in
      cycleTimer?.invalidate()
      cycleTimer = nil
      guard active else { return }
      let t = Timer(timeInterval: 1.6, repeats: true) { _ in
        DispatchQueue.main.async {
          previewLevel = (previewLevel + 1) % 14
        }
      }
      cycleTimer = t
      RunLoop.main.add(t, forMode: .common)
    }
    .onDisappear {
      cycleTimer?.invalidate()
      cycleTimer = nil
      autoCycle = false
    }
  }
}
