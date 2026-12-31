import AppKit
import SwiftUI
import Combine

@MainActor final class OrbWindowManager {
  private let hub: HubCoordinator
  private var panels: [UUID: NSPanel] = [:]
  private var visible: Bool = false

  init(hub: HubCoordinator) {
    self.hub = hub
  }

  func setVisible(_ show: Bool) {
    visible = show
    syncWindows()
  }

  func syncWindows() {
    let configs = hub.settings.orbs
    let activeIDs = Set(configs.map(\.id))
    for (id, panel) in panels where !activeIDs.contains(id) {
      panel.orderOut(nil)
      panels.removeValue(forKey: id)
    }
    guard visible else {
      for p in panels.values { p.orderOut(nil) }
      return
    }
    for cfg in configs {
      if let panel = panels[cfg.id] {
        apply(config: cfg, to: panel)
        if !panel.isVisible { panel.orderFrontRegardless() }
      } else {
        let panel = makePanel(for: cfg)
        panels[cfg.id] = panel
        panel.orderFrontRegardless()
      }
    }
  }

  private func panelSize(for cfg: OrbConfig) -> NSSize {
    let s = cfg.clampedSize
    if cfg.style == .character {
      return NSSize(width: s * 2.45 + 32, height: s * 1.35 + 28)
    }
    return NSSize(width: s + 78, height: s + (cfg.showNameplate ? 100 : 78))
  }

  private func makePanel(for cfg: OrbConfig) -> NSPanel {
    let size = panelSize(for: cfg)
    let x = cfg.originX ?? Double((NSScreen.main?.visibleFrame.maxX ?? 1200) - size.width - 40)
    let y = cfg.originY ?? Double((NSScreen.main?.visibleFrame.maxY ?? 800) - size.height - 80)
    let panel = OrbDraggablePanel(
      contentRect: NSRect(x: x, y: y, width: size.width, height: size.height),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.onMoved = { [weak self, id = cfg.id] origin in
      self?.persistOrigin(id: id, origin: origin, panel: panel)
    }
    panel.onContextMenu = { [weak self, id = cfg.id] event, targetPanel in
      self?.showContextMenu(for: id, event: event, in: targetPanel)
    }
    let hosting = NSHostingView(rootView: OrbHostView(hub: hub, orbID: cfg.id))
    hosting.sizingOptions = []
    panel.contentView = hosting
    apply(config: cfg, to: panel)
    return panel
  }

  private func apply(config cfg: OrbConfig, to panel: NSPanel) {
    panel.level = cfg.pinned ? .floating : .normal
    panel.collectionBehavior = cfg.allSpaces ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.moveToActiveSpace]
    panel.ignoresMouseEvents = cfg.clickThrough
    switch hub.settings.appearance {
    case .dark: panel.appearance = NSAppearance(named: .darkAqua)
    case .light: panel.appearance = NSAppearance(named: .aqua)
    case .auto: panel.appearance = nil
    }
    let size = panelSize(for: cfg)
    if abs(panel.frame.width - size.width) > 1 || abs(panel.frame.height - size.height) > 1 {
      var frame = panel.frame
      let midX = frame.midX
      let midY = frame.midY
      frame.size = size
      frame.origin.x = midX - size.width / 2
      frame.origin.y = midY - size.height / 2
      panel.setFrame(frame, display: true)
    }
  }

  private func persistOrigin(id: UUID, origin: NSPoint, panel: NSPanel) {
    var snapped = origin
    if let screen = panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
      let edge: CGFloat = 14
      if abs(snapped.x - screen.minX) < edge { snapped.x = screen.minX }
      if abs((snapped.x + panel.frame.width) - screen.maxX) < edge { snapped.x = screen.maxX - panel.frame.width }
      if abs(snapped.y - screen.minY) < edge { snapped.y = screen.minY }
      if abs((snapped.y + panel.frame.height) - screen.maxY) < edge { snapped.y = screen.maxY - panel.frame.height }
      if snapped != origin { panel.setFrameOrigin(snapped) }
    }
    if let idx = hub.settings.orbs.firstIndex(where: { $0.id == id }) {
      hub.settings.orbs[idx].originX = Double(snapped.x)
      hub.settings.orbs[idx].originY = Double(snapped.y)
    }
  }

  /// Native AppKit NSMenu built on demand so HubCoordinator's 0.5s ticks never rebuild
  /// or jump open level-2 submenus (fixes SwiftUI .contextMenu flickering bug on NSPanel).
  private func showContextMenu(for orbID: UUID, event: NSEvent, in panel: NSPanel) {
    guard let idx = hub.settings.orbs.firstIndex(where: { $0.id == orbID }),
          let contentView = panel.contentView else { return }
    let cfg = hub.settings.orbs[idx]
    let menu = NSMenu(title: cfg.name)
    menu.autoenablesItems = false

    func makeActionItem(_ title: String, checked: Bool = false, action: @escaping () -> Void) -> NSMenuItem {
      let item = OrbMenuItem(title: title, handler: action)
      item.state = checked ? .on : .off
      return item
    }

    func updateOrb(_ mutate: @escaping (inout OrbConfig) -> Void) {
      guard let i = hub.settings.orbs.firstIndex(where: { $0.id == orbID }) else { return }
      mutate(&hub.settings.orbs[i])
    }

    // 1. 样式
    let styleMenu = NSMenu(title: "样式")
    for style in OrbStyleKind.allCases {
      styleMenu.addItem(makeActionItem(style.title, checked: cfg.style == style) {
        updateOrb { $0.style = style }
      })
    }
    let styleRoot = NSMenuItem(title: "样式", action: nil, keyEquivalent: "")
    styleRoot.submenu = styleMenu
    menu.addItem(styleRoot)

    // 2. 速度主题
    let themeMenu = NSMenu(title: "速度主题")
    for t in SpeedTitleTheme.builtInThemes {
      themeMenu.addItem(makeActionItem(t.name, checked: hub.settings.selectedThemeID == t.id) { [weak self] in
        self?.hub.settings.selectedThemeID = t.id
      })
    }
    if !hub.settings.customThemes.isEmpty {
      themeMenu.addItem(.separator())
      for t in hub.settings.customThemes {
        themeMenu.addItem(makeActionItem(t.name, checked: hub.settings.selectedThemeID == t.id) { [weak self] in
          self?.hub.settings.selectedThemeID = t.id
        })
      }
    }
    let themeRoot = NSMenuItem(title: "速度主题", action: nil, keyEquivalent: "")
    themeRoot.submenu = themeMenu
    menu.addItem(themeRoot)

    // 3. 指标
    let metricMenu = NSMenu(title: "指标")
    for m in OrbMetricKind.allCases {
      metricMenu.addItem(makeActionItem(m.title, checked: cfg.metric == m) {
        updateOrb { $0.metric = m }
      })
    }
    let metricRoot = NSMenuItem(title: "指标", action: nil, keyEquivalent: "")
    metricRoot.submenu = metricMenu
    menu.addItem(metricRoot)

    // 4. 大小
    let sizeMenu = NSMenu(title: "大小")
    for preset in OrbConfig.sizePresets {
      let label = "\(preset.title) (\(Int(preset.value)) px)"
      sizeMenu.addItem(makeActionItem(label, checked: abs(cfg.clampedSize - preset.value) < 2) {
        updateOrb { $0.size = preset.value }
      })
    }
    let sizeRoot = NSMenuItem(title: "大小", action: nil, keyEquivalent: "")
    sizeRoot.submenu = sizeMenu
    menu.addItem(sizeRoot)

    // 5. 来源筛选
    let sourceMenu = NSMenu(title: "来源筛选")
    sourceMenu.addItem(makeActionItem("全部来源", checked: cfg.sources.isEmpty) {
      updateOrb { $0.sources = []; $0.name = "全部来源" }
    })
    sourceMenu.addItem(.separator())
    for s in AgentSource.allCases {
      sourceMenu.addItem(makeActionItem(s.displayName, checked: cfg.sources == [s.rawValue]) {
        updateOrb { $0.sources = [s.rawValue]; $0.name = s.displayName }
      })
    }
    let sourceRoot = NSMenuItem(title: "来源筛选", action: nil, keyEquivalent: "")
    sourceRoot.submenu = sourceMenu
    menu.addItem(sourceRoot)

    // 6. 伴侣角色
    if cfg.style == .character {
      let charMenu = NSMenu(title: "伴侣角色")
      let isAuto = (cfg.pinnedCharacterID ?? "").isEmpty
      charMenu.addItem(makeActionItem("自动（跟随最快模型）", checked: isAuto) {
        updateOrb { $0.pinnedCharacterID = nil }
      })
      let packs = hub.characterStore.installedList
      if !packs.isEmpty {
        charMenu.addItem(.separator())
        for pack in packs {
          charMenu.addItem(makeActionItem(pack.manifest.displayName, checked: cfg.pinnedCharacterID == pack.id) {
            updateOrb { $0.pinnedCharacterID = pack.id }
          })
        }
      }
      let charRoot = NSMenuItem(title: "伴侣角色", action: nil, keyEquivalent: "")
      charRoot.submenu = charMenu
      menu.addItem(charRoot)
    }

    menu.addItem(.separator())
    menu.addItem(makeActionItem("置顶", checked: cfg.pinned) {
      updateOrb { $0.pinned.toggle() }
    })
    menu.addItem(makeActionItem("鼠标穿透", checked: cfg.clickThrough) {
      updateOrb { $0.clickThrough.toggle() }
    })
    menu.addItem(makeActionItem("显示名牌", checked: cfg.showNameplate) {
      updateOrb { $0.showNameplate.toggle() }
    })
    menu.addItem(.separator())
    menu.addItem(makeActionItem("新建悬浮窗") { [weak self] in
      self?.hub.addOrb(style: cfg.style)
    })
    menu.addItem(makeActionItem("打开面板") { [weak self] in
      self?.hub.onToggleTrafficLight?()
    })
    if hub.settings.orbs.count > 1 {
      menu.addItem(makeActionItem("关闭全部悬浮窗") { [weak self] in
        self?.hub.onToggleOrbs?()
      })
      menu.addItem(makeActionItem("移除此悬浮窗") { [weak self] in
        self?.hub.removeOrb(id: orbID)
      })
    } else {
      menu.addItem(makeActionItem("关闭悬浮窗") { [weak self] in
        self?.hub.onToggleOrbs?()
      })
    }

    // Pop up detached from SwiftUI event bridge so submenus remain rock-solid during live updates.
    NSMenu.popUpContextMenu(menu, with: event, for: contentView)
  }
}

