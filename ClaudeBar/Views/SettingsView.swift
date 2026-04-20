import SwiftUI
import ServiceManagement

/// Hook management and app configuration.
struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var showDeregisterConfirm = false

    private let hookRegistrar = HookRegistrar()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                // Server status
                serverStatusSection

                Divider()

                // Hook management
                hookSection

                Divider()

                // Launch at login
                launchSection

                Divider()

                // About
                aboutSection
            }
            .padding(12)
        }
    }

    private var serverStatusSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("HTTP Server", systemImage: "network")
                .font(.headline)

            HStack {
                StatusIndicator(status: appState.serverRunning ? .active : .unknown)
                Text(appState.serverRunning ? "Listening on port \(appState.serverPort)" : "Not running")
                    .font(.caption)
                Spacer()
            }
        }
    }

    private var hookSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Claude Code Hooks", systemImage: "link")
                .font(.headline)

            HStack {
                StatusIndicator(status: appState.hooksRegistered ? .active : .unknown)
                Text(appState.hooksRegistered ? "Hooks registered" : "Hooks not registered")
                    .font(.caption)
                Spacer()
            }

            if appState.hooksRegistered {
                Button("Deregister Hooks") {
                    showDeregisterConfirm = true
                }
                .font(.caption)
            } else {
                Button("Register Hooks") {
                    registerHooks()
                }
                .font(.caption)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }

            Text("Hooks are added to ~/.claude/settings.json. Existing hooks (sounds, etc.) are preserved.")
                .font(.caption2)
                .foregroundStyle(.tertiary)

            Text("Note: Running Claude sessions must be restarted or run /hooks to pick up changes.")
                .font(.caption2)
                .foregroundStyle(.orange)
        }
        .alert("Deregister Hooks?", isPresented: $showDeregisterConfirm) {
            Button("Deregister", role: .destructive) {
                deregisterHooks()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes only ClaudeBar hook entries. Your other hooks are preserved.")
        }
    }

    private var launchSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Startup", systemImage: "power")
                .font(.headline)

            Toggle("Launch at Login", isOn: Binding(
                get: { SMAppService.mainApp.status == .enabled },
                set: { newValue in
                    do {
                        if newValue {
                            try SMAppService.mainApp.register()
                        } else {
                            try SMAppService.mainApp.unregister()
                        }
                    } catch {
                        appState.lastError = "Launch at login error: \(error.localizedDescription)"
                    }
                }
            ))
            .font(.caption)
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("ClaudeBar")
                .font(.headline)
            Text("Menu bar monitor for Claude Code sessions")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text("Monitors ~/.claude/ and receives HTTP hook events")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
    }

    private func registerHooks() {
        do {
            try hookRegistrar.register(port: appState.serverPort)
            appState.hooksRegistered = true
        } catch {
            appState.lastError = "Failed to register: \(error.localizedDescription)"
        }
    }

    private func deregisterHooks() {
        do {
            try hookRegistrar.deregister()
            appState.hooksRegistered = false
        } catch {
            appState.lastError = "Failed to deregister: \(error.localizedDescription)"
        }
    }
}
