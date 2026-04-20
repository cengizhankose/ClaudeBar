import SwiftUI

/// Main popover view displayed from the menu bar.
struct MenuBarView: View {
    @Bindable var appState: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            // Header
            headerView

            Divider()

            // Tab picker
            tabPicker

            Divider()

            // Content
            Group {
                switch appState.selectedTab {
                case .sessions:
                    SessionListView(appState: appState)
                case .activity:
                    ActivityFeedView(appState: appState)
                case .stats:
                    StatsView(appState: appState)
                case .settings:
                    SettingsView(appState: appState)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .bottom) {
            if appState.lastError != nil {
                errorBanner
            }
        }
    }

    private var headerView: some View {
        HStack {
            Image(systemName: "terminal.fill")
                .foregroundStyle(.secondary)
            Text("ClaudeBar")
                .font(.headline)

            Spacer()

            let activeCount = appState.sessions.values.filter { $0.status == .active }.count
            if activeCount > 0 {
                Text("\(activeCount) active")
                    .font(.caption)
                    .foregroundStyle(.green)
            }

            if !appState.serverRunning {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                    .help("HTTP server not running")
            }

            Button {
                openWindow(id: "main")
            } label: {
                Image(systemName: "macwindow")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Open window")

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "xmark.circle")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var errorBanner: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.yellow)
                Text(appState.lastError ?? "")
                    .font(.caption)
                    .lineLimit(2)
                Spacer()
            }

            HStack(spacing: 8) {
                Button("Open Settings") {
                    appState.selectedTab = .settings
                    appState.lastError = nil
                }
                .font(.caption)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)

                Button("Dismiss") {
                    appState.lastError = nil
                }
                .font(.caption)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(.ultraThickMaterial)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.yellow.opacity(0.3), lineWidth: 1)
        )
        .cornerRadius(8)
        .padding(8)
        .shadow(radius: 4)
    }

    private var tabPicker: some View {
        HStack(spacing: 2) {
            ForEach(AppState.Tab.allCases) { tab in
                Button {
                    appState.selectedTab = tab
                } label: {
                    Label(tab.rawValue, systemImage: tab.icon)
                        .font(.caption)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                        .background(
                            appState.selectedTab == tab
                                ? Color.accentColor.opacity(0.15)
                                : Color.clear
                        )
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

}