private final class OrbMenuItem: NSMenuItem {
  private let handler: () -> Void

  init(title: String, handler: @escaping () -> Void) {
    self.handler = handler
    super.init(title: title, action: #selector(invoke), keyEquivalent: "")
    self.target = self
  }

  required init(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  @objc private func invoke() {
    handler()
  }
}

final class OrbDraggablePanel: NSPanel {
  var onMoved: ((NSPoint) -> Void)?
  var onContextMenu: ((NSEvent, NSPanel) -> Void)?
  private var dragStart: (frame: NSRect, mouse: NSPoint)?

  override func sendEvent(_ event: NSEvent) {
    if event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) {
      dragStart = nil
      onContextMenu?(event, self)
      return
    }
    if event.type == .leftMouseDown {
      dragStart = (frame, convertPoint(toScreen: event.locationInWindow))
    } else if event.type == .leftMouseDragged, let start = dragStart {
      let mouse = convertPoint(toScreen: event.locationInWindow)
      let next = NSPoint(x: start.frame.minX + mouse.x - start.mouse.x, y: start.frame.minY + mouse.y - start.mouse.y)
      setFrameOrigin(next)
      return
    } else if event.type == .leftMouseUp, dragStart != nil {
      dragStart = nil
      onMoved?(frame.origin)
    }
    super.sendEvent(event)
  }
}

struct OrbHostView: View {
  @ObservedObject var hub: HubCoordinator
  @ObservedObject var settings: HubSettings
  @ObservedObject var characterStore: CharacterPackStore
  let orbID: UUID
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.colorSchemeContrast) private var contrast

  private var isDark: Bool {
    switch settings.appearance {
    case .dark: return true
    case .light: return false
    case .auto: return colorScheme == .dark
    }
  }

  init(hub: HubCoordinator, orbID: UUID) {
    self.hub = hub
    self.settings = hub.settings
    self.characterStore = hub.characterStore
    self.orbID = orbID
  }

  private var orbIndex: Int? { settings.orbs.firstIndex(where: { $0.id == orbID }) }
  private var config: OrbConfig { orbIndex.map { settings.orbs[$0] } ?? OrbConfig() }

