import SwiftUI

/// Green/yellow/gray status dot indicator.
struct StatusIndicator: View {
    let status: Status

    enum Status {
        case active
        case idle
        case unknown
        case ended

        var color: Color {
            switch self {
            case .active: return .green
            case .idle: return .yellow
            case .unknown: return .gray
            case .ended: return .gray
            }
        }
    }

    var body: some View {
        Circle()
            .fill(status.color)
            .frame(width: 8, height: 8)
            .overlay(
                Circle()
                    .fill(status.color.opacity(0.3))
                    .frame(width: 12, height: 12)
            )
    }
}
