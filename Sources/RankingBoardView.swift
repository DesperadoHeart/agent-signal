import AppKit
import SwiftUI

struct RankingBoardView: View {
  @ObservedObject var hub: HubCoordinator
  var onClose: () -> Void = {}
  @Environment(\.colorSchemeContrast) private var contrast

  private var accent: Color {
    hub.activeAgentCount > 0
      ? HeatColorPalette.color(forHeat: hub.smoothHeat, overdrive: hub.smoothOverdrive)
      : Color.accentColor
  }

  private var displayedAgents: [AgentLiveSnapshot] {
    hub.agents.isEmpty ? hub.standbyAgents : hub.agents
  }

  var body: some View {
    ZStack {
      MacFrostedStage(preset: hub.settings.blurStyle, strength: hub.settings.blurStrength, accent: accent, heat: hub.smoothHeat)
      VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 8) {
          Text(hub.agents.isEmpty ? "排行看板 · 待机" : "实时排行看板")
            .font(.headline)
            .fixedSize(horizontal: true, vertical: false)
          if let score = hub.overallPerfScore?.formattedScore {
            Text("性能 \(score)")
              .font(.system(.caption2, design: .monospaced).weight(.semibold))
              .padding(.horizontal, 7).padding(.vertical, 2)
              .background(Capsule().fill(Color.accentColor.opacity(0.18)))
              .foregroundStyle(Color.accentColor)
              .fixedSize(horizontal: true, vertical: false)
          }
          Spacer()
          MacCompactIconButton(systemImage: "xmark", label: "关闭看板") {
            onClose()
          }
        }
        MacGlassDivider()

        if displayedAgents.isEmpty {
          VStack(spacing: 8) {
            Image(systemName: "chart.bar.doc.horizontal")
              .font(.system(size: 28, weight: .ultraLight))
              .foregroundStyle(.secondary)
            Text("暂无活跃或今日记录的 Agent")
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          let maxTPS = max(10.0, displayedAgents.compactMap(\.outputTPS).max() ?? 10.0)
          ScrollView {
            VStack(spacing: 7) {
              ForEach(Array(displayedAgents.enumerated()), id: \.element.id) { index, agent in
                let barColor = agent.isStandby
                  ? Color.secondary
                  : HeatColorPalette.color(forHeat: SpeedHeatSpring.rawHeat(value: agent.outputTPS ?? 0, redline: hub.settings.currentRedline(for: .outputSpeed)))
                MacCard(padding: 10, cornerRadius: 12, tint: agent.isStandby ? nil : agent.source.accentColor.opacity(0.09)) {
                  VStack(spacing: 6) {
                    HStack(alignment: .top, spacing: 8) {
                      rankMedal(index: index, isStandby: agent.isStandby)
                      Circle()
                        .fill(agent.source.accentColor)
                        .frame(width: 8, height: 8)
                        .shadow(color: agent.source.accentColor.opacity(0.6), radius: 3)
                        .padding(.top, 5)
                      VStack(alignment: .leading, spacing: 2) {
                        Text(agent.project.isEmpty ? agent.source.displayName : agent.project)
                          .font(.callout.weight(.semibold))
                          .lineLimit(2)
                          .fixedSize(horizontal: false, vertical: true)
                        Text("\(agent.source.displayName)\(agent.model.map { " · \($0)" } ?? "")")
                          .font(.system(.caption2, design: .monospaced))
                          .foregroundStyle(.secondary)
                          .lineLimit(2)
                          .fixedSize(horizontal: false, vertical: true)
                        if agent.mode.hasVisibleBadge {
                          Text(agent.mode.badgeText)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 5).padding(.vertical, 1)
                            .background(Capsule().fill(Color.accentColor.opacity(0.16)))
                            .foregroundStyle(Color.accentColor)
                        }
                      }
                      Spacer(minLength: 8)
                      VStack(alignment: .trailing, spacing: 2) {
                        Text("\(SpeedNumberFormatter.formatTPS(agent.outputTPS ?? 0)) tok/s")
                          .font(.system(.caption, design: .monospaced).weight(.bold))
                          .foregroundStyle(barColor)
                          .fixedSize(horizontal: true, vertical: false)
                        if let perf = agent.perfScore?.formattedScore {
                          Text("性能 \(perf)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: true, vertical: false)
                        }
                      }
                    }
                    if !agent.isStandby, let tps = agent.outputTPS, tps > 0 {
                      MacGlassProgressBar(value: tps, total: maxTPS, color: barColor, height: 4.5)
                    }
                  }
                }
                .opacity(agent.isStandby ? 0.76 : 1.0)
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
      .padding(14)
    }
    .frame(width: 430, height: 380)
    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .stroke(
          LinearGradient(
            colors: [
              Color.white.opacity(contrast == .increased ? 0.75 : 0.48),
              accent.opacity(0.28),
              Color.white.opacity(0.14),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
          ),
          lineWidth: contrast == .increased ? 1.25 : 1.0
        )
        .allowsHitTesting(false)
    )
    .preferredColorScheme(hub.settings.appearance.colorScheme)
  }

  private func rankMedal(index: Int, isStandby: Bool) -> some View {
    let col: Color = isStandby ? .secondary : (index == 0 ? Color(hex: "#F5C469") : (index == 1 ? Color(hex: "#CBD5E1") : (index == 2 ? Color(hex: "#D99B72") : .secondary)))
    return Text("#\(index + 1)")
      .font(.system(size: 10.5, weight: .bold, design: .monospaced))
      .foregroundStyle(isStandby || index > 2 ? .secondary : col)
      .frame(width: 28, height: 20)
      .background(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .fill(isStandby || index > 2 ? Color.primary.opacity(0.06) : col.opacity(0.20))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 6, style: .continuous)
          .stroke(isStandby || index > 2 ? Color.white.opacity(0.10) : col.opacity(0.45), lineWidth: 0.7)
      )
  }
}