  private var liveVal: Double { hub.metricValue(for: config.metric, orb: config) }
  private var isActive: Bool { liveVal > 0.2 }
  private var heat: Double {
    hub.isPreviewingEffects
      ? hub.activeHeat
      : SpeedHeatSpring.rawHeat(value: liveVal, redline: settings.currentRedline(for: config.metric))
  }
  private var overdrive: Double {
    hub.isPreviewingEffects
      ? hub.activeOverdrive
      : SpeedHeatSpring.rawOverdrive(value: liveVal, redline: settings.currentRedline(for: config.metric))
  }
  private var accent: Color {
    HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: isDark, overdrive: overdrive)
  }

  private var valueText: String {
    switch config.metric {
    case .outputSpeed: return SpeedNumberFormatter.formatTPS(liveVal)
    case .totalThroughput: return SpeedNumberFormatter.formatTPS(liveVal)
    case .costPerSec: return hub.formatMoney(usd: liveVal, perSecond: true)
    }
  }

  private var animating: Bool {
    !reduceMotion && settings.effectsIntensity != .off
  }
  private var effectiveIntensity: Double {
    hub.effectiveEffectsMultiplier(reduceMotion: reduceMotion)
  }

  var body: some View {
    Group {
      if config.style == .character {
        characterOrbLayout
      } else {
        roundOrbLayout
      }
    }
    .preferredColorScheme(settings.appearance.colorScheme)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(config.name) 悬浮窗，\(valueText) \(config.metric.unitLabel)")
  }

  private var roundOrbLayout: some View {
    VStack(spacing: 6) {
      ZStack {
        switch config.style {
        case .led:
          LedGaugeOrbView(
            heat: heat,
            accent: accent,
            valueText: valueText,
            unitText: config.metric.unitLabel,
            titleText: hub.currentTitleText,
            animating: animating,
            isActive: isActive,
            intensity: effectiveIntensity,
            themeID: settings.selectedThemeID,
            level: hub.activeTitleLevel,
            overdrive: overdrive
          )
        case .needle:
          NeedleTachOrbView(
            heat: heat,
            accent: accent,
            valueText: valueText,
            unitText: config.metric.unitLabel,
            animating: animating,
            isActive: isActive,
            intensity: effectiveIntensity,
            themeID: settings.selectedThemeID,
            level: hub.activeTitleLevel,
            overdrive: overdrive
          )
        case .liquid:
          LiquidEnergyOrbView(
            heat: heat,
            accent: accent,
            valueText: valueText,
            unitText: config.metric.unitLabel,
            animating: animating,
            isActive: isActive,
            intensity: effectiveIntensity,
            themeID: settings.selectedThemeID,
            level: hub.activeTitleLevel,
            overdrive: overdrive
          )
        case .reactor:
          ReactorOrbView(
            heat: heat,
            accent: accent,
            valueText: valueText,
            unitText: config.metric.unitLabel,
            animating: animating,
            isActive: isActive,
            intensity: effectiveIntensity,
            themeID: settings.selectedThemeID,
            level: hub.activeTitleLevel,
            overdrive: overdrive
          )
        case .minimal:
          MinimalRingOrbView(
            heat: heat,
            accent: accent,
            valueText: valueText,
            unitText: config.metric.unitLabel,
            animating: animating,
            isActive: isActive,
            intensity: effectiveIntensity,
            themeID: settings.selectedThemeID,
            level: hub.activeTitleLevel,
            overdrive: overdrive
          )
        case .streetball:
          StreetballDancerView(
            heat: heat,
            accent: accent,
            valueText: valueText,
            unitText: config.metric.unitLabel,
            animating: animating,
            isActive: isActive,
            intensity: effectiveIntensity,
            overdrive: overdrive
          )
        case .character:
          EmptyView()
        }
      }
      .frame(width: config.clampedSize, height: config.clampedSize)
      .background {
        ZStack {
          if !reduceTransparency {
            Circle()
              .fill(accent.opacity(heat > 0.1 ? (isDark ? 0.28 : 0.22) : (isDark ? 0.12 : 0.08)))
              .blur(radius: min(18, CGFloat(14 * hub.settings.blurStrength)))
              .padding(6)
            Circle()
              .fill(.ultraThinMaterial)
            Circle()
              .fill(accent.opacity(isDark ? 0.14 : 0.09))
          }
        }
        .allowsHitTesting(false)
      }
      .overlay {
        ZStack {
          if hub.pulseFlash && settings.effectsPulsesEnabled {
            Circle()
              .stroke(accent.opacity(0.68), lineWidth: 2.2)
              .padding(-6)
          .allowsHitTesting(false)
          }
          if hub.recordFlash && settings.effectsPeaksEnabled {
            Circle()
              .stroke(Color(red: 1.0, green: 0.82, blue: 0.30).opacity(0.90), lineWidth: 2.8)
              .padding(-4)
              .shadow(color: Color(red: 1.0, green: 0.78, blue: 0.25).opacity(0.75), radius: 10)
          .allowsHitTesting(false)
          }
          Circle()
            .trim(from: 0.56, to: 0.88)
            .stroke(
              LinearGradient(colors: [.white.opacity(isDark ? 0.55 : 0.88), .clear], startPoint: .topLeading, endPoint: .bottomTrailing),
              style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
            )
            .padding(5)
          Circle()
            .stroke(
              LinearGradient(
                colors: isDark
                  ? [.white.opacity(0.62), accent.opacity(0.32), .white.opacity(0.10)]
                  : [.white.opacity(0.92), accent.opacity(0.32), .black.opacity(0.14)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
              ),
              lineWidth: 1.25
            )
        }
        .allowsHitTesting(false)
      }
      .shadow(
        color: isDark ? accent.opacity(heat > 0.15 ? 0.38 : 0.16) : (heat > 0.15 ? accent.opacity(0.28) : Color.black.opacity(0.14)),
        radius: 14,
        y: 4
      )

      if config.showNameplate {
        Text(config.name)
          .font(.caption2.weight(.semibold))
          .foregroundStyle(isDark ? Color.white.opacity(0.96) : Color(white: 0.10))
          .shadow(color: isDark ? .black.opacity(0.45) : .clear, radius: 1.5, y: 0.5)
          .fixedSize(horizontal: true, vertical: false)
          .padding(.horizontal, 11).padding(.vertical, 3.5)
          .background { orbPillFill(tint: accent, cornerRadius: 12) }
          .overlay { orbPillStroke(tint: accent, cornerRadius: 12) }
          .shadow(color: .black.opacity(isDark ? 0.45 : 0.16), radius: isDark ? 6 : 5, y: isDark ? 2 : 1.5)
      }
    }
    .padding(8)
  }

  private var activeBand: String {
    let tier = EffectTierTracker().evaluate(value: liveVal, redline: settings.currentRedline(for: config.metric))
    switch tier {
    case .idle: return "idle"
    case .cruise: return "cruise"
    case .boost: return "boost"
    case .overdrive: return "overdrive"
    case .redline: return "redline"
    }
  }

  private var characterOrbLayout: some View {
    let installedPack = hub.orbCharacterPack(orb: config)
    let vendor = installedPack?.manifest.vendors.first ?? hub.orbFastestVendor(orb: config)
    let vendorColor = installedPack?.manifest.accentColor ?? vendorAccent(vendor)
    let orbScale = max(0.65, min(1.85, config.clampedSize / OrbConfig.defaultSize))
    let sideWidth = max(76, 108 * orbScale)
    let fx = CharacterEffectsModel.evaluate(
      liveValue: liveVal,
      metric: config.metric,
      redline: settings.currentRedline(for: config.metric),
      isPreviewing: hub.isPreviewingEffects,
      previewHeat: hub.activeHeat,
      previewOverdrive: hub.activeOverdrive
    )
    let charAccent = HeroSpeedometerBezelView.freshColor(forFrac: fx.heat, dark: isDark, overdrive: fx.overdrive)
    let stageW = config.clampedSize * 0.96
    let stageH = config.clampedSize * 1.06

    return HStack(spacing: 8 * orbScale) {
      // Left floating info cards (balanced so they never cover the companion)
      VStack(alignment: .trailing, spacing: 5) {
        if config.showPerfChip, let perf = hub.orbPerfScore(orb: config)?.formattedScore {
          floatingCard("性能", perf, vendorColor)
        }
        if config.showCostChip {
          floatingCard("今日", hub.formatMoney(usd: hub.orbTodayCostUSD(orb: config)), .orange)
        }
        if config.showTrafficChip {
          floatingCard("↓", SpeedNumberFormatter.formatBytesPerSec(hub.traffic.rxBytesPerSec), .cyan)
        }
      }
      .frame(width: sideWidth, alignment: .trailing)

      // Center rigged AI companion with Agent Speed §8 96-light ring, comet, orbiting agent lights & particles
      ZStack(alignment: .bottom) {
        if let pack = installedPack {
          CharacterStageEffectsView(
            layer: .back,
            heat: fx.heat,
            overdrive: fx.overdrive,
            accent: charAccent,
            vendorColor: vendorColor,
            activeAgents: hub.activeAgentCount,
            isActive: fx.active,
            animating: animating,
            intensity: effectiveIntensity,
            pulseFlash: hub.pulseFlash && settings.effectsPulsesEnabled,
            recordFlash: hub.recordFlash && settings.effectsPeaksEnabled,
            dark: isDark
          )
          .frame(width: stageW, height: stageH)
          .allowsHitTesting(false)

          CharacterRigView(
            pack: pack,
            heat: fx.heat,
            overdrive: fx.overdrive,
            isActive: fx.active,
            animating: animating,
            band: fx.band
          )
          .frame(width: config.clampedSize * 0.88, height: config.clampedSize * 1.02)
          .allowsHitTesting(false)

          CharacterStageEffectsView(
            layer: .front,
            heat: fx.heat,
            overdrive: fx.overdrive,
            accent: charAccent,
            vendorColor: vendorColor,
            activeAgents: hub.activeAgentCount,
            isActive: fx.active,
            animating: animating,
            intensity: effectiveIntensity,
            pulseFlash: hub.pulseFlash && settings.effectsPulsesEnabled,
            recordFlash: hub.recordFlash && settings.effectsPeaksEnabled,
            dark: isDark
          )
          .frame(width: stageW, height: stageH)
          .allowsHitTesting(false)

          if config.showNameplate {
            Text(pack.manifest.displayName)
              .font(.system(size: max(8.5, 9.5 * orbScale), weight: .bold))
              .foregroundStyle(isDark ? Color.white.opacity(0.95) : Color(white: 0.12))
              .padding(.horizontal, 7)
              .padding(.vertical, 2)
              .background { orbPillFill(tint: vendorColor, cornerRadius: 9) }
              .overlay { orbPillStroke(tint: vendorColor, cornerRadius: 9) }
              .offset(y: 4)
          .allowsHitTesting(false)
          }
        } else {
          // Empty state prompt before first pack download
          VStack(spacing: 6) {
            Image(systemName: "sparkles")
              .font(.system(size: 18 * orbScale, weight: .semibold))
              .foregroundStyle(vendorColor)
            Text("暂无伴侣角色")
              .font(.system(size: max(9, 10.5 * orbScale), weight: .semibold))
              .foregroundStyle(isDark ? Color.white.opacity(0.92) : Color(white: 0.14))
            Button {
              hub.triggerCharacterAutoDownloadIfNeeded()
              if let claude = characterStore.catalog.first(where: { $0.id == "claude" }) {
                characterStore.download(entry: claude, networkEnabled: settings.networkEnabled)
              } else {
                Task {
                  await characterStore.refreshCatalog(force: true, networkEnabled: settings.networkEnabled)
                  if let claude = characterStore.catalog.first(where: { $0.id == "claude" }) {
                    characterStore.download(entry: claude, networkEnabled: settings.networkEnabled)
                  }
                }
              }
            } label: {
              Text(characterStore.autoStatus != nil ? "下载中…" : "下载 Claude 娘")
                .font(.system(size: max(8.5, 9.5 * orbScale), weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(vendorColor))
            }
            .buttonStyle(.plain)
          }
          .padding(10)
          .frame(width: config.clampedSize * 0.82, height: config.clampedSize * 0.86)
          .background { orbPillFill(tint: vendorColor, cornerRadius: 16) }
          .overlay { orbPillStroke(tint: vendorColor, cornerRadius: 16) }
        }
      }
      .frame(width: config.clampedSize * 0.88, height: config.clampedSize * 1.02)

      // Right speed card
      VStack(alignment: .leading, spacing: 5) {
        floatingCard(config.metric.unitLabel, valueText, accent)
        floatingCard("称号", hub.currentTitleText, accent)
      }
      .frame(width: sideWidth, alignment: .leading)
    }
    .padding(8)
    .onAppear {
      hub.triggerCharacterAutoDownloadIfNeeded()
    }
  }

  private func floatingCard(_ label: String, _ value: String, _ color: Color) -> some View {
    VStack(alignment: .leading, spacing: 1.5) {
      Text(label)
        .font(.system(size: 9))
        .foregroundStyle(isDark ? Color.white.opacity(0.76) : Color(white: 0.28))
        .fixedSize(horizontal: true, vertical: false)
      Text(value)
        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
        .foregroundStyle(color)
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.horizontal, 9).padding(.vertical, 5)
    .background { orbPillFill(tint: color, cornerRadius: 10) }
    .overlay { orbPillStroke(tint: color, cornerRadius: 10) }
    .shadow(color: .black.opacity(isDark ? 0.45 : 0.16), radius: isDark ? 6 : 5, y: isDark ? 2 : 1.5)
  }

  @ViewBuilder private func orbPillFill(tint: Color, cornerRadius: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    ZStack {
      if !reduceTransparency {
        shape.fill(.ultraThinMaterial)
      }
      if isDark {
        shape.fill(Color(red: 0.05, green: 0.06, blue: 0.10).opacity(reduceTransparency ? 0.94 : 0.80))
        shape.fill(tint.opacity(0.18))
        shape.fill(
          LinearGradient(colors: [Color.white.opacity(0.12), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
      } else {
        shape.fill(Color(white: 0.98).opacity(reduceTransparency ? 0.95 : 0.86))
        shape.fill(tint.opacity(0.12))
      }
    }
    .allowsHitTesting(false)
  }

  private func orbPillStroke(tint: Color, cornerRadius: CGFloat) -> some View {
    let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
    let colors: [Color] = isDark
      ? [Color.white.opacity(contrast == .increased ? 0.65 : 0.36), tint.opacity(0.35), Color.white.opacity(0.10)]
      : [Color.white.opacity(0.92), tint.opacity(0.32), Color.black.opacity(0.14)]
    return shape
      .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: contrast == .increased ? 1.1 : 0.85)
      .allowsHitTesting(false)
  }

  private func vendorAccent(_ vendor: String) -> Color {
    switch vendor {
    case "anthropic": return Color(hex: "#D97757")
    case "openai": return Color(hex: "#10A37F")
    case "google": return Color(hex: "#4285F4")
    case "deepseek": return Color(hex: "#4D6BFE")
    case "minimax": return Color(hex: "#E11D48")
    case "qwen": return Color(hex: "#7C3AED")
    case "moonshot": return Color(hex: "#6366F1")
    case "zhipu": return Color(hex: "#2563EB")
    default: return Color(hex: "#06B6D4")
    }
  }

  private func update(_ mutate: (inout OrbConfig) -> Void) {
    guard let idx = orbIndex else { return }
    mutate(&hub.settings.orbs[idx])
  }
}

struct LedGaugeOrbView: View {
  let heat: Double
  let accent: Color
  let valueText: String
  let unitText: String
  let titleText: String
  let animating: Bool
  var isActive: Bool = false
  let intensity: Double
  var themeID: String = "vehicles"
  var level: Int = 0
  var overdrive: Double = 0
  var staticPhase: Double? = nil

  @Environment(\.colorScheme) private var colorScheme
  private var isDark: Bool { colorScheme == .dark }
  private var shouldAnimate: Bool { staticPhase == nil && animating }

  var body: some View {
    GeometryReader { geo in
      let s = min(geo.size.width, geo.size.height)
      let dark = isDark
      let dialColors: [Color] = dark
        ? [Color(white: 0.14).opacity(0.92), Color(red: 0.03, green: 0.04, blue: 0.06).opacity(0.94)]
        : [Color.white.opacity(0.95), Color(red: 0.89, green: 0.925, blue: 0.965).opacity(0.96)]
      let freshAccent = HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: dark, overdrive: overdrive)
      TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 1.0 / 6.0, paused: !shouldAnimate)) { timeline in
        let t = staticPhase ?? timeline.date.timeIntervalSinceReferenceDate
        ZStack {
          Circle()
            .fill(RadialGradient(colors: dialColors, center: .center, startRadius: 8, endRadius: s * 0.56))
            .overlay(Circle().stroke(dark ? Color.white.opacity(0.18) : Color.black.opacity(0.10), lineWidth: 1))
          if intensity > 0 {
            ThemeStageAnimationView(
              themeID: themeID,
              level: level,
              heat: heat,
              overdrive: overdrive,
              accent: freshAccent,
              intensity: intensity,
              animating: shouldAnimate,
              staticPhase: staticPhase
            )
            .frame(width: s * 0.66, height: s * 0.66)
            .opacity(dark ? (isActive ? 0.50 : 0.36) : (isActive ? 0.90 : 0.78))
          .allowsHitTesting(false)
          }
          Circle()
            .stroke(dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), lineWidth: 1)
            .frame(width: s * 0.67, height: s * 0.67)
          .allowsHitTesting(false)
          Canvas { ctx, size in
            let dim = min(size.width, size.height)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let segInner = dim * 0.375
            let segOuter = dim * 0.450
            let segWidth = max(2.2, dim * 0.022)
            let totalSegs = 36
            let lit = Int((heat * Double(totalSegs)).rounded())
            let frontierPulse = 0.72 + 0.28 * sin(t * (isActive ? 5.0 : 2.0))
            for i in 0..<totalSegs {
              let frac = Double(i) / Double(totalSegs - 1)
              let deg = 135.0 + frac * 270.0
              let rad = deg * .pi / 180.0
              let p1 = CGPoint(x: center.x + cos(rad) * segInner, y: center.y + sin(rad) * segInner)
              let p2 = CGPoint(x: center.x + cos(rad) * segOuter, y: center.y + sin(rad) * segOuter)
              var seg = Path()
              seg.move(to: p1); seg.addLine(to: p2)
              let col: Color
              if i < lit {
                let base = HeroSpeedometerBezelView.freshColor(forFrac: frac, dark: dark, overdrive: overdrive)
                col = (i == lit - 1) ? base.opacity(frontierPulse) : base
              } else {
                col = dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
              }
              ctx.stroke(seg, with: .color(col), style: StrokeStyle(lineWidth: segWidth, lineCap: .round))
            }
          }
          .allowsHitTesting(false)
          let labelScale = max(0.58, min(1.85, s / 168.0))
          VStack(spacing: 2 * labelScale) {
            Text(valueText)
              .font(.system(size: 30 * labelScale, weight: .bold, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(dark ? Color.white : Color(white: 0.10))
              .shadow(color: dark ? .black.opacity(0.75) : .white.opacity(0.85), radius: 3.5, y: 0.5)
              .lineLimit(1).minimumScaleFactor(0.6)
            Text(unitText)
              .font(.system(size: 9.5 * labelScale, weight: .medium, design: .monospaced))
              .foregroundStyle(dark ? Color.white.opacity(0.8) : Color(white: 0.34))
              .shadow(color: dark ? .black.opacity(0.65) : .white.opacity(0.8), radius: 2.5)
            Text(titleText)
              .font(.system(size: 10.5 * labelScale, weight: .semibold))
              .foregroundStyle(freshAccent)
              .shadow(color: dark ? .black.opacity(0.65) : .white.opacity(0.7), radius: 2)
          }
          .padding(.horizontal, 18 * labelScale)
        }
        .frame(width: geo.size.width, height: geo.size.height)
      }
    }
  }
}

struct NeedleTachOrbView: View {
  let heat: Double
  let accent: Color
  let valueText: String
  let unitText: String
  var animating: Bool = true
  var isActive: Bool = false
  var intensity: Double = 1.0
  var themeID: String = "vehicles"
  var level: Int = 0
  var overdrive: Double = 0
  var staticPhase: Double? = nil

  @Environment(\.colorScheme) private var colorScheme
  private var isDark: Bool { colorScheme == .dark }
  private var shouldAnimate: Bool { staticPhase == nil && animating }

  var body: some View {
    GeometryReader { geo in
      let orbDim = min(geo.size.width, geo.size.height)
      let dark = isDark
      let freshAccent = HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: dark, overdrive: overdrive)
      let dialColors: [Color] = dark
        ? [Color(red: 0.09, green: 0.105, blue: 0.15).opacity(0.95), Color(red: 0.03, green: 0.038, blue: 0.065).opacity(0.98)]
        : [Color.white.opacity(0.96), Color(red: 0.88, green: 0.915, blue: 0.96).opacity(0.97)]
      TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 1.0 / 6.0, paused: !shouldAnimate)) { timeline in
        let t = staticPhase ?? timeline.date.timeIntervalSinceReferenceDate
        ZStack {
          Circle()
            .fill(RadialGradient(colors: dialColors, center: UnitPoint(x: 0.5, y: 0.42), startRadius: 6, endRadius: orbDim * 0.58))
          if intensity > 0 {
            ThemeStageAnimationView(
              themeID: themeID,
              level: level,
              heat: heat,
              overdrive: overdrive,
              accent: freshAccent,
              intensity: intensity,
              animating: shouldAnimate,
              staticPhase: staticPhase
            )
            .frame(width: orbDim * 0.64, height: orbDim * 0.64)
            .opacity(dark ? (isActive ? 0.42 : 0.30) : (isActive ? 0.85 : 0.72))
          .allowsHitTesting(false)
          }
          Circle()
            .stroke(dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), lineWidth: 1)
            .frame(width: orbDim * 0.65, height: orbDim * 0.65)
          .allowsHitTesting(false)
          Canvas { ctx, size in
            let s = min(size.width, size.height)
            guard s > 20 else { return }
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let outerR = s * 0.486
            let bezelR = s * 0.472
            let tickOuterR = s * 0.448
            let trackR = s * 0.415

            let metalStops: [Color] = dark ? [
              Color.white.opacity(0.68), Color(red: 0.26, green: 0.30, blue: 0.38), Color(white: 0.16),
              Color(red: 0.44, green: 0.49, blue: 0.58), Color.white.opacity(0.58), Color(red: 0.22, green: 0.25, blue: 0.33),
              Color(white: 0.15), Color(red: 0.40, green: 0.45, blue: 0.54), Color.white.opacity(0.68),
            ] : [
              Color.white.opacity(0.94), Color(red: 0.62, green: 0.68, blue: 0.76), Color(red: 0.76, green: 0.80, blue: 0.86),
              Color.white.opacity(0.90), Color(red: 0.66, green: 0.72, blue: 0.80), Color(red: 0.58, green: 0.64, blue: 0.72),
              Color(red: 0.78, green: 0.82, blue: 0.88), Color.white.opacity(0.92), Color.white.opacity(0.94),
            ]
            ctx.stroke(
              Path(ellipseIn: CGRect(x: c.x - bezelR, y: c.y - bezelR, width: bezelR * 2, height: bezelR * 2)),
              with: .conicGradient(Gradient(colors: metalStops), center: c, angle: .degrees(-135)),
              style: StrokeStyle(lineWidth: s * 0.026)
            )
            ctx.stroke(
              Path(ellipseIn: CGRect(x: c.x - outerR, y: c.y - outerR, width: outerR * 2, height: outerR * 2)),
              with: .color(dark ? Color.white.opacity(0.28) : Color.black.opacity(0.14)),
              style: StrokeStyle(lineWidth: max(0.7, s * 0.006))
            )

            var channel = Path()
            channel.addArc(center: c, radius: trackR, startAngle: .degrees(135), endAngle: .degrees(405), clockwise: false)
            ctx.stroke(channel, with: .color(Color.black.opacity(dark ? 0.45 : 0.08)), style: StrokeStyle(lineWidth: s * 0.044, lineCap: .round))

            let redStart = 135.0 + 270.0 * 0.75
            var redBand = Path()
            redBand.addArc(center: c, radius: tickOuterR - s * 0.008, startAngle: .degrees(redStart), endAngle: .degrees(405), clockwise: false)
            let redCol = HeroSpeedometerBezelView.freshColor(forFrac: 0.96, dark: dark, overdrive: 0)
            if dark {
              ctx.drawLayer { g in
                g.blendMode = .plusLighter
                g.stroke(redBand, with: .color(redCol.opacity(heat >= 0.75 ? 0.46 : 0.22)), style: StrokeStyle(lineWidth: s * 0.032))
              }
            }
            ctx.stroke(redBand, with: .color(redCol.opacity(heat >= 0.75 ? 0.90 : 0.45)), style: StrokeStyle(lineWidth: s * 0.015))

            let hum = isActive
              ? (heat > 0.65 ? sin(t * 28.0) * 1.8 : sin(t * 4.5) * 1.1)
              : sin(t * 1.8) * 1.0
            let needleDeg = max(135.0, min(405.0, 135.0 + heat * 270.0 + hum))
            let needleFrac = max(0.0, min(1.0, (needleDeg - 135.0) / 270.0))

            if needleFrac > 0.005 {
              let steps = max(2, Int(ceil(needleFrac * 32.0)))
              if dark {
                ctx.drawLayer { g in
                  g.blendMode = .plusLighter
                  for i in 0..<steps {
                    let f0 = needleFrac * Double(i) / Double(steps)
                    let f1 = needleFrac * Double(i + 1) / Double(steps)
                    let fMid = (f0 + f1) * 0.5
                    let w = Double(i + 1) / Double(steps)
                    var seg = Path()
                    seg.addArc(center: c, radius: trackR, startAngle: .degrees(135.0 + f0 * 270.0), endAngle: .degrees(135.0 + f1 * 270.0 + (i < steps - 1 ? 0.8 : 0.0)), clockwise: false)
                    let col = HeroSpeedometerBezelView.freshColor(forFrac: fMid, dark: true, overdrive: overdrive)
                    g.stroke(seg, with: .color(col.opacity(0.14 + 0.22 * w)), style: StrokeStyle(lineWidth: s * 0.052, lineCap: .round))
                  }
                }
              }
              for i in 0..<steps {
                let f0 = needleFrac * Double(i) / Double(steps)
                let f1 = needleFrac * Double(i + 1) / Double(steps)
                let fMid = (f0 + f1) * 0.5
                let w = Double(i + 1) / Double(steps)
                var seg = Path()
                seg.addArc(center: c, radius: trackR, startAngle: .degrees(135.0 + f0 * 270.0), endAngle: .degrees(135.0 + f1 * 270.0 + (i < steps - 1 ? 0.8 : 0.0)), clockwise: false)
                let col = HeroSpeedometerBezelView.freshColor(forFrac: fMid, dark: dark, overdrive: overdrive)
                ctx.stroke(seg, with: .color(col.opacity(0.50 + 0.45 * w)), style: StrokeStyle(lineWidth: s * 0.022, lineCap: .round))
              }
            }

            let totalTicks = 48
            for i in 0...totalTicks {
              let frac = Double(i) / Double(totalTicks)
              let rad = (135.0 + frac * 270.0) * .pi / 180.0
              let cosT = CGFloat(cos(rad))
              let sinT = CGFloat(sin(rad))
              let perpX = -sinT
              let perpY = cosT
              let isMajor = (i % 12 == 0)
              let isMedium = (!isMajor && i % 4 == 0)
              let isRedZone = frac >= 0.75
              let isLit = frac <= needleFrac && (heat > 0.01 || i == 0)
              let litCol = HeroSpeedometerBezelView.freshColor(forFrac: frac, dark: dark, overdrive: overdrive)

              if isMajor {
                let oR = tickOuterR
                let iR = s * 0.364
                let oH = s * 0.012
                let iH = s * 0.007
                var baton = Path()
                baton.move(to: CGPoint(x: c.x + cosT * oR + perpX * oH, y: c.y + sinT * oR + perpY * oH))
                baton.addLine(to: CGPoint(x: c.x + cosT * oR - perpX * oH, y: c.y + sinT * oR - perpY * oH))
                baton.addLine(to: CGPoint(x: c.x + cosT * iR - perpX * iH, y: c.y + sinT * iR - perpY * iH))
                baton.addLine(to: CGPoint(x: c.x + cosT * iR + perpX * iH, y: c.y + sinT * iR + perpY * iH))
                baton.closeSubpath()
                if isLit {
                  ctx.fill(baton, with: .color(litCol))
                  var fil = Path()
                  fil.move(to: CGPoint(x: c.x + cosT * (oR - s * 0.008), y: c.y + sinT * (oR - s * 0.008)))
                  fil.addLine(to: CGPoint(x: c.x + cosT * (iR + s * 0.008), y: c.y + sinT * (iR + s * 0.008)))
                  ctx.stroke(fil, with: .color(Color.white.opacity(0.85)), style: StrokeStyle(lineWidth: max(0.6, s * 0.006), lineCap: .round))
                } else {
                  let unlitMajor: Color = isRedZone
                    ? redCol.opacity(0.65)
                    : (dark ? Color.white.opacity(0.72) : Color.black.opacity(0.45))
                  ctx.fill(baton, with: .color(unlitMajor))
                }
              } else {
                let oR = tickOuterR
                let iR = isMedium ? s * 0.390 : s * 0.418
                var tick = Path()
                tick.move(to: CGPoint(x: c.x + cosT * iR, y: c.y + sinT * iR))
                tick.addLine(to: CGPoint(x: c.x + cosT * oR, y: c.y + sinT * oR))
                let lw = s * (isMedium ? 0.013 : 0.007)
                let unlitCol: Color = isRedZone
                  ? redCol.opacity(isMedium ? 0.52 : 0.30)
                  : (dark ? Color.white.opacity(isMedium ? 0.42 : 0.20) : Color.black.opacity(isMedium ? 0.28 : 0.14))
                ctx.stroke(tick, with: .color(isLit ? litCol : unlitCol), style: StrokeStyle(lineWidth: lw, lineCap: .round))
              }
            }

            var dome = Path()
            dome.addArc(center: c, radius: s * 0.435, startAngle: .degrees(215), endAngle: .degrees(325), clockwise: false)
            ctx.stroke(dome, with: .color(Color.white.opacity(dark ? 0.14 : 0.55)), style: StrokeStyle(lineWidth: s * 0.018, lineCap: .round))

            let nRad = needleDeg * .pi / 180.0
            let cosA = CGFloat(cos(nRad))
            let sinA = CGFloat(sin(nRad))
            let perpX = -sinA
            let perpY = cosA
            let tip = CGPoint(x: c.x + cosA * (s * 0.356), y: c.y + sinA * (s * 0.356))
            let tail = CGPoint(x: c.x - cosA * (s * 0.095), y: c.y - sinA * (s * 0.095))
            let hubLeft = CGPoint(x: c.x + perpX * (s * 0.024), y: c.y + perpY * (s * 0.024))
            let hubRight = CGPoint(x: c.x - perpX * (s * 0.024), y: c.y - perpY * (s * 0.024))
            let tailLeft = CGPoint(x: tail.x + perpX * (s * 0.012), y: tail.y + perpY * (s * 0.012))
            let tailRight = CGPoint(x: tail.x - perpX * (s * 0.012), y: tail.y - perpY * (s * 0.012))

            var needleShadow = Path()
            needleShadow.move(to: tip); needleShadow.addLine(to: hubLeft); needleShadow.addLine(to: tailLeft); needleShadow.addLine(to: tailRight); needleShadow.addLine(to: hubRight); needleShadow.closeSubpath()
            ctx.drawLayer { g in
              g.translateBy(x: 0, y: max(1.0, s * 0.012))
              g.fill(needleShadow, with: .color(Color.black.opacity(dark ? 0.55 : 0.18)))
            }

            var leftF = Path()
            leftF.move(to: tip); leftF.addLine(to: hubLeft); leftF.addLine(to: tailLeft); leftF.addLine(to: tail); leftF.closeSubpath()
            ctx.fill(leftF, with: .color(dark ? Color.white.opacity(0.95) : Color(white: 0.24)))

            var rightF = Path()
            rightF.move(to: tip); rightF.addLine(to: tail); rightF.addLine(to: tailRight); rightF.addLine(to: hubRight); rightF.closeSubpath()
            ctx.fill(rightF, with: .color(dark ? Color(red: 0.56, green: 0.62, blue: 0.72) : Color(white: 0.52)))

            var spine = Path()
            spine.move(to: CGPoint(x: c.x + cosA * (s * 0.348), y: c.y + sinA * (s * 0.348)))
            spine.addLine(to: CGPoint(x: c.x - cosA * (s * 0.045), y: c.y - sinA * (s * 0.045)))
            let spineCol = freshAccent
            if dark {
              ctx.drawLayer { g in
                g.blendMode = .plusLighter
                g.stroke(spine, with: .color(spineCol.opacity(0.60)), style: StrokeStyle(lineWidth: max(1.8, s * 0.020), lineCap: .round))
              }
            }
            ctx.stroke(spine, with: .color(spineCol), style: StrokeStyle(lineWidth: max(1.0, s * 0.010), lineCap: .round))
            ctx.stroke(spine, with: .color(Color.white.opacity(0.88)), style: StrokeStyle(lineWidth: max(0.45, s * 0.004), lineCap: .round))

            let bossR = s * 0.056
            let bossColors: [Color] = dark
              ? [Color(red: 0.28, green: 0.32, blue: 0.40), Color(red: 0.08, green: 0.10, blue: 0.14)]
              : [Color.white, Color(red: 0.72, green: 0.77, blue: 0.84)]
            ctx.fill(
              Path(ellipseIn: CGRect(x: c.x - bossR, y: c.y - bossR, width: bossR * 2, height: bossR * 2)),
              with: .radialGradient(Gradient(colors: bossColors), center: CGPoint(x: c.x - bossR * 0.25, y: c.y - bossR * 0.25), startRadius: 0, endRadius: bossR * 1.15)
            )
            ctx.stroke(
              Path(ellipseIn: CGRect(x: c.x - bossR, y: c.y - bossR, width: bossR * 2, height: bossR * 2)),
              with: .conicGradient(Gradient(colors: metalStops), center: c, angle: .degrees(-135)),
              style: StrokeStyle(lineWidth: max(1.0, s * 0.012))
            )
            let jewelR = s * 0.018
            if dark {
              ctx.drawLayer { g in
                g.blendMode = .plusLighter
                g.fill(
                  Path(ellipseIn: CGRect(x: c.x - jewelR * 2, y: c.y - jewelR * 2, width: jewelR * 4, height: jewelR * 4)),
                  with: .radialGradient(Gradient(colors: [spineCol.opacity(0.65), .clear]), center: c, startRadius: 0, endRadius: jewelR * 2)
                )
              }
            }
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - jewelR, y: c.y - jewelR, width: jewelR * 2, height: jewelR * 2)), with: .color(spineCol))
            let jSpec = jewelR * 0.45
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - jSpec - jewelR * 0.22, y: c.y - jSpec - jewelR * 0.22, width: jSpec * 2, height: jSpec * 2)), with: .color(.white.opacity(0.85)))
          }
          .allowsHitTesting(false)
          let labelScale = max(0.58, min(1.85, orbDim / 168.0))
          VStack(spacing: 1 * labelScale) {
            Spacer()
            Text(valueText)
              .font(.system(size: 20 * labelScale, weight: .bold, design: .monospaced))
              .foregroundStyle(dark ? Color.white : Color(white: 0.10))
              .shadow(color: dark ? .black.opacity(0.75) : .white.opacity(0.85), radius: 2.5)
            Text(unitText)
              .font(.system(size: 8.5 * labelScale, design: .monospaced))
              .foregroundStyle(dark ? Color.white.opacity(0.8) : Color(white: 0.34))
              .shadow(color: dark ? .black.opacity(0.65) : .white.opacity(0.8), radius: 2)
          }
          .padding(.bottom, 22 * labelScale)
        }
        .frame(width: geo.size.width, height: geo.size.height)
      }
    }
  }
}

