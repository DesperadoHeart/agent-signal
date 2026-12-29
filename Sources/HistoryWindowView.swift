import AppKit
import SwiftUI

struct HistoryWindowView: View {
  @ObservedObject var hub: HubCoordinator
  @State private var rangePreset: RangePreset = .last7
  @State private var sourceFilter: AgentSource? = nil
  @State private var metric: HistoryMetric = .outputTokens
  @State private var hoveredDay: DayBucketSummary? = nil
  @State private var customStart: Date = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date()
  @State private var customEnd: Date = Date()
  @State private var report: PeriodReportSummary? = nil
  @State private var modelSearch: String = ""

  enum RangePreset: String, CaseIterable, Identifiable {
    case today, yesterday, last7, last30, career, custom
    var id: String { rawValue }
    var title: String {
      switch self {
      case .today: return "今日"
      case .yesterday: return "昨天"
      case .last7: return "近 7 天"
      case .last30: return "近 30 天"
      case .career: return "全部生涯"
      case .custom: return "自定义"
      }
    }
  }

  enum HistoryMetric: String, CaseIterable, Identifiable {
    case outputTokens, totalTokens, cost, avgTPS, peakTPS, traffic
    var id: String { rawValue }
    var title: String {
      switch self {
      case .outputTokens: return "输出 token"
      case .totalTokens: return "总 token"
      case .cost: return "费用"
      case .avgTPS: return "均速"
      case .peakTPS: return "峰值"
      case .traffic: return "网络流量"
      }
    }
  }

