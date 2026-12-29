import AppKit
import SwiftUI

enum SharePeriodKind: String, CaseIterable, Identifiable {
  case day, week, month, year, career
  var id: String { rawValue }
  var title: String {
    switch self {
    case .day: return "日报"
    case .week: return "周报"
    case .month: return "月报"
    case .year: return "年报"
    case .career: return "生涯"
    }
  }
}

struct ShareTitlePool {
  static let items: [(title: String, motto: String)] = [
    ("深夜炼丹宗师", "代码未动，Token 先行。"),
    ("火箭级提示词工程师", "一轮提问，百里奔袭。"),
    ("赛博铁人", "只要窗口亮着，速度就没掉过。"),
    ("并行宇宙指挥官", "多 Agent 齐发，灵感永不排队。"),
    ("缓存艺术大师", "95% 命中率，是我对上下文的尊重。"),
    ("红线常驻选手", "别的仪表怕过热，我的表盘只怕冷场。"),
    ("光速重构客", "需求刚落下，PR 已就位。"),
    ("静默守护者", "不吵不闹，后台默默烧完一亿 Token。"),
    ("星际代码领航员", "跨过长上下文星云，直抵交付终点。"),
    ("极限吞吐冠军", "键盘只是装饰，引擎才是灵魂。"),
    ("秩序编织者", "把混乱需求拆解成一行行优雅现实。"),
    ("时间折叠术士", "别人一周的工程量，今晚灯亮之前结束。"),
    ("推理风暴眼", "思考链再长，也追不上我的执行节奏。"),
    ("破风领跑员", "在 AI 协作的赛道上始终快半拍。"),
    ("稳态推进器", "高频输出不飘，低延迟稳如老狗。"),
    ("灵感永动机", "咖啡见底了，上下文还没见底。"),
  ]
}

struct ShareStudioView: View {
  @ObservedObject var hub: HubCoordinator
  @State private var kind: SharePeriodKind = .day
  @State private var periodOffset: Int = 0
  @State private var showCost: Bool = true
  @State private var currentTitleIndex: Int = 0
  @State private var usedTitleIndices: Set<Int> = []
  @State private var statusMessage: String? = nil

  private var periodRange: (start: String, end: String, label: String) {
    let cal = Calendar.current
    let now = Date()
    switch kind {
    case .day:
      let d = cal.date(byAdding: .day, value: periodOffset, to: now) ?? now
      let key = HistoryStore.dayKey(for: d)
      let label = periodOffset == 0 ? "今日 · \(key)" : (periodOffset == -1 ? "昨日 · \(key)" : key)
      return (key, key, label)
    case .week:
      let base = cal.date(byAdding: .weekOfYear, value: periodOffset, to: now) ?? now
      let start = cal.date(from: cal.dateComponents([.yearForWeekOfYear, .weekOfYear], from: base)) ?? base
      let end = cal.date(byAdding: .day, value: 6, to: start) ?? base
      return (HistoryStore.dayKey(for: start), HistoryStore.dayKey(for: end), "\(HistoryStore.dayKey(for: start)) ~ \(HistoryStore.dayKey(for: end))")
    case .month:
      let base = cal.date(byAdding: .month, value: periodOffset, to: now) ?? now
      let comps = cal.dateComponents([.year, .month], from: base)
      let start = cal.date(from: comps) ?? base
      let range = cal.range(of: .day, in: .month, for: start) ?? 1..<31
      let end = cal.date(byAdding: .day, value: range.count - 1, to: start) ?? base
      let label = String(format: "%04d-%02d", comps.year ?? 2026, comps.month ?? 1)
      return (HistoryStore.dayKey(for: start), HistoryStore.dayKey(for: end), label)
    case .year:
      let base = cal.date(byAdding: .year, value: periodOffset, to: now) ?? now
      let year = cal.component(.year, from: base)
      return ("\(year)-01-01", "\(year)-12-31", "\(year) 年度战绩")
    case .career:
      let first = hub.historyStore.firstUsageDay() ?? HistoryStore.dayKey(for: now)
      let end = HistoryStore.dayKey(for: now)
      return (first, end, "生涯 · \(first) 至今")
    }
  }