struct LiquidEnergyOrbView: View {
  let heat: Double
  let accent: Color
  let valueText: String
  let unitText: String
  let animating: Bool
  var isActive: Bool = false
  var intensity: Double = 1.0
  var themeID: String = "vehicles"
  var level: Int = 0
  var overdrive: Double = 0
  var staticPhase: Double? = nil

  @Environment(\.colorScheme) private var colorScheme
  private var isDark: Bool { colorScheme == .dark }
  private var shouldAnimate: Bool { staticPhase == nil && animating }

  var body: some View {
    GeometryReader { geo in
      let orbDim = min(geo.size.width, geo.size.height)
      let dark = isDark
      let freshAccent = HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: dark, overdrive: overdrive)
      TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 1.0 / 6.0, paused: !shouldAnimate)) { timeline in
        let t = staticPhase ?? timeline.date.timeIntervalSinceReferenceDate
        ZStack {
          Circle().fill(dark ? Color.black.opacity(0.86) : Color(red: 0.94, green: 0.965, blue: 0.992).opacity(0.92))
          if intensity > 0 {
            ThemeStageAnimationView(
              themeID: themeID,
              level: level,
              heat: heat,
              overdrive: overdrive,
              accent: freshAccent,
              intensity: intensity,
              animating: shouldAnimate,
              staticPhase: staticPhase
            )
            .frame(width: orbDim * 0.76, height: orbDim * 0.76)
            .opacity(dark ? (isActive ? 0.34 : 0.24) : (isActive ? 0.72 : 0.58))
          .allowsHitTesting(false)
          }
          Canvas { ctx, size in
            let fillFrac = max(0.22, min(0.92, heat == 0 ? 0.22 : heat))
            let levelY = size.height * (1.0 - CGFloat(fillFrac))
            let amp = CGFloat(isActive ? (3.5 + heat * 4.5) : 2.8)
            let speed = isActive ? (2.6 + heat * 3.8) : 1.3

            var backWave = Path()
            backWave.move(to: CGPoint(x: 0, y: size.height))
            for x in stride(from: CGFloat(0), through: size.width, by: 3) {
              let y = levelY + 2 + CGFloat(sin(Double(x) * 0.07 - t * speed * 0.8 + 1.4)) * amp
              backWave.addLine(to: CGPoint(x: x, y: y))
            }
            backWave.addLine(to: CGPoint(x: size.width, y: size.height))
            backWave.closeSubpath()
            ctx.fill(backWave, with: .color(freshAccent.opacity(dark ? 0.32 : 0.24)))

            var frontWave = Path()
            var crest = Path()
            frontWave.move(to: CGPoint(x: 0, y: size.height))
            for x in stride(from: CGFloat(0), through: size.width, by: 3) {
              let y = levelY + CGFloat(sin(Double(x) * 0.08 + t * speed)) * amp
              frontWave.addLine(to: CGPoint(x: x, y: y))
              if x == 0 { crest.move(to: CGPoint(x: x, y: y)) }
              else { crest.addLine(to: CGPoint(x: x, y: y)) }
            }
            frontWave.addLine(to: CGPoint(x: size.width, y: size.height))
            frontWave.closeSubpath()
            ctx.fill(frontWave, with: .linearGradient(Gradient(colors: [freshAccent.opacity(dark ? 0.84 : 0.58), freshAccent.opacity(dark ? 0.36 : 0.24)]), startPoint: CGPoint(x: 0, y: levelY), endPoint: CGPoint(x: 0, y: size.height)))
            ctx.stroke(crest, with: .color(Color.white.opacity(dark ? 0.75 : 0.85)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))

            let bubbleCount = isActive ? 10 : 5
            for i in 0..<bubbleCount {
              let seed = Double(i * 43 + 17)
              let riseSpeed = 0.22 + Double(i % 4) * 0.08 + (isActive ? heat * 0.35 : 0)
              let prog = (t * riseSpeed + seed * 0.019).truncatingRemainder(dividingBy: 1.0)
              let bx = size.width * CGFloat(0.18 + (seed.truncatingRemainder(dividingBy: 64.0)) / 100.0)
                + CGFloat(sin(t * 2.5 + seed) * 5)
              let by = size.height - prog * (size.height - levelY)
              let br = CGFloat(1.6 + Double(i % 3) * 1.1)
              ctx.fill(Path(ellipseIn: CGRect(x: bx - br, y: by - br, width: br * 2, height: br * 2)),
                with: .color(Color.white.opacity((1.0 - prog) * (dark ? 0.65 : 0.80))))
            }
          }
          .clipShape(Circle())
          .allowsHitTesting(false)
          Circle().stroke(dark ? Color.white.opacity(0.25) : Color.black.opacity(0.10), lineWidth: 1.5).allowsHitTesting(false)
          let labelScale = max(0.58, min(1.85, orbDim / 168.0))
          VStack(spacing: 2 * labelScale) {
            Text(valueText).font(.system(size: 28 * labelScale, weight: .bold, design: .rounded)).foregroundStyle(dark ? Color.white : Color(white: 0.10)).shadow(color: dark ? .black.opacity(0.72) : .white.opacity(0.85), radius: 3.5)
            Text(unitText).font(.system(size: 9.5 * labelScale, design: .monospaced)).foregroundStyle(dark ? Color.white.opacity(0.9) : Color(white: 0.28)).shadow(color: dark ? .black.opacity(0.65) : .white.opacity(0.85), radius: 2.5)
          }
        }
        .frame(width: geo.size.width, height: geo.size.height)
      }
    }
  }
}

