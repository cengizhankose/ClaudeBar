import SwiftUI

/// Single session row showing project name, status, and tool count.
struct SessionRowView: View {
    let session: ClaudeSession

    var body: some View {
        HStack(spacing: 8) {
            StatusIndicator(status: mapStatus(session.status))

            VStack(alignment: .leading, spacing: 2) {
                Text(session.projectName)
                    .font(.system(.body, weight: .medium))
                    .lineLimit(1)

                HStack(spacing: 8) {
                    if let model = session.modelName {
                        Text(model)
                            .font(.caption2)
                            .foregroundStyle(.purple)
                    }

                    if let tool = session.currentTool {
                        HStack(spacing: 2) {
                            Image(systemName: "wrench")
                                .font(.caption2)
                            Text(tool)
                                .font(.caption2)
                        }
                        .foregroundStyle(.blue)
                    }

                    Text(session.cwd)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }

                if let prompt = session.lastPrompt, !prompt.isEmpty {
                    Text(prompt)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.tail)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                HStack(spacing: 6) {
                    if session.subagentCount > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.triangle.branch")
                                .font(.caption2)
                            Text("\(session.subagentCount)")
                                .font(.system(.caption, design: .rounded, weight: .medium))
                        }
                        .foregroundStyle(.orange)
                    }

                    if session.toolCallCount > 0 {
                        Text("\(session.toolCallCount)")
                            .font(.system(.caption, design: .rounded, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }

                Text(timeAgo(session.lastActivity))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.secondary.opacity(0.04))
        .cornerRadius(6)
        .opacity(session.status == .ended ? 0.5 : 1.0)
    }

    private func mapStatus(_ status: ClaudeSession.Status) -> StatusIndicator.Status {
        switch status {
        case .active: return .active
        case .idle: return .idle
        case .unknown: return .unknown
        case .ended: return .ended
        }
    }

    private func timeAgo(_ date: Date) -> String {
        let elapsed = Date().timeIntervalSince(date)
        if elapsed < 60 { return "now" }
        if elapsed < 3600 { return "\(Int(elapsed / 60))m" }
        return "\(Int(elapsed / 3600))h"
    }
}
