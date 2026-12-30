import AppKit
import SwiftUI

struct DashboardView: View {
  @ObservedObject var hub: HubCoordinator
  @ObservedObject var settings: HubSettings
  @ObservedObject var anchor: DashboardPopoverAnchor
  @State private var showPerfDetails = false
  @State private var hoveredSparkValue: Double? = nil
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorSchemeContrast) private var contrast
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.legibilityWeight) private var legibilityWeight

  private let arrowHeight: CGFloat = 11

  init(hub: HubCoordinator, anchor: DashboardPopoverAnchor) {
    self.hub = hub
    self.settings = hub.settings
    self.anchor = anchor
  }

  private var accent: Color {
    hub.activeAgentCount > 0 || hub.smoothHeat > 0.02
      ? HeatColorPalette.color(forHeat: hub.smoothHeat, overdrive: hub.smoothOverdrive)
      : Color.accentColor
  }

  private var displayValue: String {
    switch hub.settings.metric {
    case .outputSpeed: return SpeedNumberFormatter.formatTPS(hub.outputTPS)
    case .totalThroughput: return SpeedNumberFormatter.formatTPS(hub.totalTPS)
    case .costPerSec: return hub.formatMoney(usd: hub.costPerSecUSD, perSecond: true)
    }
  }

  private var popoverShape: MenuBarPopoverShape {
    MenuBarPopoverShape(
      cornerRadius: 18,
      arrowWidth: 24,
      arrowHeight: arrowHeight,
      arrowCenterX: anchor.arrowCenterX
    )
  }

  var body: some View {
    ZStack {
      MacFrostedStage(preset: settings.blurStyle, strength: settings.blurStrength, accent: accent, heat: hub.smoothHeat)
      VStack(spacing: 0) {
        topCommandBar
          .background(Color.white.opacity(colorScheme == .dark ? 0.03 : 0.14).allowsHitTesting(false))
        MacGlassDivider()
        ScrollView(.vertical, showsIndicators: true) {
          VStack(spacing: 12) {
            heroHeader
            sparklineCard
            perfScoreCard
            sourcesSection
            activeAgentsSection
            telemetrySection
          }
          .padding(14)
        }
        MacGlassDivider()
        footerBar
          .background(Color.white.opacity(colorScheme == .dark ? 0.03 : 0.14).allowsHitTesting(false))
      }
      .padding(.top, arrowHeight)
    }
    .frame(width: 460, height: 700 + arrowHeight)
    .clipShape(popoverShape)
    .overlay(
      popoverShape
        .stroke(
          LinearGradient(
            colors: [
              Color.white.opacity(contrast == .increased ? 0.80 : (colorScheme == .dark ? 0.48 : 0.78)),
              accent.opacity(0.28),
              Color.white.opacity(colorScheme == .dark ? 0.14 : 0.24),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          ),
          lineWidth: contrast == .increased ? 1.3 : 1.0
        )
        .drawingGroup(opaque: false)
        .allowsHitTesting(false)
    )
    .preferredColorScheme(hub.settings.appearance.colorScheme)
    .onAppear { hub.isDashboardVisible = true }
    .onDisappear { hub.isDashboardVisible = false }
  }

  private var topCommandBar: some View {
    HStack(spacing: 6) {
      HStack(spacing: 6) {
        Circle()
          .fill(accent)
          .frame(width: 8, height: 8)
          .shadow(color: accent.opacity(0.8), radius: 4)
        Text("Agent Signal")
          .font(.headline)
          .foregroundStyle(.primary)
          .fixedSize(horizontal: true, vertical: false)
      }
      Spacer(minLength: 8)
      MacGlassContainer(spacing: 5) {
        HStack(spacing: 5) {
          MacCompactIconButton(systemImage: "lightbulb.led.fill", label: "显示或收起红绿灯") {
            hub.onToggleTrafficLight?()
          }
          MacCompactIconButton(
            systemImage: hub.areOrbsVisible ? "circle.inset.filled" : "circle.dashed",
            label: hub.areOrbsVisible ? "隐藏悬浮窗" : "显示悬浮窗",
            isActive: hub.areOrbsVisible,
            activeColor: accent
          ) {
            hub.onToggleOrbs?()
          }
          MacCompactIconButton(systemImage: "list.number", label: "实时排行看板") {
            hub.onToggleBoard?()
          }
          MacCompactIconButton(systemImage: "chart.bar", label: "用量历史") {
            hub.onOpenHistory?(nil)
          }
          MacCompactIconButton(systemImage: "square.and.arrow.up", label: "分享战绩") {
            hub.onOpenShare?()
          }
          MacCompactIconButton(systemImage: "gearshape", label: "设置 (⌘,)") {
            hub.onOpenSettings?()
          }
        }
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
  }

  private var heroHeader: some View {
    MacCard(
      padding: 16,
      cornerRadius: 18,
      accentBorder: hub.activeAgentCount > 0 ? accent.opacity(0.42) : nil,
      tint: hub.activeAgentCount > 0 ? accent.opacity(0.16) : Color.accentColor.opacity(0.06)
    ) {
      HStack(spacing: 16) {
        ZStack {
          Circle()
            .fill(RadialGradient(colors: [accent.opacity(hub.activeHeat > 0.1 ? 0.18 : 0.08), .clear], center: .center, startRadius: 6, endRadius: 58))
            .blur(radius: CGFloat(14 * settings.blurStrength))
            .allowsHitTesting(false)
          if hub.pulseFlash && settings.effectsPulsesEnabled {
            Circle()
              .stroke(accent.opacity(0.65), lineWidth: 2.0)
              .frame(width: 112, height: 112)
              .scaleEffect(1.16)
              .opacity(0.0)
              .animation(.easeOut(duration: 0.95), value: hub.pulseFlash)
              .allowsHitTesting(false)
          }
          if hub.recordFlash && settings.effectsPeaksEnabled {
            Circle()
              .stroke(Color(red: 1.0, green: 0.82, blue: 0.30).opacity(0.85), lineWidth: 2.5)
              .frame(width: 118, height: 118)
              .shadow(color: Color(red: 1.0, green: 0.78, blue: 0.25).opacity(0.75), radius: 10)
              .allowsHitTesting(false)
          }
          ThemeStageAnimationView(
            themeID: settings.selectedThemeID,
            level: hub.activeTitleLevel,
            heat: hub.activeHeat,
            overdrive: hub.activeOverdrive,
            accent: accent,
            intensity: hub.effectiveEffectsMultiplier(reduceMotion: reduceMotion),
            animating: !reduceMotion && settings.effectsIntensity != .off
          )
          .frame(width: 78, height: 78)
          HeroSpeedometerBezelView(
            heat: hub.activeHeat,
            overdrive: hub.activeOverdrive,
            accent: accent,
            animating: !reduceMotion && settings.effectsIntensity != .off,
            isActive: hub.activeAgentCount > 0 || hub.isPreviewingEffects
          )
          .frame(width: 116, height: 116)
        }
        .frame(width: 116, height: 116)
        .accessibilityHidden(true)

        VStack(alignment: .leading, spacing: 5) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(displayValue)
              .font(.system(size: 36, weight: legibilityWeight == .bold ? .heavy : .bold, design: .rounded))
              .monospacedDigit()
              .foregroundStyle(hub.activeAgentCount > 0 ? accent : .primary)
              .fixedSize(horizontal: true, vertical: false)
            if hub.settings.metric != .costPerSec {
              Text(hub.settings.metric.unitLabel)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: true, vertical: false)
            }
          }
          HStack(spacing: 6) {
            Text(hub.currentTitleText)
              .font(.callout.weight(.semibold))
              .foregroundStyle(hub.activeAgentCount > 0 ? accent : .secondary)
              .id(hub.currentTitleText)
              .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
              .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: hub.currentTitleText)
              .fixedSize(horizontal: true, vertical: false)

            Menu {
              ForEach(SpeedTitleTheme.builtInThemes) { t in
                Button {
                  settings.selectedThemeID = t.id
                } label: {
                  if settings.selectedThemeID == t.id {
                    Label(t.name, systemImage: "checkmark")
                  } else {
                    Text(t.name)
                  }
                }
              }
              if !settings.customThemes.isEmpty {
                Divider()
                ForEach(settings.customThemes) { t in
                  Button {
                    settings.selectedThemeID = t.id
                  } label: {
                    if settings.selectedThemeID == t.id {
                      Label(t.name, systemImage: "checkmark")
                    } else {
                      Text(t.name)
                    }
                  }
                }
              }
            } label: {
              HStack(spacing: 3) {
                Text(settings.activeTheme.name)
                  .font(.caption2.weight(.medium))
                  .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                  .font(.system(size: 8, weight: .semibold))
              }
              .foregroundStyle(.secondary)
              .padding(.horizontal, 7)
              .padding(.vertical, 2.5)
              .macLiquidGlass(cornerRadius: 7, interactive: true)
              .fixedSize(horizontal: true, vertical: false)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize(horizontal: true, vertical: false)
            .help("切换速度主题与专属动画")

            if hub.recordFlash {
              Text("今日新高")
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Color.orange.opacity(0.2)))
                .foregroundStyle(.orange)
                .fixedSize(horizontal: true, vertical: false)
            }
            if hub.estimatedShare > 0.05 {
              Text("估算 \(Int(hub.estimatedShare * 100))%")
                .font(.caption2)
                .padding(.horizontal, 6).padding(.vertical, 1)
                .background(Capsule().fill(Color.orange.opacity(0.16)))
                .foregroundStyle(.orange)
                .fixedSize(horizontal: true, vertical: false)
            }
          }
          Text("实时花费 \(hub.formatMoney(usd: hub.costPerSecUSD, perSecond: true))")
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(.secondary)
          HStack(spacing: 12) {
            Label("活跃 \(hub.activeAgentCount)", systemImage: "bolt.fill")
              .font(.caption2)
              .foregroundStyle(.secondary)
            Label("峰值 \(SpeedNumberFormatter.formatTPS(hub.dailyPeakTPS)) tok/s", systemImage: "gauge.high")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
        }
        Spacer(minLength: 0)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityLabel("当前速度 \(displayValue) \(hub.settings.metric.unitLabel)，\(hub.currentTitleText)，活跃 \(hub.activeAgentCount) 个会话")
  }

  private var sparklineCard: some View {
    MacCard(padding: 12, cornerRadius: 14) {
      VStack(alignment: .leading, spacing: 9) {
        MacSectionHeader("近 1 分钟速度曲线") {
          if let val = hoveredSparkValue {
            let text: String = {
              switch hub.settings.metric {
              case .outputSpeed, .totalThroughput: return "\(SpeedNumberFormatter.formatTPS(val)) tok/s"
              case .costPerSec: return hub.formatMoney(usd: val, perSecond: true)
              }
            }()
            Text(text)
              .font(.system(.caption2, design: .monospaced).weight(.semibold))
              .foregroundStyle(accent)
              .padding(.horizontal, 7).padding(.vertical, 2)
              .background(Capsule().fill(.ultraThinMaterial))
              .overlay(Capsule().stroke(accent.opacity(0.35), lineWidth: 0.7))
              .fixedSize(horizontal: true, vertical: false)
          }
        }
        MacGlassSegmentedControl(
          options: OrbMetricKind.allCases,
          selection: $settings.metric,
          title: { $0.title },
          accent: accent,
          compact: true
        )
        MiniAreaSparkline(
          values: hub.history1m.map {
            switch hub.settings.metric {
            case .outputSpeed: return $0.outputTPS
            case .totalThroughput: return $0.totalTPS
            case .costPerSec: return $0.costPerSecUSD
            }
          },
          color: accent,
          showGrid: true,
          interactiveHover: true,
          onHoverValue: { hoveredSparkValue = $0 }
        )
        .frame(height: 68)
      }
    }
  }

  private var perfScoreCard: some View {
    MacCard(padding: 12, cornerRadius: 14) {
      VStack(alignment: .leading, spacing: 8) {
        Button {
          withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { showPerfDetails.toggle() }
        } label: {
          HStack {
            VStack(alignment: .leading, spacing: 2) {
              Text("性能分数")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
              HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(hub.overallPerfScore?.formattedScore ?? "–")
                  .font(.title2.weight(.bold))
                  .monospacedDigit()
                  .foregroundStyle(.primary)
                Text("基准 1,000")
                  .font(.caption2)
                  .foregroundStyle(.secondary)
                if let delta = hub.overallPerfScore?.baselineDeltaPercent {
                  Text(String(format: "%+.1f%% 较14日", delta))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(delta >= 0 ? .green : .orange)
                }
              }
            }
            Spacer()
            Image(systemName: showPerfDetails ? "chevron.up" : "chevron.down")
              .font(.caption.weight(.semibold))
              .foregroundStyle(.secondary)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showPerfDetails ? "收起性能分数明细" : "展开性能分数明细")

        if showPerfDetails, let perf = hub.overallPerfScore {
          Divider().opacity(0.45)
          LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 6) {
            ForEach(perf.components) { comp in
              VStack(alignment: .leading, spacing: 2) {
                HStack {
                  Text(comp.component.title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                  Spacer()
                  if let sub = comp.subScore {
                    Text(String(format: "%.0f", sub))
                      .font(.system(.caption2, design: .monospaced))
                      .foregroundStyle(.secondary)
                  }
                }
                Text(comp.formattedMeasure)
                  .font(.system(.caption, design: .monospaced).weight(.semibold))
                  .foregroundStyle(comp.rawValue != nil ? .primary : .secondary)
              }
              .padding(.horizontal, 8).padding(.vertical, 6)
              .macLiquidGlass(cornerRadius: 9, interactive: true)
            }
          }
          Text("基于近 30 分钟最多 20 次有效响应的 7 维加权几何平均计算。")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }

  private var sourcesSection: some View {
    let visible = hub.sourceSummaries.filter { $0.detected || $0.activeAgentCount > 0 || $0.todayRequests > 0 }
    return MacCard(padding: 12, cornerRadius: 14) {
      VStack(alignment: .leading, spacing: 8) {
        MacSectionHeader("数据来源（\(visible.count)）") {
          Text("点击查看历史 · 右键更多")
            .font(.caption2)
            .foregroundStyle(.secondary.opacity(0.85))
        }
        if visible.isEmpty {
          Text("暂未检测到活跃日志，可在设置中添加自定义目录。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 4)
        } else {
          VStack(spacing: 6) {
            ForEach(visible) { item in
              Button {
                hub.onOpenHistory?(item.source)
              } label: {
                VStack(alignment: .leading, spacing: 6) {
                  HStack(spacing: 8) {
                    Circle()
                      .fill(item.source.accentColor)
                      .frame(width: 8, height: 8)
                      .shadow(color: item.source.accentColor.opacity(0.55), radius: 3)
                    Text(item.source.displayName)
                      .font(.callout.weight(.semibold))
                      .foregroundStyle(.primary)
                      .fixedSize(horizontal: true, vertical: false)
                    if item.activeAgentCount > 0 {
                      Text("\(item.activeAgentCount)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 1)
                        .background(Capsule().fill(item.source.accentColor.opacity(0.20)))
                        .foregroundStyle(item.source.accentColor)
                    }
                    Spacer(minLength: 8)
                    Text("\(SpeedNumberFormatter.formatTPS(item.outputTPS)) tok/s")
                      .font(.system(.caption, design: .monospaced).weight(.semibold))
                      .foregroundStyle(.primary)
                      .fixedSize(horizontal: true, vertical: false)
                    Text(hub.formatMoney(usd: item.todayCostUSD))
                      .font(.system(.caption, design: .monospaced))
                      .foregroundStyle(.secondary)
                      .fixedSize(horizontal: true, vertical: false)
                  }
                  if !item.quotas.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 5) {
                      ForEach(item.quotas) { q in
                        HStack(spacing: 5) {
                          Text("\(q.groupLabel == item.source.displayName ? "" : q.groupLabel + " ")\(q.windowLabel)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: true, vertical: false)
                          MacGlassProgressBar(
                            value: q.usedPercent,
                            total: 100,
                            color: q.usedPercent >= 90 ? .red : (q.usedPercent >= 70 ? .orange : item.source.accentColor),
                            height: 6
                          )
                          Text("\(Int(q.usedPercent))%")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                      }
                    }
                  }
                }
                .padding(.horizontal, 8).padding(.vertical, 7)
                .macHoverRow(cornerRadius: 9)
              }
              .buttonStyle(.plain)
              .contextMenu {
                Button("查看 \(item.source.displayName) 用量历史…") {
                  hub.onOpenHistory?(item.source)
                }
                Button("为此来源创建悬浮窗") {
                  var orb = OrbConfig(name: item.source.displayName, style: .led, metric: hub.settings.metric)
                  orb.sources = [item.source.rawValue]
                  hub.settings.orbs.append(orb)
                  if !hub.areOrbsVisible { hub.onToggleOrbs?() }
                }
                Divider()
                Button(item.enabled ? "停用此来源" : "启用此来源") {
                  if item.enabled {
                    hub.settings.enabledSources.remove(item.source.rawValue)
                  } else {
                    hub.settings.enabledSources.insert(item.source.rawValue)
                  }
                  hub.triggerScan()
                }
              }
            }
          }
        }
      }
    }
  }

  private var activeAgentsSection: some View {
    let list = hub.agents.isEmpty ? hub.standbyAgents : hub.agents
    return MacCard(padding: 12, cornerRadius: 14) {
      VStack(alignment: .leading, spacing: 8) {
        MacSectionHeader(hub.agents.isEmpty ? "今日最近活动（待机）" : "工作中会话（\(hub.agents.count)）")
        if list.isEmpty {
          Text("当前没有活跃或今日记录的会话。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .padding(.vertical, 4)
        } else {
          VStack(spacing: 6) {
            ForEach(list.prefix(10)) { agent in
              HStack(alignment: .top, spacing: 8) {
                Text(agent.source.shortBadge)
                  .font(.system(.caption2, design: .monospaced).weight(.semibold))
                  .padding(.horizontal, 6).padding(.vertical, 3)
                  .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(agent.source.accentColor.opacity(agent.isStandby ? 0.12 : 0.24)))
                  .foregroundStyle(agent.source.accentColor.opacity(agent.isStandby ? 0.72 : 1.0))
                  .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: 2) {
                  Text(agent.project.isEmpty ? agent.title : agent.project)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                  if let model = agent.model {
                    Text(model)
                      .font(.system(.caption2, design: .monospaced))
                      .foregroundStyle(.secondary)
                      .lineLimit(2)
                      .fixedSize(horizontal: false, vertical: true)
                  }
                  if agent.mode.hasVisibleBadge {
                    Text(agent.mode.badgeText)
                      .font(.caption2.weight(.semibold))
                      .padding(.horizontal, 6).padding(.vertical, 1)
                      .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                      .foregroundStyle(Color.accentColor)
                  }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                  Text("\(SpeedNumberFormatter.formatTPS(agent.outputTPS ?? 0)) tok/s")
                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                    .foregroundStyle(agent.isStandby ? .secondary : .primary)
                    .fixedSize(horizontal: true, vertical: false)
                  if let perf = agent.perfScore?.formattedScore {
                    Text("性能 \(perf)")
                      .font(.system(.caption2, design: .monospaced))
                      .foregroundStyle(.secondary)
                      .fixedSize(horizontal: true, vertical: false)
                  }
                }
              }
              .opacity(agent.isStandby ? 0.74 : 1.0)
              .padding(.horizontal, 8).padding(.vertical, 6)
              .macHoverRow(cornerRadius: 8)
              .contextMenu {
                Button("查看 \(agent.source.displayName) 用量历史…") {
                  hub.onOpenHistory?(agent.source)
                }
                if let model = agent.model {
                  Button("复制模型名") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(model, forType: .string)
                  }
                }
              }
            }
          }
        }
      }
    }
  }

  private var telemetrySection: some View {
    HStack(spacing: 10) {
      MacCard(padding: 12, cornerRadius: 14) {
        VStack(alignment: .leading, spacing: 5) {
          Text("网络流量")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
          Text("↓ \(SpeedNumberFormatter.formatBytesPerSec(hub.traffic.rxBytesPerSec))")
            .font(.system(.callout, design: .monospaced).weight(.semibold))
            .fixedSize(horizontal: true, vertical: false)
          Text("↑ \(SpeedNumberFormatter.formatBytesPerSec(hub.traffic.txBytesPerSec))")
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: true, vertical: false)
          Spacer(minLength: 2)
          Text("今日累计 \(SpeedNumberFormatter.formatBytes(hub.traffic.todayRxBytes + hub.traffic.todayTxBytes))")
            .font(.caption2)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }

      MacCard(padding: 12, cornerRadius: 14) {
        VStack(alignment: .leading, spacing: 5) {
          HStack {
            Text("CPU").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            Text(String(format: "%.0f%%", hub.systemUsage.cpuPercent))
              .font(.system(.caption, design: .monospaced).weight(.semibold))
              .foregroundStyle(hub.systemUsage.cpuPercent >= 90 ? .red : .primary)
          }
          MiniAreaSparkline(values: hub.systemUsage.cpuHistory60s, color: hub.systemUsage.cpuPercent >= 90 ? .red : Color.accentColor)
            .frame(height: 18)
          HStack {
            Text("内存").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            Spacer()
            Text(String(format: "%.0f%%", hub.systemUsage.memoryPercent))
              .font(.system(.caption, design: .monospaced).weight(.semibold))
              .foregroundStyle(hub.systemUsage.memoryPercent >= 90 ? .red : .primary)
          }
          MiniAreaSparkline(values: hub.systemUsage.memHistory60s, color: hub.systemUsage.memoryPercent >= 90 ? .red : .green)
            .frame(height: 18)
        }
      }
    }
  }

  private var footerBar: some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 2) {
        Text("今日 \(SpeedNumberFormatter.formatTokens(hub.todayTokens)) tok · \(hub.todayRequests) 次请求")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        Text("费用 \(hub.formatMoney(usd: hub.todayCostUSD)) · 输出 \(SpeedNumberFormatter.formatTokens(hub.todayOutputTokens))")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 8)
      MacGlassContainer(spacing: 6) {
        HStack(spacing: 6) {
          MacGlassActionButton(title: "设置…", systemImage: "gearshape", role: .secondary, compact: true) {
            hub.onOpenSettings?()
          }
          .help("打开设置 (⌘,)")

          MacGlassActionButton(title: "退出", role: .secondary, compact: true) {
            NSApp.terminate(nil)
          }
          .help("退出 Agent Signal (⌘Q)")
        }
        .fixedSize(horizontal: true, vertical: false)
      }
      .fixedSize(horizontal: true, vertical: false)
      .layoutPriority(2)
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
  }
}

struct MiniAreaSparkline: View {
  let values: [Double]
  let color: Color
  var showGrid: Bool = false
  var interactiveHover: Bool = false
  var onHoverValue: ((Double?) -> Void)? = nil

  @State private var hoverIndex: Int? = nil
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  private func point(at index: Int, in size: CGSize, maxVal: Double) -> CGPoint {
    let stepX = size.width / CGFloat(max(1, values.count - 1))
    let x = CGFloat(index) * stepX
    let norm = min(1, max(0, values[index] / maxVal))
    let padTop: CGFloat = 6
    let padBottom: CGFloat = 4
    let usableH = max(4, size.height - padTop - padBottom)
    let y = size.height - padBottom - CGFloat(norm) * usableH
    return CGPoint(x: x, y: y)
  }

  private func smoothCurvePath(points: [CGPoint]) -> Path {
    var path = Path()
    guard let first = points.first else { return path }
    path.move(to: first)
    guard points.count > 1 else { return path }
    for i in 1..<points.count {
      let prev = points[i - 1]
      let curr = points[i]
      let midX = (prev.x + curr.x) * 0.5
      path.addCurve(to: curr, control1: CGPoint(x: midX, y: prev.y), control2: CGPoint(x: midX, y: curr.y))
    }
    return path
  }

  var body: some View {
    GeometryReader { geo in
      let content = Canvas { context, size in
        if showGrid {
          let gridCol = Color.primary.opacity(colorScheme == .dark ? 0.09 : 0.07)
          for frac in [0.25, 0.5, 0.75] {
            let y = size.height * CGFloat(frac)
            var grid = Path()
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(grid, with: .color(gridCol), style: StrokeStyle(lineWidth: 0.7, dash: [3, 4]))
          }
        }
        guard values.count >= 2 else { return }
        let maxVal = max(1e-6, values.max() ?? 1)
        let pts = values.indices.map { point(at: $0, in: size, maxVal: maxVal) }
        let line = smoothCurvePath(points: pts)
        var fill = line
        if let last = pts.last, let first = pts.first {
          fill.addLine(to: CGPoint(x: last.x, y: size.height))
          fill.addLine(to: CGPoint(x: first.x, y: size.height))
          fill.closeSubpath()
        }

        context.fill(
          fill,
          with: .linearGradient(
            Gradient(colors: [color.opacity(0.34), color.opacity(0.08), .clear]),
            startPoint: .zero,
            endPoint: CGPoint(x: 0, y: size.height)
          )
        )

        if !reduceTransparency {
          context.drawLayer { layer in
            layer.blendMode = .plusLighter
            layer.addFilter(.blur(radius: 3.5))
            layer.stroke(line, with: .color(color.opacity(0.45)), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))
          }
        }
        context.stroke(line, with: .color(color), style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))

        // Live endpoint beacon dot when latest sample > 0
        if let last = pts.last, (values.last ?? 0) > 0 {
          if !reduceTransparency {
            context.fill(
              Path(ellipseIn: CGRect(x: last.x - 6, y: last.y - 6, width: 12, height: 12)),
              with: .radialGradient(Gradient(colors: [color.opacity(0.55), .clear]), center: last, startRadius: 0, endRadius: 6)
            )
          }
          context.fill(Path(ellipseIn: CGRect(x: last.x - 3.2, y: last.y - 3.2, width: 6.4, height: 6.4)), with: .color(color))
          context.fill(Path(ellipseIn: CGRect(x: last.x - 1.5, y: last.y - 1.5, width: 3.0, height: 3.0)), with: .color(.white))
        }

        // Hovered crosshair + glowing marker
        if let idx = hoverIndex, pts.indices.contains(idx) {
          let hp = pts[idx]
          var vLine = Path()
          vLine.move(to: CGPoint(x: hp.x, y: 0))
          vLine.addLine(to: CGPoint(x: hp.x, y: size.height))
          context.stroke(vLine, with: .color(Color.white.opacity(colorScheme == .dark ? 0.35 : 0.6)), style: StrokeStyle(lineWidth: 0.9, dash: [2, 2]))
          context.fill(Path(ellipseIn: CGRect(x: hp.x - 6, y: hp.y - 6, width: 12, height: 12)), with: .color(color.opacity(0.32)))
          context.fill(Path(ellipseIn: CGRect(x: hp.x - 3.2, y: hp.y - 3.2, width: 6.4, height: 6.4)), with: .color(.white))
          context.stroke(Path(ellipseIn: CGRect(x: hp.x - 3.2, y: hp.y - 3.2, width: 6.4, height: 6.4)), with: .color(color), lineWidth: 1.5)
        }
      }
      if interactiveHover {
        content
          .contentShape(Rectangle())
          .onContinuousHover { phase in
            switch phase {
            case .active(let loc):
              guard values.count >= 2, geo.size.width > 0 else { return }
              let frac = max(0, min(1, loc.x / geo.size.width))
              let idx = Int((frac * CGFloat(values.count - 1)).rounded())
              hoverIndex = idx
              onHoverValue?(values[idx])
            case .ended:
              hoverIndex = nil
              onHoverValue?(nil)
            }
          }
      } else {
        content.allowsHitTesting(false)
      }
    }
  }
}