  var body: some View {
    ZStack {
      MacFrostedStage(preset: hub.settings.blurStyle, strength: hub.settings.blurStrength, accent: sourceFilter?.accentColor ?? .accentColor, heat: 0.25, blendingMode: .withinWindow)
        .ignoresSafeArea(.container, edges: .top)
      VStack(spacing: 14) {
        filterStrip
        if let report {
          summaryStrip(report)
          chartSection(report)
          modelTable(report)
        }
      }
      .padding(.horizontal, 18)
      .padding(.bottom, 18)
      .padding(.top, 10)
    }
    .frame(minWidth: 860, minHeight: 580)
    .preferredColorScheme(hub.settings.appearance.colorScheme)
    .navigationTitle("用量历史")
    .searchable(text: $modelSearch, placement: .toolbar, prompt: "筛选模型或来源")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        MacGlassActionButton(title: "刷新", systemImage: "arrow.clockwise", role: .secondary, compact: true) {
          reload()
        }
        .keyboardShortcut("r", modifiers: .command)
        .help("刷新历史数据 (⌘R)")
      }
      ToolbarItem(placement: .primaryAction) {
        MacGlassActionButton(title: "导出 CSV", systemImage: "square.and.arrow.up", role: .prominent(.accentColor), compact: true) {
          exportCSV()
        }
        .keyboardShortcut("e", modifiers: .command)
        .help("导出当前区间为 CSV (⌘E)")
      }
    }
    .onAppear {
      sourceFilter = hub.historyFilterSource
      reload()
    }
    .onChange(of: hub.historyFilterSource) { next in
      sourceFilter = next
      reload()
    }
    .onChange(of: rangePreset) { _ in reload() }
    .onChange(of: sourceFilter) { _ in reload() }
    .onChange(of: customStart) { _ in if rangePreset == .custom { reload() } }
    .onChange(of: customEnd) { _ in if rangePreset == .custom { reload() } }
  }

  private var filterStrip: some View {
    MacCard(padding: 12, cornerRadius: 14, tint: (sourceFilter?.accentColor ?? .accentColor).opacity(0.08)) {
      VStack(spacing: 10) {
        HStack(spacing: 10) {
          MacGlassSegmentedControl(
            options: RangePreset.allCases,
            selection: $rangePreset,
            title: { $0.title },
            accent: sourceFilter?.accentColor ?? .accentColor,
            compact: true
          )
          Spacer(minLength: 8)
          if let report {
            Text("\(report.startDay) – \(report.endDay)")
              .font(.system(.caption2, design: .monospaced).weight(.medium))
              .foregroundStyle(.secondary)
              .padding(.horizontal, 8).padding(.vertical, 3)
              .background(Capsule().fill(Color.primary.opacity(0.06)))
              .fixedSize(horizontal: true, vertical: false)
          }
        }
        MacGlassDivider()
        HStack(spacing: 10) {
          MacGlassSegmentedControl(
            options: HistoryMetric.allCases,
            selection: $metric,
            title: { $0.title },
            accent: sourceFilter?.accentColor ?? .accentColor,
            compact: true
          )
          Spacer(minLength: 8)
          Picker("来源", selection: $sourceFilter) {
            Text("全部来源").tag(AgentSource?.none)
            ForEach(AgentSource.allCases) { s in Text(s.displayName).tag(Optional(s)) }
          }
          .labelsHidden()
          .frame(minWidth: 150, maxWidth: 200)

          if rangePreset == .custom {
            DatePicker("从", selection: $customStart, displayedComponents: .date)
              .labelsHidden()
              .fixedSize()
            Text("至").font(.caption).foregroundStyle(.secondary)
            DatePicker("到", selection: $customEnd, displayedComponents: .date)
              .labelsHidden()
              .fixedSize()
          }
        }
      }
    }
  }

  private func summaryStrip(_ report: PeriodReportSummary) -> some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 124), spacing: 10)], spacing: 10) {
      statCard("输出 token", SpeedNumberFormatter.formatTokens(report.totalOutputTokens))
      statCard("总 token", SpeedNumberFormatter.formatTokens(report.totalTokens))
      statCard("请求数", "\(report.totalRequests)")
      statCard("均速", "\(SpeedNumberFormatter.formatTPS(report.avgTPS)) tok/s")
      statCard("峰值", "\(SpeedNumberFormatter.formatTPS(report.peakTPS)) tok/s")
      statCard("API 等值费用", hub.formatMoney(usd: report.totalCostUSD))
      statCard("流量", SpeedNumberFormatter.formatBytes(report.totalRxBytes + report.totalTxBytes))
    }
  }

  private func statCard(_ label: String, _ value: String) -> some View {
    MacCard(padding: 11, cornerRadius: 12, tint: (sourceFilter?.accentColor ?? .accentColor).opacity(0.05)) {
      VStack(alignment: .leading, spacing: 3) {
        Text(label).font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: true, vertical: false)
        Text(value)
          .font(.system(.callout, design: .rounded).weight(.semibold))
          .monospacedDigit()
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private func chartSection(_ report: PeriodReportSummary) -> some View {
    let baseColor = sourceFilter?.accentColor ?? Color.accentColor
    return MacCard(padding: 14, cornerRadius: 16, tint: baseColor.opacity(0.06)) {
      VStack(alignment: .leading, spacing: 10) {
        MacSectionHeader(metric.title) {
          if let hov = hoveredDay {
            Text("\(hov.day)：\(formatValue(for: hov))")
              .font(.system(.caption, design: .monospaced).weight(.semibold))
              .foregroundStyle(baseColor)
              .padding(.horizontal, 9).padding(.vertical, 2.5)
              .background(Capsule().fill(.ultraThinMaterial))
              .overlay(Capsule().stroke(baseColor.opacity(0.4), lineWidth: 0.75))
              .fixedSize(horizontal: true, vertical: false)
          } else {
            Text("悬停柱状图查看每日数值")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
        }
        if report.dailyBuckets.isEmpty {
          Text("此时间区间内暂无历史数据。")
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, minHeight: 164, maxHeight: 164)
        } else {
          let maxVal = max(1e-6, report.dailyBuckets.map { rawValue(for: $0) }.max() ?? 1)
          ZStack(alignment: .bottom) {
            // Subtle dashed horizontal glass gridlines
            VStack(spacing: 0) {
              ForEach([1.0, 0.5, 0.0], id: \.self) { level in
                if level != 1.0 { Spacer() }
                HStack(spacing: 6) {
                  Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(height: 0.7)
                  Text(level == 0 ? "0" : "\(Int(level * 100))%")
                    .font(.system(size: 8.5, design: .monospaced))
                    .foregroundStyle(.secondary.opacity(0.65))
                    .frame(width: 28, alignment: .trailing)
                }
              }
            }
            .frame(height: 146)
            .padding(.bottom, 18)
            .allowsHitTesting(false)

            HStack(alignment: .bottom, spacing: 6) {
              ForEach(report.dailyBuckets) { bucket in
                let v = rawValue(for: bucket)
                let frac = CGFloat(max(0.03, v / maxVal))
                let isHovered = (hoveredDay?.day == bucket.day)
                let isPeak = (v > 0 && abs(v - maxVal) < 1e-6)
                let dimmed = (hoveredDay != nil && !isHovered)
                let barShape = RoundedRectangle(cornerRadius: 6, style: .continuous)
                VStack(spacing: 5) {
                  ZStack(alignment: .top) {
                    if isHovered || isPeak {
                      barShape
                        .fill((isHovered ? Color.cyan : baseColor).opacity(isHovered ? 0.42 : 0.24))
                        .blur(radius: 6)
                    }
                    barShape
                      .fill(
                        LinearGradient(
                          colors: isHovered
                            ? [Color.cyan, baseColor]
                            : [baseColor.opacity(0.92), baseColor.opacity(0.38)],
                          startPoint: .top,
                          endPoint: .bottom
                        )
                      )
                      .overlay(
                        barShape
                          .stroke(
                            LinearGradient(colors: [Color.white.opacity(isHovered ? 0.75 : 0.42), .clear], startPoint: .top, endPoint: .bottom),
                            lineWidth: 1.0
                          )
                      )
                      .overlay(alignment: .top) {
                        Capsule()
                          .fill(Color.white.opacity(isHovered ? 0.85 : 0.55))
                          .frame(height: 1.6)
                          .padding(.horizontal, 4)
                          .padding(.top, 1.5)
                      }
                  }
                  .frame(height: 142 * frac)
                  .scaleEffect(x: isHovered ? 1.04 : 1.0, y: 1.0, anchor: .bottom)
                  .opacity(dimmed ? 0.60 : 1.0)
                  .animation(.easeOut(duration: 0.16), value: hoveredDay?.day)

                  Text(String(bucket.day.suffix(5)))
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(isHovered ? .primary : .secondary)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onHover { inside in hoveredDay = inside ? bucket : nil }
              }
            }
            .padding(.trailing, 34)
            .frame(height: 168)
          }
        }
      }
    }
  }

  private func filteredModels(_ models: [ModelUsageSummary]) -> [ModelUsageSummary] {
    let q = modelSearch.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !q.isEmpty else { return models }
    return models.filter {
      $0.model.lowercased().contains(q) || $0.source.displayName.lowercased().contains(q)
    }
  }

  private func modelTable(_ report: PeriodReportSummary) -> some View {
    let rows = filteredModels(report.byModel)
    return MacCard(padding: 12, cornerRadius: 14) {
      VStack(alignment: .leading, spacing: 6) {
        MacSectionHeader("各模型汇总（\(rows.count)）")
        HStack(spacing: 8) {
          Text("来源").frame(width: 120, alignment: .leading)
          Text("模型").frame(maxWidth: .infinity, alignment: .leading)
          Text("输出").frame(width: 88, alignment: .trailing)
          Text("请求").frame(width: 60, alignment: .trailing)
          Text("均速").frame(width: 96, alignment: .trailing)
          Text("性能均分").frame(width: 76, alignment: .trailing)
          Text("费用").frame(width: 96, alignment: .trailing)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        Divider().opacity(0.45)
        ScrollView {
          VStack(spacing: 3) {
            ForEach(rows) { row in
              HStack(alignment: .top, spacing: 8) {
                HStack(spacing: 5) {
                  Circle().fill(row.source.accentColor).frame(width: 7, height: 7)
                  Text(row.source.displayName).fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 120, alignment: .leading)
                Text(row.model)
                  .font(.system(.callout, design: .monospaced))
                  .lineLimit(2)
                  .fixedSize(horizontal: false, vertical: true)
                  .frame(maxWidth: .infinity, alignment: .leading)
                Text(SpeedNumberFormatter.formatTokens(row.outputTokens)).monospacedDigit().frame(width: 88, alignment: .trailing)
                Text("\(row.requests)").monospacedDigit().frame(width: 60, alignment: .trailing)
                Text("\(SpeedNumberFormatter.formatTPS(row.avgTPS)) tok/s").monospacedDigit().frame(width: 96, alignment: .trailing)
                Text(row.avgPerfScore.map { String(format: "%.0f", $0) } ?? "–").monospacedDigit().frame(width: 76, alignment: .trailing)
                Text(hub.formatMoney(usd: row.costUSD)).monospacedDigit().frame(width: 96, alignment: .trailing)
              }
              .font(.callout)
              .padding(.horizontal, 8).padding(.vertical, 6)
              .macHoverRow(cornerRadius: 7)
              .contextMenu {
                Button("仅看 \(row.source.displayName)") { sourceFilter = row.source }
                Button("复制模型名") {
                  NSPasteboard.general.clearContents()
                  NSPasteboard.general.setString(row.model, forType: .string)
                }
              }
            }
          }
        }
      }
    }
  }

  private func rawValue(for b: DayBucketSummary) -> Double {
    switch metric {
    case .outputTokens: return Double(b.outputTokens)
    case .totalTokens: return Double(b.totalTokens)
    case .cost: return b.costUSD
    case .avgTPS: return b.avgTPS
    case .peakTPS: return b.peakTPS
    case .traffic: return Double(b.rxBytes + b.txBytes)
    }
  }

  private func formatValue(for b: DayBucketSummary) -> String {
    switch metric {
    case .outputTokens: return SpeedNumberFormatter.formatTokens(b.outputTokens)
    case .totalTokens: return SpeedNumberFormatter.formatTokens(b.totalTokens)
    case .cost: return hub.formatMoney(usd: b.costUSD)
    case .avgTPS: return "\(SpeedNumberFormatter.formatTPS(b.avgTPS)) tok/s"
    case .peakTPS: return "\(SpeedNumberFormatter.formatTPS(b.peakTPS)) tok/s"
    case .traffic: return SpeedNumberFormatter.formatBytes(b.rxBytes + b.txBytes)
    }
  }

  private func reload() {
    let cal = Calendar.current
    let now = Date()
    let startDate: Date
    let endDate: Date
    switch rangePreset {
    case .today:
      startDate = now; endDate = now
    case .yesterday:
      let y = cal.date(byAdding: .day, value: -1, to: now) ?? now
      startDate = y; endDate = y
    case .last7:
      startDate = cal.date(byAdding: .day, value: -6, to: now) ?? now; endDate = now
    case .last30:
      startDate = cal.date(byAdding: .day, value: -29, to: now) ?? now; endDate = now
    case .career:
      let first = hub.historyStore.firstUsageDay() ?? HistoryStore.dayKey(for: now)
      report = hub.historyStore.queryPeriod(startDay: first, endDay: HistoryStore.dayKey(for: now), sourceFilter: sourceFilter)
      return
    case .custom:
      startDate = min(customStart, customEnd)
      endDate = max(customStart, customEnd)
    }
    report = hub.historyStore.queryPeriod(
      startDay: HistoryStore.dayKey(for: startDate),
      endDay: HistoryStore.dayKey(for: endDate),
      sourceFilter: sourceFilter
    )
  }

  private func exportCSV() {
    guard let report else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.commaSeparatedText]
    panel.nameFieldStringValue = "codex-signal-history-\(report.startDay)-\(report.endDay).csv"
    if panel.runModal() == .OK, let url = panel.url {
      let csv = hub.historyStore.exportCSV(report: report)
      try? csv.write(to: url, atomically: true, encoding: .utf8)
    }
  }
}