struct ReactorOrbView: View {
  let heat: Double
  let accent: Color
  let valueText: String
  let unitText: String
  let animating: Bool
  var isActive: Bool = false
  var intensity: Double = 1.0
  var themeID: String = "vehicles"
  var level: Int = 0
  var overdrive: Double = 0
  var staticPhase: Double? = nil

  @Environment(\.colorScheme) private var colorScheme
  private var isDark: Bool { colorScheme == .dark }
  private var shouldAnimate: Bool { staticPhase == nil && animating }

  var body: some View {
    GeometryReader { geo in
      let orbDim = min(geo.size.width, geo.size.height)
      let dark = isDark
      let freshAccent = HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: dark, overdrive: overdrive)
      TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 1.0 / 6.0, paused: !shouldAnimate)) { timeline in
        let t = staticPhase ?? timeline.date.timeIntervalSinceReferenceDate
        ZStack {
          Circle().fill(dark ? Color(red: 0.02, green: 0.04, blue: 0.07).opacity(0.94) : Color(red: 0.935, green: 0.96, blue: 0.988).opacity(0.94))
          if intensity > 0 {
            ThemeStageAnimationView(
              themeID: themeID,
              level: level,
              heat: heat,
              overdrive: overdrive,
              accent: freshAccent,
              intensity: intensity,
              animating: shouldAnimate,
              staticPhase: staticPhase
            )
            .frame(width: orbDim * 0.52, height: orbDim * 0.52)
            .opacity(dark ? (isActive ? 0.50 : 0.36) : (isActive ? 0.88 : 0.74))
          .allowsHitTesting(false)
          }
          Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let maxR = min(size.width, size.height) * 0.44
            let speedMul = isActive ? (1.0 + heat * 2.5) : 0.45

            let rings: [(CGFloat, Double, Double, CGFloat, Color)] = [
              (maxR, t * 0.9 * speedMul, 0.72, 4.2, freshAccent.opacity(0.85)),
              (maxR * 0.84, -t * 1.3 * speedMul, 0.80, 2.6, dark ? Color.white.opacity(0.55) : Color(white: 0.28).opacity(0.42)),
              (maxR * 0.68, t * 1.8 * speedMul, 0.64, 2.0, freshAccent.opacity(0.65)),
            ]
            for (rad, rot, span, lw, col) in rings {
              var p = Path()
              p.addArc(center: c, radius: rad, startAngle: .radians(rot), endAngle: .radians(rot + span * 2 * .pi), clockwise: false)
              ctx.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: lw, lineCap: .round, dash: [12, 8]))
            }

            let corePulse = 0.5 + 0.5 * sin(t * (isActive ? 4.5 : 1.8))
            let coreR = maxR * CGFloat(0.52 + corePulse * 0.08)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - coreR, y: c.y - coreR, width: coreR * 2, height: coreR * 2)),
              with: .radialGradient(Gradient(colors: [freshAccent.opacity((dark ? 0.32 : 0.22) + heat * 0.22), .clear]), center: c, startRadius: 2, endRadius: coreR))

            if heat > 0.25 {
              let arcCount = heat > 0.7 ? 4 : 2
              for k in 0..<arcCount {
                let a = t * 2.4 + Double(k) * (2.0 * .pi / Double(arcCount))
                let p1 = CGPoint(x: c.x + cos(a) * maxR * 0.68, y: c.y + sin(a) * maxR * 0.68)
                let midA = a + sin(t * 16.0 + Double(k) * 3.1) * 0.16
                let pm = CGPoint(x: c.x + cos(midA) * maxR * 0.84, y: c.y + sin(midA) * maxR * 0.84)
                let p2 = CGPoint(x: c.x + cos(a + 0.05) * maxR, y: c.y + sin(a + 0.05) * maxR)
                var bolt = Path()
                bolt.move(to: p1); bolt.addLine(to: pm); bolt.addLine(to: p2)
                ctx.stroke(bolt, with: .color(dark ? Color.white.opacity(0.8) : Color(white: 0.22).opacity(0.7)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
              }
            }
          }
          .allowsHitTesting(false)
          let labelScale = max(0.58, min(1.85, orbDim / 168.0))
          VStack(spacing: 1 * labelScale) {
            Text(valueText).font(.system(size: 26 * labelScale, weight: .bold, design: .monospaced)).foregroundStyle(dark ? Color.white : Color(white: 0.10)).shadow(color: dark ? .black.opacity(0.75) : .white.opacity(0.85), radius: 3)
            Text(unitText).font(.system(size: 9 * labelScale, design: .monospaced)).foregroundStyle(freshAccent).shadow(color: dark ? .black.opacity(0.65) : .white.opacity(0.75), radius: 2)
          }
        }
        .frame(width: geo.size.width, height: geo.size.height)
      }
    }
  }
}

