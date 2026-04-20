import SwiftUI

/// Prevents the app from quitting when the last window is closed,
/// since the menu bar icon keeps it alive.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

@main
struct ClaudeBarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @State private var appState = AppState()
    private let httpServer = HookHTTPServer()
    private let processMonitor = ProcessMonitor()
    private let fileWatcher = FileWatcher()
    private let hookRegistrar = HookRegistrar()

    var body: some Scene {
        Window("ClaudeBar", id: "main") {
            MainWindowView(appState: appState)
                .frame(
                    minWidth: 500, idealWidth: Constants.mainWindowWidth,
                    minHeight: 400, idealHeight: Constants.mainWindowHeight
                )
        }
        .defaultSize(width: Constants.mainWindowWidth, height: Constants.mainWindowHeight)

        MenuBarExtra {
            MenuBarView(appState: appState)
                .frame(width: Constants.windowWidth, height: Constants.windowHeight)
        } label: {
            Label {
                Text("ClaudeBar")
            } icon: {
                Image(systemName: menuBarIcon)
            }
        }
        .menuBarExtraStyle(.window)
    }

    private var menuBarIcon: String {
        let activeCount = appState.sessions.values.filter { $0.status == .active }.count
        if activeCount > 0 {
            return "terminal.fill"
        }
        return appState.sessions.isEmpty ? "terminal" : "terminal.fill"
    }

    init() {
        startServices()
    }

    private func startServices() {
        // Start HTTP hook server
        httpServer.start(preferredPort: Constants.defaultPort) { [appState] event in
            appState.handleHookEvent(event)
        }

        DispatchQueue.main.async { [appState, httpServer] in
            appState.serverPort = httpServer.port
            appState.serverRunning = httpServer.isRunning
        }

        // Start process monitor
        processMonitor.start { [appState] pids in
            appState.updateFromProcessMonitor(pids: pids)
        }

        // Start file watcher for stats updates
        fileWatcher.start { [appState] path in
            if path.hasSuffix("stats-cache.json") {
                if let cache = StatsReader.read() {
                    appState.updateStats(from: cache)
                }
            }
        }

        // Load initial stats
        DispatchQueue.main.async { [appState] in
            if let cache = StatsReader.read() {
                appState.updateStats(from: cache)
            }
        }

        // Check hook registration and auto-register if needed
        DispatchQueue.main.async { [appState, hookRegistrar, httpServer] in
            let port = httpServer.port
            if hookRegistrar.isRegistered(port: port) {
                appState.hooksRegistered = true
            } else {
                do {
                    try hookRegistrar.register(port: port)
                    appState.hooksRegistered = true
                } catch {
                    appState.hooksRegistered = false
                    appState.lastError = "Failed to register hooks: \(error.localizedDescription)"
                }
            }
        }
    }
}
