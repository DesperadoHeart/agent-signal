import AppKit
import SwiftUI

struct SettingsWindowView: View {
  @ObservedObject var hub: HubCoordinator
  @ObservedObject var hubSettings: HubSettings
  @ObservedObject var signalSettings: WindowSettings
  @ObservedObject var characterStore: CharacterPackStore
  @ObservedObject var updater: AppUpdater
  @State private var selectedTab: SettingsTab = .general
  @State private var hoveredTab: SettingsTab? = nil
  @State private var sourceSearch: String = ""
  @State private var showClearHistoryConfirm = false
  @State private var showCustomThemeEditor = false
  @State private var editingCustomThemeName = ""
  @State private var editingCustomIdleLabel = "待机"
  @State private var editingCustomLevels: [String] = Array(repeating: "", count: 13)
  @State private var editingCustomThemeID: String? = nil
  @Namespace private var sidebarTabNS
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  init(hub: HubCoordinator, signalSettings: WindowSettings) {
    self.hub = hub
    self.hubSettings = hub.settings
    self.signalSettings = signalSettings
    self.characterStore = hub.characterStore
    self.updater = hub.updater
  }

  enum SettingsTab: String, CaseIterable, Identifiable {
    case general, effects, trafficLight, orbs, menuBar, sources, cost, lanAndQuota, about
    var id: String { rawValue }
    var title: String {
      switch self {
      case .general: return "通用"
      case .effects: return "特效"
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
      case .effects: return "sparkles"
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
      case .effects: return Color(hex: "#F472B6")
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
            case .effects: effectsTab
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
    .task {
      await updater.checkForUpdates(force: false, networkEnabled: hubSettings.networkEnabled)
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
            if tab == .about && updater.hasUpdate {
              Circle()
                .fill(Color.red)
                .frame(width: 7, height: 7)
                .shadow(color: Color.red.opacity(0.55), radius: 3)
            } else if count > 0 {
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
          Rectangle().fill(colorScheme == .dark ? Color.white.opacity(0.04) : Color.white.opacity(0.32))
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
          pill.fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.76))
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

      MacCard(padding: 16, cornerRadius: 16) {
        HStack(spacing: 12) {
          Image(systemName: "sparkles")
            .font(.title3)
            .foregroundStyle(SettingsTab.effects.tint)
          VStack(alignment: .leading, spacing: 2) {
            Text("特效、红线速度与称号主题已独立")
              .font(.callout.weight(.medium))
            Text("可在左侧「特效」页面调节强度、脉冲、破纪录庆祝、红线速度并一键预览特效。")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
          Spacer()
          MacGlassActionButton(title: "前往特效", systemImage: "arrow.right", role: .secondary, compact: true) {
            selectedTab = .effects
          }
        }
      }
    }
  }

  private var effectsTab: some View {
    let previewAccent = HeroSpeedometerBezelView.freshColor(
      forFrac: hub.activeHeat,
      dark: colorScheme == .dark,
      overdrive: hub.activeOverdrive
    )
    return VStack(spacing: 14) {
      // 1. Intensity, reduce-motion guard, pulses & peak celebrations
      MacCard(padding: 16, cornerRadius: 16, tint: selectedTab.tint.opacity(0.07)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("特效强度")
          settingRow("强度等级") {
            MacGlassSegmentedControl(
              options: EffectsIntensity.allCases,
              selection: $hubSettings.effectsIntensity,
              title: { $0.title },
              accent: selectedTab.tint,
              compact: true
            )
            .frame(width: 276)
          }
          Text(hubSettings.effectsIntensity.descriptionText)
            .font(.caption)
            .foregroundStyle(.secondary)

          if reduceMotion {
            HStack(spacing: 8) {
              Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
              Text("系统已开启“减弱动态效果”，特效最高为柔和。")
                .font(.caption)
                .foregroundStyle(.primary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.12)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.orange.opacity(0.35), lineWidth: 0.7))
          }

          MacGlassDivider()
          Toggle(isOn: $hubSettings.effectsPulsesEnabled) {
            VStack(alignment: .leading, spacing: 1.5) {
              Text("回应完成脉冲")
              Text("每次模型完成响应时，仪表盘与悬浮窗向外扩散一道光环脉冲。")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
          MacGlassDivider()
          Toggle(isOn: $hubSettings.effectsPeaksEnabled) {
            VStack(alignment: .leading, spacing: 1.5) {
              Text("破纪录庆祝")
              Text("刷新当日峰值速度时，触发金色庆祝光晕与新纪录提示。")
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }
        }
      }

      // 2. Full live effects preview card (sweeps Settings stage + Dashboard + Orbs simultaneously!)
      MacCard(padding: 16, cornerRadius: 16, tint: previewAccent.opacity(0.08)) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("预览特效") {
            HStack(spacing: 8) {
              MacGlassActionButton(
                title: "触发脉冲",
                systemImage: "dot.radiowaves.left.and.right",
                role: .secondary,
                compact: true
              ) {
                hub.triggerResponsePulse()
              }
              .disabled(hubSettings.effectsIntensity == .off || !hubSettings.effectsPulsesEnabled)

              MacGlassActionButton(
                title: "模拟破纪录",
                systemImage: "crown",
                role: .secondary,
                compact: true
              ) {
                hub.triggerPeakCelebration()
              }
              .disabled(hubSettings.effectsIntensity == .off || !hubSettings.effectsPeaksEnabled)

              MacGlassActionButton(
                title: hub.isPreviewingEffects ? "预览中…" : "预览特效",
                systemImage: hub.isPreviewingEffects ? "stop.fill" : "play.fill",
                role: hub.isPreviewingEffects ? .destructive : .prominent(selectedTab.tint),
                compact: true
              ) {
                if hub.isPreviewingEffects {
                  hub.stopEffectsPreview()
                } else {
                  hub.startEffectsPreview()
                }
              }
              .disabled(hubSettings.effectsIntensity == .off)
            }
          }

          HStack(spacing: 16) {
            ZStack {
              if hub.pulseFlash && hubSettings.effectsPulsesEnabled {
                Circle()
                  .stroke(previewAccent.opacity(0.75), lineWidth: 2.2)
                  .frame(width: 112, height: 112)
                  .allowsHitTesting(false)
              }
              if hub.recordFlash && hubSettings.effectsPeaksEnabled {
                Circle()
                  .stroke(Color(red: 1.0, green: 0.82, blue: 0.30).opacity(0.92), lineWidth: 2.8)
                  .frame(width: 118, height: 118)
                  .shadow(color: Color(red: 1.0, green: 0.78, blue: 0.25).opacity(0.75), radius: 10)
                  .allowsHitTesting(false)
              }
              ThemeStageAnimationView(
                themeID: hubSettings.selectedThemeID,
                level: hub.activeTitleLevel,
                heat: hub.activeHeat,
                overdrive: hub.activeOverdrive,
                accent: previewAccent,
                intensity: hub.effectiveEffectsMultiplier(reduceMotion: reduceMotion),
                animating: !reduceMotion && hubSettings.effectsIntensity != .off
              )
              .frame(width: 78, height: 78)
              HeroSpeedometerBezelView(
                heat: hub.activeHeat,
                overdrive: hub.activeOverdrive,
                accent: previewAccent,
                animating: !reduceMotion && hubSettings.effectsIntensity != .off,
                isActive: hub.activeAgentCount > 0 || hub.isPreviewingEffects
              )
              .frame(width: 116, height: 116)
            }
            .frame(width: 124, height: 124)

            VStack(alignment: .leading, spacing: 6) {
              HStack(spacing: 8) {
                Text("\(SpeedNumberFormatter.formatTPS(hub.isPreviewingEffects ? hub.previewOutputTPS : hub.outputTPS)) tok/s")
                  .font(.system(.title2, design: .rounded).weight(.bold))
                  .monospacedDigit()
                  .foregroundStyle(previewAccent)
                Text(hub.activeTier.label)
                  .font(.caption.weight(.semibold))
                  .padding(.horizontal, 7).padding(.vertical, 2)
                  .background(Capsule().fill(previewAccent.opacity(0.16)))
                  .foregroundStyle(previewAccent)
                if hub.recordFlash && hubSettings.effectsPeaksEnabled {
                  Label("新纪录", systemImage: "crown.fill")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(Color(red: 1.0, green: 0.80, blue: 0.24).opacity(0.24)))
                    .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.08))
                }
              }
              Text("称号：\(hub.currentTitleText)（Lv.\(hub.activeTitleLevel)）")
                .font(.callout)
                .foregroundStyle(.secondary)
              Text("点击“预览特效”会同步在当前预览区、仪表盘与所有打开的悬浮窗上演练待机 → 巡航 → 加速 → 狂飙 → 极限 → 脉冲与破纪录全过程。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
              if hub.isPreviewingEffects {
                ProgressView(value: hub.previewProgress)
                  .tint(previewAccent)
              }
            }
            Spacer(minLength: 0)
          }
        }
      }