struct MinimalRingOrbView: View {
  let heat: Double
  let accent: Color
  let valueText: String
  let unitText: String
  var animating: Bool = true
  var isActive: Bool = false
  var intensity: Double = 1.0
  var themeID: String = "vehicles"
  var level: Int = 0
  var overdrive: Double = 0
  var staticPhase: Double? = nil

  @Environment(\.colorScheme) private var colorScheme
  private var isDark: Bool { colorScheme == .dark }
  private var shouldAnimate: Bool { staticPhase == nil && animating }

  var body: some View {
    GeometryReader { geo in
      let orbDim = min(geo.size.width, geo.size.height)
      let dark = isDark
      let freshAccent = HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: dark, overdrive: overdrive)
      TimelineView(.animation(minimumInterval: isActive ? 1.0 / 24.0 : 1.0 / 6.0, paused: !shouldAnimate)) { _ in
        ZStack {
          Circle().fill(dark ? Color.black.opacity(0.68) : Color(white: 0.97).opacity(0.90))
          if intensity > 0 {
            ThemeStageAnimationView(
              themeID: themeID,
              level: level,
              heat: heat,
              overdrive: overdrive,
              accent: freshAccent,
              intensity: intensity,
              animating: shouldAnimate,
              staticPhase: staticPhase
            )
            .frame(width: orbDim * 0.72, height: orbDim * 0.72)
            .opacity(dark ? (isActive ? 0.44 : 0.32) : (isActive ? 0.88 : 0.74))
          .allowsHitTesting(false)
          }
          Circle()
            .stroke(dark ? Color.white.opacity(0.12) : Color.black.opacity(0.09), lineWidth: 1)
            .frame(width: orbDim * 0.73, height: orbDim * 0.73)
          .allowsHitTesting(false)
          Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = min(size.width, size.height) / 2 - 6
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)),
              with: .color(dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)), lineWidth: 3.5)
            let progress = max(0.05, heat)
            var prog = Path()
            prog.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 + progress * 360), clockwise: false)
            ctx.stroke(prog, with: .color(freshAccent), style: StrokeStyle(lineWidth: 3.8, lineCap: .round))
          }
          .allowsHitTesting(false)
          let labelScale = max(0.58, min(1.85, orbDim / 168.0))
          VStack(spacing: 2 * labelScale) {
            Text(valueText).font(.system(size: 28 * labelScale, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(dark ? Color.white : Color(white: 0.10)).shadow(color: dark ? .black.opacity(0.75) : .white.opacity(0.85), radius: 3)
            Text(unitText).font(.system(size: 9 * labelScale, design: .monospaced)).foregroundStyle(dark ? Color.white.opacity(0.82) : Color(white: 0.34)).shadow(color: dark ? .black.opacity(0.65) : .white.opacity(0.8), radius: 2)
          }
        }
        .frame(width: geo.size.width, height: geo.size.height)
      }
    }
  }
}