  private var report: PeriodReportSummary {
    let r = periodRange
    return hub.historyStore.queryPeriod(startDay: r.start, endDay: r.end, sourceFilter: nil)
  }

  private var titleEntry: (title: String, motto: String) {
    ShareTitlePool.items[currentTitleIndex % ShareTitlePool.items.count]
  }

  var body: some View {
    VStack(spacing: 14) {
      MacCard(padding: 11, cornerRadius: 14, tint: Color.cyan.opacity(0.06)) {
        VStack(spacing: 9) {
          MacGlassSegmentedControl(
            options: SharePeriodKind.allCases,
            selection: $kind,
            title: { $0.title },
            accent: .cyan,
            compact: true
          )
          MacGlassDivider()
          HStack(spacing: 10) {
            if kind != .career {
              HStack(spacing: 4) {
                MacCompactIconButton(systemImage: "chevron.left", label: "上一周期") {
                  periodOffset -= 1
                }
                Text(periodRange.label)
                  .font(.system(.callout, design: .monospaced).weight(.medium))
                  .fixedSize(horizontal: true, vertical: false)
                MacCompactIconButton(systemImage: "chevron.right", label: "下一周期") {
                  periodOffset = min(0, periodOffset + 1)
                }
                .disabled(periodOffset >= 0)
                .opacity(periodOffset >= 0 ? 0.35 : 1)
              }
            } else {
              Text(periodRange.label)
                .font(.system(.callout, design: .monospaced).weight(.medium))
            }

            Spacer()
            Toggle("显示费用", isOn: $showCost)
              .toggleStyle(.switch)
              .controlSize(.small)
            MacGlassActionButton(title: "换个称号", systemImage: "dice", role: .secondary, compact: true) {
              rerollTitle()
            }
            .keyboardShortcut("r", modifiers: .command)
          }
        }
      }
      .zIndex(10)

      GeometryReader { geo in
        let cardW = min(max(280, geo.size.height * 0.8), geo.size.width * 0.92)
        let cardH = cardW * 1.25
        ZStack {
          RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(Color.cyan.opacity(0.18))
            .blur(radius: 26)
            .frame(width: cardW * 0.94, height: cardH * 0.94)
            .allowsHitTesting(false)
          ShareCardCanvasView(
            periodLabel: periodRange.label,
            kindTitle: kind.title,
            report: report,
            titleText: titleEntry.title,
            mottoText: titleEntry.motto,
            showCost: showCost,
            formatMoney: { hub.formatMoney(usd: $0) }
          )
          .frame(width: cardW, height: cardH)
          .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
              .stroke(Color.white.opacity(0.28), lineWidth: 1.0)
          )
          .shadow(color: .black.opacity(0.30), radius: 18, y: 8)
          .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }

      MacCard(padding: 10, cornerRadius: 13) {
        HStack(spacing: 10) {
          if let msg = statusMessage {
            Label(msg, systemImage: "checkmark.circle.fill")
              .font(.caption.weight(.medium))
              .foregroundStyle(.green)
          }
          Spacer()
          ShareButtonBridge(makeImage: { renderFullResImage() })
          MacGlassActionButton(title: "保存 PNG…", systemImage: "square.and.arrow.down", role: .secondary, compact: true) {
            savePNG()
          }
          .keyboardShortcut("s", modifiers: .command)
          MacGlassActionButton(title: "复制图片", systemImage: "doc.on.doc", role: .prominent(.accentColor), compact: true) {
            copyImage()
          }
          .keyboardShortcut("c", modifiers: .command)
        }
      }
    }
    .padding(.horizontal, 20)
    .padding(.bottom, 18)
    .padding(.top, 10)
    .frame(minWidth: 680, minHeight: 620)
    .background {
      MacFrostedStage(preset: hub.settings.blurStyle, strength: hub.settings.blurStrength, accent: .cyan, heat: 0.35, blendingMode: .withinWindow)
        .ignoresSafeArea(.container, edges: .top)
    }
    .preferredColorScheme(hub.settings.appearance.colorScheme)
    .navigationTitle("分享战绩")
    .onChange(of: kind) { _ in periodOffset = 0 }
    .onAppear { rerollTitle() }
  }