      // 3. Redline speeds & live 5-tier threshold breakdown
      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("红线速度")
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
          Text("达到红线时特效全开；速度称号会随红线等比例调整。")
            .font(.caption)
            .foregroundStyle(.secondary)
          HStack(spacing: 8) {
            ForEach(EffectTier.allCases, id: \.rawValue) { tier in
              let th = tier.threshold(redline: hubSettings.outputRedline)
              let active = hub.activeTier == tier
              VStack(spacing: 2) {
                Text(tier.label)
                  .font(.caption2.weight(active ? .bold : .medium))
                  .foregroundStyle(active ? selectedTab.tint : .primary)
                Text(tier == .idle ? "0" : "\(SpeedNumberFormatter.formatTPS(th))")
                  .font(.system(size: 10, design: .monospaced))
                  .foregroundStyle(.secondary)
              }
              .frame(maxWidth: .infinity)
              .padding(.vertical, 6)
              .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                  .fill(active ? selectedTab.tint.opacity(0.14) : Color.primary.opacity(0.04))
              )
              .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                  .stroke(active ? selectedTab.tint.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: 0.7)
              )
            }
          }
        }
      }

      // 4. Title themes & custom theme creator/editor
      MacCard(padding: 16, cornerRadius: 16) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("速度称号主题与动画") {
            HStack(spacing: 8) {
              MacGlassActionButton(title: "新建自定义主题", systemImage: "plus", role: .secondary, compact: true) {
                editingCustomThemeID = nil
                editingCustomThemeName = "我的主题"
                editingCustomIdleLabel = hubSettings.activeTheme.idleLabel
                editingCustomLevels = hubSettings.activeTheme.levels.count == 13
                  ? hubSettings.activeTheme.levels
                  : Array(repeating: "", count: 13)
                showCustomThemeEditor = true
              }
              if !hubSettings.activeTheme.isBuiltIn {
                MacGlassActionButton(title: "编辑", systemImage: "pencil", role: .secondary, compact: true) {
                  editingCustomThemeID = hubSettings.activeTheme.id
                  editingCustomThemeName = hubSettings.activeTheme.name
                  editingCustomIdleLabel = hubSettings.activeTheme.idleLabel
                  editingCustomLevels = hubSettings.activeTheme.levels.count == 13
                    ? hubSettings.activeTheme.levels
                    : (hubSettings.activeTheme.levels + Array(repeating: "", count: max(0, 13 - hubSettings.activeTheme.levels.count)))
                  showCustomThemeEditor = true
                }
                MacGlassActionButton(title: "删除", systemImage: "trash", role: .destructive, compact: true) {
                  let idToRemove = hubSettings.activeTheme.id
                  hubSettings.customThemes.removeAll { $0.id == idToRemove }
                  hubSettings.selectedThemeID = "vehicles"
                }
              }
            }
          }
          settingRow("当前主题") {
            Picker("主题", selection: $hubSettings.selectedThemeID) {
              ForEach(SpeedTitleTheme.builtInThemes) { t in Text(t.name).tag(t.id) }
              ForEach(hubSettings.customThemes) { t in Text(t.name + "（自定义）").tag(t.id) }
            }
            .labelsHidden()
            .frame(width: 220)
          }
          Text("悬浮窗、面板和屏幕阅读器都会使用这个主题的速度称号。")
            .font(.caption)
            .foregroundStyle(.secondary)
          MacGlassDivider()
          ThemeAnimationPreviewCard(
            theme: hubSettings.activeTheme,
            redline: hubSettings.outputRedline,
            intensity: hub.effectiveEffectsMultiplier(reduceMotion: reduceMotion)
          )
          Text(hubSettings.activeTheme.levels.joined(separator: " → "))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

          if showCustomThemeEditor {
            customThemeEditorPanel
          }
        }
      }
    }
  }

  private var customThemeEditorPanel: some View {
    VStack(alignment: .leading, spacing: 10) {
      MacGlassDivider()
      Text(editingCustomThemeID == nil ? "新建自定义称号主题" : "编辑自定义称号主题")
        .font(.callout.weight(.semibold))
      HStack(spacing: 10) {
        TextField("主题名称", text: $editingCustomThemeName)
          .textFieldStyle(.roundedBorder)
        TextField("待机称号", text: $editingCustomIdleLabel)
          .textFieldStyle(.roundedBorder)
          .frame(width: 140)
      }
      LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
        ForEach(0..<13, id: \.self) { i in
          HStack(spacing: 4) {
            Text("L\(i + 1)")
              .font(.caption2.monospacedDigit())
              .foregroundStyle(.secondary)
              .frame(width: 22, alignment: .trailing)
            TextField("档位 \(i + 1)", text: Binding(
              get: { i < editingCustomLevels.count ? editingCustomLevels[i] : "" },
              set: { if i < editingCustomLevels.count { editingCustomLevels[i] = $0 } }
            ))
            .textFieldStyle(.roundedBorder)
            .font(.caption)
          }
        }
      }
      HStack {
        Spacer()
        MacGlassActionButton(title: "取消", role: .secondary, compact: true) {
          showCustomThemeEditor = false
        }
        MacGlassActionButton(title: "保存主题", systemImage: "checkmark", role: .prominent(selectedTab.tint), compact: true) {
          let trimmedName = editingCustomThemeName.trimmingCharacters(in: .whitespacesAndNewlines)
          let name = trimmedName.isEmpty ? "自定义主题" : trimmedName
          let idle = editingCustomIdleLabel.trimmingCharacters(in: .whitespacesAndNewlines)
          let safeLevels = editingCustomLevels.enumerated().map { idx, val in
            let t = val.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? "Lv.\(idx + 1)" : t
          }
          if let editID = editingCustomThemeID,
             let idx = hubSettings.customThemes.firstIndex(where: { $0.id == editID }) {
            hubSettings.customThemes[idx] = SpeedTitleTheme(
              id: editID,
              name: name,
              idleLabel: idle.isEmpty ? "待机" : idle,
              levels: safeLevels,
              isBuiltIn: false
            )
            hubSettings.selectedThemeID = editID
          } else {
            let newID = "custom-\(UUID().uuidString.prefix(8))"
            hubSettings.customThemes.append(SpeedTitleTheme(
              id: newID,
              name: name,
              idleLabel: idle.isEmpty ? "待机" : idle,
              levels: safeLevels,
              isBuiltIn: false
            ))
            hubSettings.selectedThemeID = newID
          }
          showCustomThemeEditor = false
        }
      }
    }
    .padding(12)
    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selectedTab.tint.opacity(0.28), lineWidth: 0.8))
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
            orbLivePreviewBanner(for: hubSettings.orbs[idx])
            MacGlassDivider()
            VStack(alignment: .leading, spacing: 8) {
              HStack {
                Text("样式")
                  .font(.callout)
                  .foregroundStyle(.primary)
                Spacer()
                Text(hubSettings.orbs[idx].style.title)
                  .font(.caption.weight(.medium))
                  .foregroundStyle(selectedTab.tint)
              }
              orbStyleGallery(for: idx)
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
            settingRow("悬浮窗大小") {
              VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 10) {
                  Slider(
                    value: Binding(
                      get: { hubSettings.orbs[idx].clampedSize },
                      set: { hubSettings.orbs[idx].size = $0 }
                    ),
                    in: OrbConfig.minSize...OrbConfig.maxSize,
                    step: 4
                  )
                  .frame(width: 170)
                  Text("\(Int(hubSettings.orbs[idx].clampedSize.rounded())) px")
                    .font(.system(.callout, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .frame(width: 56, alignment: .trailing)
                }
                HStack(spacing: 6) {
                  ForEach(OrbConfig.sizePresets, id: \.value) { preset in
                    let isSelected = abs(hubSettings.orbs[idx].clampedSize - preset.value) < 2
                    Button {
                      hubSettings.orbs[idx].size = preset.value
                    } label: {
                      Text(preset.title)
                        .font(.caption2.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? selectedTab.tint : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                          Capsule()
                            .fill(isSelected ? selectedTab.tint.opacity(0.16) : Color.primary.opacity(0.06))
                        )
                        .overlay(
                          Capsule()
                            .stroke(isSelected ? selectedTab.tint.opacity(0.45) : Color.primary.opacity(0.10), lineWidth: 0.7)
                        )
                    }
                    .buttonStyle(.plain)
                  }
                }
              }
            }
            MacGlassDivider()
            Toggle("始终置顶", isOn: $hubSettings.orbs[idx].pinned)
            Toggle("显示在所有桌面", isOn: $hubSettings.orbs[idx].allSpaces)
            Toggle("鼠标穿透", isOn: $hubSettings.orbs[idx].clickThrough)
            Toggle("显示玻璃名牌", isOn: $hubSettings.orbs[idx].showNameplate)
            Toggle("伴侣模式显示流量卡片", isOn: $hubSettings.orbs[idx].showTrafficChip)
            if hubSettings.orbs[idx].style == .character {
              MacGlassDivider()
              settingRow("绑定伴侣角色") {
                Picker("伴侣角色", selection: Binding(
                  get: { hubSettings.orbs[idx].pinnedCharacterID ?? "" },
                  set: { hubSettings.orbs[idx].pinnedCharacterID = $0.isEmpty ? nil : $0 }
                )) {
                  Text("自动（跟随最快模型）").tag("")
                  ForEach(characterStore.installedList) { pack in
                    Text(pack.manifest.displayName).tag(pack.id)
                  }
                }
                .labelsHidden()
                .frame(width: 200)
              }
            }
          }
        }
      }

      companionCharactersCard
    }
  }

  private var previewCharacterImage: NSImage? {
    if let first = hub.settings.orbs.first(where: { $0.style == .character }),
       let pack = hub.orbCharacterPack(orb: first),
       let img = characterStore.previewImages[pack.id] {
      return img
    }
    if let claude = characterStore.previewImages["claude"] { return claude }
    return characterStore.installedList.first.flatMap { characterStore.previewImages[$0.id] }
  }

  private var companionCharactersCard: some View {
    MacCard(padding: 16, cornerRadius: 16, tint: Color(hex: "#D97757").opacity(0.06)) {
      VStack(alignment: .leading, spacing: 12) {
        MacSectionHeader("伴侣角色（AI 娘）") {
          HStack(spacing: 8) {
            if characterStore.isAutoDownloading {
              MacGlassActionButton(title: "停止下载", systemImage: "stop.circle", role: .destructive, compact: true) {
                characterStore.stopAutoDownload()
              }
            }
            MacGlassActionButton(
              title: characterStore.isFetchingCatalog ? "刷新中…" : "刷新目录",
              systemImage: "arrow.clockwise",
              role: .secondary,
              compact: true
            ) {
              Task { await characterStore.refreshCatalog(force: true, networkEnabled: hubSettings.networkEnabled) }
            }
          }
        }

        Toggle("切换到伴侣模式时自动下载角色包（仅联网开启时）", isOn: $hubSettings.autoDownloadCharacters)

        Text("角色插画来自 ZipZipPipe / 上善无形（genderswapai.com AI 拟人合集），应用本体不内置图片，下载时校验文件大小与 SHA-256。")
          .font(.caption)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)

        if let status = characterStore.autoStatus {
          HStack(spacing: 6) {
            ProgressView().controlSize(.small)
            Text(status).font(.caption).foregroundStyle(.secondary)
          }
        }
        if let err = characterStore.catalogError {
          Text(err).font(.caption).foregroundStyle(.red)
        }

        if characterStore.catalog.isEmpty && !characterStore.isFetchingCatalog {
          HStack {
            Text("尚未拉取角色目录")
              .font(.callout)
              .foregroundStyle(.secondary)
            Spacer()
            MacGlassActionButton(title: "拉取 17 位 AI 娘目录", systemImage: "icloud.and.arrow.down", role: .prominent(Color(hex: "#D97757")), compact: true) {
              Task { await characterStore.refreshCatalog(force: true, networkEnabled: hubSettings.networkEnabled) }
            }
          }
        } else {
          LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
            spacing: 10
          ) {
            ForEach(characterStore.catalog) { entry in
              companionEntryTile(entry)
            }
          }
        }
      }
    }
    .onAppear {
      Task {
        await characterStore.refreshCatalog(force: false, networkEnabled: hubSettings.networkEnabled)
      }
    }
  }

  private func companionEntryTile(_ entry: CharacterCatalogEntry) -> some View {
    let st = characterStore.state(for: entry.id)
    let thumb = characterStore.previewImages[entry.id]
    return HStack(spacing: 10) {
      ZStack {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
          .fill(entry.accentColor.opacity(0.12))
        if let img = thumb {
          Image(nsImage: img)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .padding(3)
        } else {
          Image(systemName: "person.fill")
            .foregroundStyle(entry.accentColor.opacity(0.75))
        }
      }
      .frame(width: 48, height: 60)

      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 5) {
          Circle().fill(entry.accentColor).frame(width: 7, height: 7)
          Text(entry.displayName)
            .font(.callout.weight(.semibold))
            .lineLimit(1)
        }
        Text(CharacterPackConstants.formatBytes(entry.size))
          .font(.caption2.monospacedDigit())
          .foregroundStyle(.secondary)
        if let artist = entry.artist {
          if let rawURL = artist.url, let url = URL(string: rawURL) {
            Link(artist.name, destination: url)
              .font(.caption2)
              .lineLimit(1)
          } else {
            Text(artist.name)
              .font(.caption2)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }
        companionActionRow(entry: entry, state: st)
      }
      Spacer(minLength: 0)
    }
    .padding(9)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(Color.primary.opacity(0.04))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .stroke(entry.accentColor.opacity(st == .installed ? 0.45 : 0.14), lineWidth: 0.9)
    )
    .onAppear {
      characterStore.loadPreviewIfNeeded(for: entry, networkEnabled: hubSettings.networkEnabled)
    }
  }

  @ViewBuilder private func companionActionRow(entry: CharacterCatalogEntry, state: CharacterDownloadState) -> some View {
    switch state {
    case .idle:
      MacGlassActionButton(title: "下载", systemImage: "arrow.down.circle", role: .prominent(entry.accentColor), compact: true) {
        characterStore.download(entry: entry, networkEnabled: hubSettings.networkEnabled)
      }
    case .queued:
      HStack(spacing: 6) {
        Text("排队中").font(.caption2).foregroundStyle(.secondary)
        Button("取消") { characterStore.cancelDownload(id: entry.id) }
          .buttonStyle(.link).font(.caption2)
      }
    case .downloading(let progress):
      HStack(spacing: 6) {
        ProgressView(value: progress).frame(width: 72)
        Text("\(Int(progress * 100))%").font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
        Button("取消") { characterStore.cancelDownload(id: entry.id) }
          .buttonStyle(.link).font(.caption2)
      }
    case .verifying:
      Text("校验 SHA-256…").font(.caption2).foregroundStyle(.secondary)
    case .installing:
      Text("安装中…").font(.caption2).foregroundStyle(.secondary)
    case .installed:
      HStack(spacing: 8) {
        Label("已安装", systemImage: "checkmark.circle.fill")
          .font(.caption2.weight(.medium))
          .foregroundStyle(.green)
        Button("删除") { characterStore.remove(id: entry.id) }
          .buttonStyle(.link).font(.caption2).foregroundStyle(.red)
      }
    case .updateAvailable:
      HStack(spacing: 8) {
        MacGlassActionButton(title: "更新", systemImage: "arrow.triangle.2.circlepath", role: .prominent(entry.accentColor), compact: true) {
          characterStore.download(entry: entry, networkEnabled: hubSettings.networkEnabled)
        }
        Button("删除") { characterStore.remove(id: entry.id) }
          .buttonStyle(.link).font(.caption2).foregroundStyle(.red)
      }
    case .failed(let msg):
      VStack(alignment: .leading, spacing: 2) {
        Text(msg).font(.caption2).foregroundStyle(.red).lineLimit(1)
        MacGlassActionButton(title: "重试", systemImage: "arrow.clockwise", role: .secondary, compact: true) {
          characterStore.download(entry: entry, networkEnabled: hubSettings.networkEnabled)
        }
      }
    }
  }

  private func orbLivePreviewBanner(for cfg: OrbConfig) -> some View {
    let previewScale = (cfg.clampedSize - OrbConfig.minSize) / (OrbConfig.maxSize - OrbConfig.minSize)
    let stageOrbDim: CGFloat = cfg.style == .character
      ? CGFloat(66 + previewScale * 26)
      : CGFloat(56 + previewScale * 44)
    return VStack(spacing: 6) {
      HStack {
        Label("效果预览", systemImage: "sparkles")
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
        Spacer()
        Text("\(cfg.style.title) · \(Int(cfg.clampedSize.rounded())) px · \(cfg.metric.title)")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(.secondary)
      }
      ZStack {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(
            LinearGradient(
              colors: [selectedTab.tint.opacity(0.10), Color.primary.opacity(0.03)],
              startPoint: .topLeading,
              endPoint: .bottomTrailing
            )
          )
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(Color.primary.opacity(0.08), lineWidth: 0.7)
        OrbStylePreviewView(
          style: cfg.style,
          metric: cfg.metric,
          name: cfg.name,
          showNameplate: cfg.showNameplate,
          showTrafficChip: cfg.showTrafficChip,
          themeID: hubSettings.selectedThemeID,
          level: max(2, hub.titleLevel),
          titleText: hub.currentTitleText,
          heat: 0.64,
          overdrive: 0,
          intensity: hubSettings.effectsIntensity.multiplier,
          animating: hubSettings.effectsIntensity != .off,
          staticPhase: nil,
          previewSize: stageOrbDim,
          compactCharacter: false,
          characterPreviewImage: previewCharacterImage
        )
        .padding(.vertical, 12)
        .animation(.easeOut(duration: 0.16), value: cfg.clampedSize)
        .animation(.easeInOut(duration: 0.2), value: cfg.style)
      }
      .frame(maxWidth: .infinity)
      .frame(height: 148)
      Text(cfg.style.descriptionText)
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  private func orbStyleGallery(for idx: Int) -> some View {
    let columns = [
      GridItem(.flexible(), spacing: 10),
      GridItem(.flexible(), spacing: 10),
      GridItem(.flexible(), spacing: 10)
    ]
    let cfg = hubSettings.orbs[idx]
    return LazyVGrid(columns: columns, spacing: 10) {
      ForEach(OrbStyleKind.allCases) { style in
        let isSelected = cfg.style == style
        Button {
          hubSettings.orbs[idx].style = style
        } label: {
          VStack(spacing: 6) {
            ZStack {
              OrbStylePreviewView(
                style: style,
                metric: cfg.metric,
                name: cfg.name,
                showNameplate: false,
                showTrafficChip: cfg.showTrafficChip,
                themeID: hubSettings.selectedThemeID,
                level: max(2, hub.titleLevel),
                titleText: hub.currentTitleText,
                heat: 0.62,
                overdrive: 0,
                intensity: hubSettings.effectsIntensity.multiplier,
                animating: false,
                staticPhase: 0.35,
                previewSize: style == .character ? 56 : 64,
                compactCharacter: true,
                characterPreviewImage: previewCharacterImage
              )
            }
            .frame(maxWidth: .infinity)
            .frame(height: 74)

            HStack(spacing: 4) {
              if isSelected {
                Image(systemName: "checkmark.circle.fill")
                  .font(.caption2)
                  .foregroundStyle(selectedTab.tint)
              }
              Text(style.title)
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? .primary : .secondary)
                .lineLimit(1)
            }
            Text(style.descriptionText)
              .font(.system(size: 10))
              .foregroundStyle(.secondary)
              .multilineTextAlignment(.center)
              .lineSpacing(1.5)
              .frame(maxWidth: .infinity, minHeight: 28, alignment: .top)
              .fixedSize(horizontal: false, vertical: true)
          }
          .padding(.horizontal, 8)
          .padding(.vertical, 8)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .background(orbStyleTileBackground(selected: isSelected))
          .overlay(orbStyleTileRim(selected: isSelected))
        }
        .buttonStyle(.plain)
        .help(style.descriptionText)
      }
    }
  }

  private func orbStyleTileBackground(selected: Bool) -> some View {
    RoundedRectangle(cornerRadius: 12, style: .continuous)
      .fill(selected ? selectedTab.tint.opacity(0.14) : Color.primary.opacity(0.04))
  }

  private func orbStyleTileRim(selected: Bool) -> some View {
    RoundedRectangle(cornerRadius: 12, style: .continuous)
      .stroke(selected ? selectedTab.tint.opacity(0.65) : Color.primary.opacity(0.09), lineWidth: selected ? 1.3 : 0.7)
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
          settingRow("项目版本号") {
            HStack(spacing: 8) {
              Text("v\(updater.currentVersion)")
                .font(.system(.callout, design: .monospaced).weight(.semibold))
                .foregroundStyle(.primary)
              Text("build \(updater.currentBuild)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
              if updater.hasUpdate, let rel = updater.availableRelease {
                HStack(spacing: 4) {
                  Circle().fill(Color.red).frame(width: 7, height: 7)
                  Text("新版本 v\(rel.version)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.red)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.red.opacity(0.12)))
              }
            }
          }
          MacGlassDivider()
          settingRow("GitHub 仓库") {
            HStack(spacing: 10) {
              Link("DesperadoHeart/agent-signal", destination: AppUpdateConstants.repoURL)
                .font(.callout)
              Link("Releases", destination: AppUpdateConstants.releasesURL)
                .font(.caption)
            }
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

      MacCard(padding: 16, cornerRadius: 16, tint: updater.hasUpdate ? Color.red.opacity(0.06) : Color.clear) {
        VStack(alignment: .leading, spacing: 12) {
          MacSectionHeader("版本更新") {
            MacGlassActionButton(
              title: updater.status == .checking ? "检查中…" : "检查更新",
              systemImage: "arrow.triangle.2.circlepath",
              role: .secondary,
              compact: true
            ) {
              Task { await updater.checkForUpdates(force: true, networkEnabled: hubSettings.networkEnabled) }
            }
            .disabled(updater.status == .checking || !hubSettings.networkEnabled)
          }
          updateStatusContent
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
    .onAppear {
      Task { await updater.checkForUpdates(force: false, networkEnabled: hubSettings.networkEnabled) }
    }
  }

  @ViewBuilder private var updateStatusContent: some View {
    switch updater.status {
    case .idle:
      Text("点击“检查更新”从 GitHub Releases 获取最新版本。")
        .font(.callout)
        .foregroundStyle(.secondary)
    case .checking:
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("正在检查 GitHub 最新版本…")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    case .upToDate(let date):
      HStack(spacing: 8) {
        Image(systemName: "checkmark.circle.fill")
          .foregroundStyle(.green)
        Text("当前已是最新版本 v\(updater.currentVersion)")
          .font(.callout)
        Spacer()
        Text("检查于 \(date.formatted(date: .omitted, time: .shortened))")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    case .updateAvailable(let info):
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          Circle().fill(Color.red).frame(width: 8, height: 8)
          Text("发现新版本 \(info.tagName)")
            .font(.callout.weight(.semibold))
          if let size = info.assetSize, size > 0 {
            Text(CharacterPackConstants.formatBytes(size))
              .font(.caption.monospacedDigit())
              .foregroundStyle(.secondary)
          }
          Spacer()
          Link("查看说明", destination: info.htmlURL)
            .font(.caption)
        }
        if !info.body.isEmpty {
          ScrollView(.vertical, showsIndicators: true) {
            Text(info.body)
              .font(.caption)
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .frame(maxHeight: 90)
          .padding(8)
          .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.04)))
        }
        HStack(spacing: 10) {
          MacGlassActionButton(
            title: "一键更新至 v\(info.version)",
            systemImage: "arrow.down.circle.fill",
            role: .prominent(Color(hex: "#10B981")),
            compact: false
          ) {
            updater.installUpdate(info, networkEnabled: hubSettings.networkEnabled)
          }
          Text("更新将自动下载、校验 SHA-256、替换应用并重启。")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
    case .downloading(let progress, let info):
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("正在下载 v\(info.version)…")
            .font(.callout.weight(.medium))
          Spacer()
          Text("\(Int(progress * 100))%")
            .font(.callout.monospacedDigit())
            .foregroundStyle(.secondary)
          Button("取消") { updater.cancelDownload() }
            .buttonStyle(.link)
            .font(.caption)
        }
        ProgressView(value: progress)
      }
    case .verifying(let info):
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("正在校验 v\(info.version) 安装包与 SHA-256…")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    case .installing(let info):
      HStack(spacing: 8) {
        ProgressView().controlSize(.small)
        Text("正在安装 v\(info.version) 并准备自动重启…")
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    case .failed(let msg):
      HStack(spacing: 8) {
        Image(systemName: "exclamationmark.triangle.fill")
          .foregroundStyle(.orange)
        Text(msg)
          .font(.callout)
          .foregroundStyle(.red)
          .fixedSize(horizontal: false, vertical: true)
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
