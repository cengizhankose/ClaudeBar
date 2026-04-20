import SwiftUI

/// Real-time scrolling feed of tool events from Claude Code.
struct ActivityFeedView: View {
    @Bindable var appState: AppState

    var body: some View {
        VStack(spacing: 0) {
            // Filter bar
            filterBar

            Divider()

            if appState.filteredActivity.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(appState.filteredActivity) { item in
                            ActivityRowView(item: item)
                        }
                    }
                    .padding(8)
                }
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(ActivityItem.Filter.allCases) { filter in
                    Button {
                        appState.activityFilter = filter
                    } label: {
                        Text(filter.rawValue)
                            .font(.caption2)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                appState.activityFilter == filter
                                    ? Color.accentColor.opacity(0.2)
                                    : Color.secondary.opacity(0.1)
                            )
                            .cornerRadius(4)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                if !appState.activityFeed.isEmpty {
                    Button("Clear") {
                        appState.activityFeed.removeAll()
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "bolt.slash")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("No Activity Yet")
                .font(.headline)
                .foregroundStyle(.secondary)

            if !appState.hooksRegistered {
                Text("Register hooks in Settings to receive events")
                    .font(.caption)
                    .foregroundStyle(.orange)
            } else {
                Text("Activity will appear here as Claude Code uses tools")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