  private func rerollTitle() {
    let total = ShareTitlePool.items.count
    if usedTitleIndices.count >= max(1, total / 2) {
      usedTitleIndices.removeAll()
    }
    let candidates = (0..<total).filter { !usedTitleIndices.contains($0) && $0 != currentTitleIndex }
    let next = candidates.randomElement() ?? ((currentTitleIndex + 1) % total)
    currentTitleIndex = next
    usedTitleIndices.insert(next)
  }

  @MainActor private func renderFullResImage() -> NSImage? {
    let card = ShareCardCanvasView(
      periodLabel: periodRange.label,
      kindTitle: kind.title,
      report: report,
      titleText: titleEntry.title,
      mottoText: titleEntry.motto,
      showCost: showCost,
      formatMoney: { hub.formatMoney(usd: $0) }
    )
    .frame(width: 1080, height: 1350)
    let renderer = ImageRenderer(content: card)
    renderer.scale = 1.0
    return renderer.nsImage
  }

  private func copyImage() {
    guard let img = renderFullResImage() else { return }
    let pb = NSPasteboard.general
    pb.clearContents()
    pb.writeObjects([img])
    statusMessage = "已复制 1080×1350 战绩图到剪贴板"
  }

  private func savePNG() {
    guard let img = renderFullResImage(),
          let tiff = img.tiffRepresentation,
          let rep = NSBitmapImageRep(data: tiff),
          let data = rep.representation(using: .png, properties: [:]) else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.png]
    panel.nameFieldStringValue = "agent-signal-share-\(kind.rawValue).png"
    if panel.runModal() == .OK, let url = panel.url {
      try? data.write(to: url)
      statusMessage = "已保存 PNG"
    }
  }
}

private struct ShareButtonBridge: NSViewRepresentable {
  let makeImage: () -> NSImage?
  func makeNSView(context: Context) -> NSButton {
    let btn = NSButton(title: "分享…", target: context.coordinator, action: #selector(Coordinator.share(_:)))
    btn.bezelStyle = .rounded
    return btn
  }
  func updateNSView(_ nsView: NSButton, context: Context) {
    context.coordinator.makeImage = makeImage
  }
  func makeCoordinator() -> Coordinator { Coordinator(makeImage: makeImage) }
  final class Coordinator: NSObject {
    var makeImage: () -> NSImage?
    init(makeImage: @escaping () -> NSImage?) { self.makeImage = makeImage }
    @objc func share(_ sender: NSButton) {
      guard let img = makeImage() else { return }
      let picker = NSSharingServicePicker(items: [img])
      picker.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
    }
  }
}

struct ShareCardCanvasView: View {
  let periodLabel: String
  let kindTitle: String
  let report: PeriodReportSummary
  let titleText: String
  let mottoText: String
  let showCost: Bool
  let formatMoney: (Double) -> String

  private var mvpSource: AgentSource {
    report.bySource.values.max {
      $0.costUSD == $1.costUSD ? ($0.inputTokens + $0.outputTokens) < ($1.inputTokens + $1.outputTokens) : $0.costUSD < $1.costUSD
    }?.source ?? .codex
  }