/// Reusable preview rendering any `OrbStyleKind` with sample telemetry for settings galleries.
struct OrbStylePreviewView: View {
  let style: OrbStyleKind
  var metric: OrbMetricKind = .outputSpeed
  var name: String = "全部来源"
  var showNameplate: Bool = false
  var showTrafficChip: Bool = false
  var themeID: String = "vehicles"
  var level: Int = 3
  var titleText: String = "极速巡航"
  var heat: Double = 0.62
  var overdrive: Double = 0
  var intensity: Double = 1.0
  var animating: Bool = false
  var staticPhase: Double? = 0.35
  var previewSize: CGFloat = 72
  var compactCharacter: Bool = true
  var characterPreviewImage: NSImage? = nil
  var characterLabel: String = "Claude 娘"

  @Environment(\.colorScheme) private var colorScheme
  private var isDark: Bool { colorScheme == .dark }

  private var accent: Color {
    HeroSpeedometerBezelView.freshColor(forFrac: heat, dark: isDark, overdrive: overdrive)
  }

  private var sampleValueText: String {
    switch metric {
    case .outputSpeed: return "86"
    case .totalThroughput: return "124k"
    case .costPerSec: return "$0.04"
    }
  }

  var body: some View {
    VStack(spacing: 5) {
      Group {
        switch style {
        case .led:
          LedGaugeOrbView(
            heat: heat,
            accent: accent,
            valueText: sampleValueText,
            unitText: metric.unitLabel,
            titleText: titleText,
            animating: animating,
            isActive: animating,
            intensity: intensity,
            themeID: themeID,
            level: level,
            overdrive: overdrive,
            staticPhase: staticPhase
          )
          .frame(width: previewSize, height: previewSize)
        case .needle:
          NeedleTachOrbView(
            heat: heat,
            accent: accent,
            valueText: sampleValueText,
            unitText: metric.unitLabel,
            animating: animating,
            isActive: animating,
            intensity: intensity,
            themeID: themeID,
            level: level,
            overdrive: overdrive,
            staticPhase: staticPhase
          )
          .frame(width: previewSize, height: previewSize)
        case .liquid:
          LiquidEnergyOrbView(
            heat: heat,
            accent: accent,
            valueText: sampleValueText,
            unitText: metric.unitLabel,
            animating: animating,
            isActive: animating,
            intensity: intensity,
            themeID: themeID,
            level: level,
            overdrive: overdrive,
            staticPhase: staticPhase
          )
          .frame(width: previewSize, height: previewSize)
        case .reactor:
          ReactorOrbView(
            heat: heat,
            accent: accent,
            valueText: sampleValueText,
            unitText: metric.unitLabel,
            animating: animating,
            isActive: animating,
            intensity: intensity,
            themeID: themeID,
            level: level,
            overdrive: overdrive,
            staticPhase: staticPhase
          )
          .frame(width: previewSize, height: previewSize)
        case .minimal:
          MinimalRingOrbView(
            heat: heat,
            accent: accent,
            valueText: sampleValueText,
            unitText: metric.unitLabel,
            animating: animating,
            isActive: animating,
            intensity: intensity,
            themeID: themeID,
            level: level,
            overdrive: overdrive,
            staticPhase: staticPhase
          )
          .frame(width: previewSize, height: previewSize)
        case .streetball:
          StreetballDancerView(
            heat: heat,
            accent: accent,
            valueText: sampleValueText,
            unitText: metric.unitLabel,
            animating: animating,
            isActive: true,
            intensity: intensity,
            overdrive: overdrive,
            staticPhase: staticPhase
          )
          .frame(width: previewSize, height: previewSize)
        case .character:
          characterPreview
        }
      }
      .shadow(color: accent.opacity(isDark ? 0.28 : 0.16), radius: compactCharacter ? 5 : 9, y: 2)

      if showNameplate && style != .character {
        Text(name.isEmpty ? "全部来源" : name)
          .font(.system(size: compactCharacter ? 9 : 10, weight: .semibold))
          .foregroundStyle(isDark ? Color.white.opacity(0.92) : Color(white: 0.14))
          .lineLimit(1)
          .padding(.horizontal, compactCharacter ? 7 : 10)
          .padding(.vertical, 2)
          .background(
            Capsule().fill(isDark ? Color.black.opacity(0.55) : Color(white: 0.98).opacity(0.92))
          )
          .overlay(
            Capsule().stroke(isDark ? Color.white.opacity(0.24) : accent.opacity(0.32), lineWidth: 0.7)
          )
      }
    }
    .allowsHitTesting(false)
  }

