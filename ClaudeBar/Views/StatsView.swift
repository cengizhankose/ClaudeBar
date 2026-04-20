import SwiftUI

/// Usage statistics display from stats-cache.json.
struct StatsView: View {
    @Bindable var appState: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Summary cards
                summaryCards

                Divider()

                // Daily activity chart
                if !appState.dailyStats.isEmpty {
                    dailyChart
                }
            }
            .padding(12)
        }
    }

    private var summaryCards: some View {
        HStack(spacing: 12) {
            StatCard(
                title: "Messages",
                value: formatNumber(appState.totalMessages),
                icon: "message",
                color: .blue
            )
            StatCard(
                title: "Sessions",
                value: formatNumber(appState.totalSessions),
                icon: "terminal",
                color: .green
            )
            StatCard(
                title: "Tool Calls",
                value: formatNumber(appState.totalToolCalls),
                icon: "wrench",
                color: .orange
            )
        }
    }

    private var dailyChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Last 14 Days")
                .font(.headline)
                .foregroundStyle(.secondary)

            let recent = Array(appState.dailyStats.sorted { $0.date > $1.date }.prefix(14).reversed())
            let maxMessages = recent.map(\.messageCount).max() ?? 1

            HStack(alignment: .bottom, spacing: 3) {
                ForEach(recent) { day in
                    VStack(spacing: 2) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color.accentColor.opacity(0.7))
                            .frame(
                                width: 18,
                                height: max(4, CGFloat(day.messageCount) / CGFloat(maxMessages) * 120)
                            )

                        Text(day.shortLabel)
                            .font(.system(size: 7))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(-45))
                            .fixedSize()
                    }
                    .help("\(day.date)\n\(day.messageCount) messages\n\(day.sessionCount) sessions\n\(day.toolCallCount) tools")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
        }
    }

    private func formatNumber(_ n: Int) -> String {
        if n >= 1_000_000 {
            return String(format: "%.1fM", Double(n) / 1_000_000)
        } else if n >= 1_000 {
            return String(format: "%.1fK", Double(n) / 1_000)
        }
        return "\(n)"
    }
}

private struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(color)
            Text(value)
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(color.opacity(0.05))
        .cornerRadius(8)
    }
}