  var body: some View {
    GeometryReader { geo in
      let scale = geo.size.width / 360.0
      ZStack {
        LinearGradient(
          colors: [Color(red: 0.04, green: 0.06, blue: 0.11), Color(red: 0.08, green: 0.09, blue: 0.16)],
          startPoint: .topLeading, endPoint: .bottomTrailing
        )
        // Ambient glow strictly non-hit-testing
        Circle()
          .fill(mvpSource.accentColor.opacity(0.28))
          .frame(width: 260 * scale, height: 260 * scale)
          .blur(radius: 50 * scale)
          .offset(x: 90 * scale, y: -120 * scale)
          .allowsHitTesting(false)

        VStack(alignment: .leading, spacing: 14 * scale) {
          HStack {
            VStack(alignment: .leading, spacing: 2 * scale) {
              Text("AGENT SIGNAL · \(kindTitle)")
                .font(.system(size: 11 * scale, weight: .bold, design: .monospaced))
                .foregroundStyle(.cyan)
              Text(periodLabel)
                .font(.system(size: 10 * scale, design: .monospaced))
                .foregroundStyle(.white.opacity(0.65))
            }
            Spacer()
            Text("MVP · \(mvpSource.displayName)")
              .font(.system(size: 10 * scale, weight: .bold))
              .padding(.horizontal, 8 * scale).padding(.vertical, 3 * scale)
              .background(Capsule().fill(mvpSource.accentColor.opacity(0.25)))
              .foregroundStyle(mvpSource.accentColor)
          }

          VStack(alignment: .leading, spacing: 4 * scale) {
            Text(titleText)
              .font(.system(size: 24 * scale, weight: .black))
              .foregroundStyle(.white)
            Text("「\(mottoText)」")
              .font(.system(size: 11 * scale))
              .foregroundStyle(.white.opacity(0.75))
          }

          VStack(alignment: .leading, spacing: 2 * scale) {
            Text("总 TOKEN 吞吐")
              .font(.system(size: 9.5 * scale, weight: .semibold))
              .foregroundStyle(.white.opacity(0.6))
            Text(SpeedNumberFormatter.formatTokens(report.totalTokens))
              .font(.system(size: 38 * scale, weight: .black, design: .rounded))
              .foregroundStyle(mvpSource.accentColor)
            Text("\(report.totalTokens) tokens")
              .font(.system(size: 9 * scale, design: .monospaced))
              .foregroundStyle(.white.opacity(0.5))
          }

          HStack(spacing: 10 * scale) {
            metricBox("均速", "\(SpeedNumberFormatter.formatTPS(report.avgTPS)) tok/s", scale: scale)
            metricBox("请求数", "\(report.totalRequests)", scale: scale)
            metricBox("活跃天数", "\(report.activeDays) 天", scale: scale)
          }
          if showCost {
            metricBox("API 等值费用", formatMoney(report.totalCostUSD), scale: scale)
          }

          Divider().background(Color.white.opacity(0.15))

          VStack(alignment: .leading, spacing: 5 * scale) {
            Text("各来源占比")
              .font(.system(size: 9.5 * scale, weight: .semibold))
              .foregroundStyle(.white.opacity(0.6))
            let topSources = report.bySource.values.sorted { ($0.inputTokens + $0.outputTokens) > ($1.inputTokens + $1.outputTokens) }.prefix(5)
            ForEach(Array(topSources), id: \.source.id) { item in
              HStack {
                Circle().fill(item.source.accentColor).frame(width: 6 * scale, height: 6 * scale)
                Text(item.source.displayName).font(.system(size: 10.5 * scale, weight: .medium)).foregroundStyle(.white)
                Spacer()
                Text(SpeedNumberFormatter.formatTokens(item.inputTokens + item.outputTokens))
                  .font(.system(size: 10.5 * scale, design: .monospaced)).foregroundStyle(.white.opacity(0.85))
                if showCost {
                  Text(formatMoney(item.costUSD))
                    .font(.system(size: 9.5 * scale, design: .monospaced)).foregroundStyle(.white.opacity(0.6))
                    .frame(width: 58 * scale, alignment: .trailing)
                }
              }
            }
          }

          Spacer()
          HStack {
            Text("本地统计生成 · 不含对话内容与项目路径")
              .font(.system(size: 8.5 * scale))
              .foregroundStyle(.white.opacity(0.45))
            Spacer()
          }
        }
        .padding(22 * scale)
      }
      .clipped()
    }
  }

  private func metricBox(_ label: String, _ value: String, scale: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: 2 * scale) {
      Text(label).font(.system(size: 8.5 * scale)).foregroundStyle(.white.opacity(0.6))
      Text(value).font(.system(size: 13 * scale, weight: .bold, design: .monospaced)).foregroundStyle(.white)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(8 * scale)
    .background(RoundedRectangle(cornerRadius: 8 * scale).fill(Color.white.opacity(0.07)))
  }
}