  private var characterPreview: some View {
    let orbDim = previewSize * (compactCharacter ? 0.88 : 0.96)
    let pillScale: CGFloat = compactCharacter ? 0.78 : 1.0
    let vendorColor = Color(hex: "#D97757")
    return HStack(spacing: compactCharacter ? 5 : 8) {
      VStack(alignment: .trailing, spacing: 3) {
        miniChip("性能", "1,180", vendorColor, scale: pillScale)
        if showTrafficChip {
          miniChip("↓", "12M/s", .cyan, scale: pillScale)
        } else {
          miniChip("今日", "$0.42", .orange, scale: pillScale)
        }
      }
      ZStack(alignment: .bottom) {
        Ellipse()
          .fill(RadialGradient(colors: [vendorColor.opacity(0.32), .clear], center: .center, startRadius: 2, endRadius: orbDim * 0.48))
          .frame(width: orbDim * 0.76, height: orbDim * 0.16)
        if let img = characterPreviewImage {
          Image(nsImage: img)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: orbDim, height: orbDim * 1.08)
        } else {
          VStack(spacing: 2) {
            Image(systemName: "person.crop.circle.badge.sparkles")
              .font(.system(size: orbDim * 0.36))
              .foregroundStyle(vendorColor)
            Text(characterLabel)
              .font(.system(size: max(7, 8 * pillScale), weight: .semibold))
              .foregroundStyle(isDark ? Color.white.opacity(0.88) : Color(white: 0.20))
              .lineLimit(1)
          }
          .frame(width: orbDim, height: orbDim)
          .background(Circle().fill(vendorColor.opacity(0.12)))
          .overlay(Circle().stroke(vendorColor.opacity(0.45), lineWidth: 1))
        }
      }
      VStack(alignment: .leading, spacing: 3) {
        miniChip(metric.unitLabel, sampleValueText, accent, scale: pillScale)
        if !compactCharacter {
          miniChip("称号", titleText, accent, scale: pillScale)
        }
      }
    }
    .frame(height: previewSize)
  }

  private func miniChip(_ label: String, _ value: String, _ color: Color, scale: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 0.5) {
      Text(label)
        .font(.system(size: 6.5 * scale))
        .foregroundStyle(isDark ? Color.white.opacity(0.72) : Color(white: 0.30))
        .lineLimit(1)
      Text(value)
        .font(.system(size: 8.5 * scale, weight: .bold, design: .monospaced))
        .foregroundStyle(color)
        .lineLimit(1)
    }
    .padding(.horizontal, 5 * scale)
    .padding(.vertical, 2.5 * scale)
    .background(
      RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
        .fill(isDark ? Color.black.opacity(0.55) : Color(white: 0.98).opacity(0.92))
    )
    .overlay(
      RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
        .stroke(color.opacity(0.32), lineWidth: 0.65)
    )
  }
}
