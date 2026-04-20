import SwiftUI

/// Desktop window view with sidebar navigation.
struct MainWindowView: View {
    @Bindable var appState: AppState
    @State private var selection: AppState.Tab = .sessions

    var body: some View {
        NavigationSplitView {
            List(AppState.Tab.allCases, selection: $selection) { tab in
                Label(tab.rawValue, systemImage: tab.icon)
                    .tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
        } detail: {
            Group {
                switch selection {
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
        .toolbar {
            ToolbarItem(placement: .automatic) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(appState.serverRunning ? .green : .red)
                        .frame(width: 8, height: 8)
                        .help(appState.serverRunning ? "Hook server running on port \(appState.serverPort)" : "Hook server not running")

                    let activeCount = appState.sessions.values.filter { $0.status == .active }.count
                    if activeCount > 0 {
                        Text("\(activeCount) active")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
            }
        }
    }
}
