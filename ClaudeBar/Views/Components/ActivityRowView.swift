import SwiftUI

/// Single activity feed entry with timestamp, tool icon, and summary.
struct ActivityRowView: View {
    let item: ActivityItem

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: item.icon)
                .font(.caption)
                .foregroundStyle(item.isFailure ? .red : .secondary)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.summary)
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(item.isFailure ? .red : .primary)

                HStack(spacing: 4) {
                    Text(item.projectName)
                        .font(.caption2)
                        .foregroundStyle(.blue)

                    Text(item.eventType)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer()

            Text(formatTime(item.timestamp))
                .font(.system(.caption2, design: .monospaced))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(item.isFailure ? Color.red.opacity(0.05) : Color.clear)
        .cornerRadius(4)
    }

    private func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}
