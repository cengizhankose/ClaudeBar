import SwiftUI

/// List of active Claude Code sessions with context menus.
struct SessionListView: View {
    @Bindable var appState: AppState

    var body: some View {
        if appState.sessions.isEmpty {
            emptyState
        } else {
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(appState.sortedSessions, id: \.id) { session in
                        SessionRowView(session: session)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                focusWeztermPane(for: session)
                            }
                            .contextMenu {
                                sessionContextMenu(for: session)
                            }
                    }
                }
                .padding(8)
            }
            .safeAreaInset(edge: .bottom) {
                if appState.sessions.values.contains(where: { $0.status == .ended }) {
                    HStack {
                        Spacer()
                        Button("Clear Ended") {
                            appState.clearEndedSessions()
                        }
                        .font(.caption)
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.vertical, 6)
                    .background(.bar)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "terminal")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("No Claude Sessions")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Start Claude Code in any project to see it here")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)

            if !appState.hooksRegistered {
                Divider().padding(.horizontal, 40)
                Text("Register hooks in Settings to get real-time updates")
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    @ViewBuilder
    private func sessionContextMenu(for session: ClaudeSession) -> some View {
        Button("Focus in WezTerm") {
            focusWeztermPane(for: session)
        }
        Divider()
        Button("Open Terminal Here") {
            openTerminal(at: session.cwd)
        }
        Button("Open in VS Code") {
            openEditor(at: session.cwd, editor: "code")
        }
        Button("Open in Cursor") {
            openEditor(at: session.cwd, editor: "cursor")
        }
        Divider()
        Button("Copy Path") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(session.cwd, forType: .string)
        }
        Button("Reveal in Finder") {
            NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: session.cwd)
        }
    }

    private func openTerminal(at path: String) {
        let script = """
        tell application "Terminal"
            do script "cd \(path.replacingOccurrences(of: "\"", with: "\\\""))"
            activate
        end tell
        """
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }

    private func openEditor(at path: String, editor: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-a", editor, path]
        try? process.run()
    }

    private func focusWeztermPane(for session: ClaudeSession) {
        Task.detached {
            let panes = WeztermHelper.listPanes()
            guard !panes.isEmpty else { return }

            guard let pane = WeztermHelper.findPane(for: session, in: panes) else { return }

            // 1. Mux-level: activate the correct tab and pane
            WeztermHelper.run(["cli", "activate-tab", "--tab-id", "\(pane.tab_id)"])
            WeztermHelper.run(["cli", "activate-pane", "--pane-id", "\(pane.pane_id)"])

            // 2. Workspace slot (alphabetical, 1-based, matches CMD+CTRL+N)
            let workspaces = Set(panes.map(\.workspace)).sorted()
            let slot = workspaces.firstIndex(of: pane.workspace).map { $0 + 1 } ?? 0

            // 3. Focus WezTerm + switch workspace via JXA subprocess
            if slot >= 1, slot <= 7 {
                WeztermHelper.focusAndSwitchWorkspace(slot: slot)
            }
        }
    }
}

// MARK: - WezTerm Helpers

private struct WeztermPane: Decodable {
    let window_id: Int
    let tab_id: Int
    let pane_id: Int
    let workspace: String
    let cwd: String
    let is_active: Bool
    let tty_name: String
}

private enum WeztermHelper {

    /// Find the best WezTerm pane for a session using multiple strategies.
    ///
    /// Strategy order:
    /// 1. TTY match (exact, 1:1 — only when session has a real PID)
    /// 2. CWD ancestor match (session's cwd is inside a pane's cwd — pick longest match)
    static func findPane(for session: ClaudeSession, in panes: [WeztermPane]) -> WeztermPane? {
        // Strategy 1: TTY match — exact and unambiguous
        if session.pid > 0, let tty = lookupTTY(pid: session.pid) {
            if let match = panes.first(where: { $0.tty_name == tty }) {
                return match
            }
        }

        // Strategy 2: CWD ancestor match — session cwd is inside pane cwd
        // Pick the pane with the longest matching cwd (most specific ancestor).
        // e.g. session="/foo/bar/ios" matches pane="/foo/bar" over pane="/foo"
        let sessionCwd = session.cwd
        var bestMatch: WeztermPane?
        var bestLength = 0

        for pane in panes {
            guard let url = URL(string: pane.cwd) else { continue }
            let panePath = url.path

            // Session cwd must start with the pane path (ancestor match)
            // Require boundary: either exact or followed by "/"
            guard sessionCwd == panePath ||
                  sessionCwd.hasPrefix(panePath + "/") else { continue }

            if panePath.count > bestLength {
                bestLength = panePath.count
                bestMatch = pane
            } else if panePath.count == bestLength, pane.is_active, !(bestMatch?.is_active ?? false) {
                // Same specificity: prefer active pane
                bestMatch = pane
            }
        }

        return bestMatch
    }

    /// List all WezTerm panes via CLI.
    static func listPanes() -> [WeztermPane] {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: Constants.weztermCLI)
        process.arguments = ["cli", "list", "--format", "json"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        return (try? JSONDecoder().decode([WeztermPane].self, from: data)) ?? []
    }

    /// Look up the controlling TTY of a process, returned as `/dev/ttysNNN`.
    static func lookupTTY(pid: Int32) -> String? {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-p", "\(pid)", "-o", "tty="]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty, raw != "??" else {
            return nil
        }

        return raw.hasPrefix("/dev/") ? raw : "/dev/\(raw)"
    }

    /// Run a wezterm CLI command.
    @discardableResult
    static func run(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Constants.weztermCLI)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// Focus WezTerm and switch workspace via JXA (JavaScript for Automation).
    /// Runs as a subprocess (osascript) which has its own accessibility context,
    /// avoiding CGEvent issues from within a menu bar app process.
    static func focusAndSwitchWorkspace(slot: Int) {
        let keyCodes: [Int: String] = [
            1: "0x12", 2: "0x13", 3: "0x14", 4: "0x15",
            5: "0x17", 6: "0x16", 7: "0x1A",
        ]
        guard let hex = keyCodes[slot] else { return }

        let jxa = """
        ObjC.import("Cocoa");
        ObjC.import("CoreGraphics");
        var apps = $.NSRunningApplication.runningApplicationsWithBundleIdentifier("com.github.wez.wezterm");
        if (apps.count > 0) { apps.objectAtIndex(0).activateWithOptions(0); }
        $.NSThread.sleepForTimeInterval(0.3);
        var kd = $.CGEventCreateKeyboardEvent(null, \(hex), true);
        var ku = $.CGEventCreateKeyboardEvent(null, \(hex), false);
        var f = (1 << 20) | (1 << 18);
        $.CGEventSetFlags(kd, f);
        $.CGEventSetFlags(ku, f);
        $.CGEventPost(1, kd);
        $.CGEventPost(1, ku);
        $.NSThread.sleepForTimeInterval(0.1);
        """

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", jxa]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        try? process.run()
        // Don't wait — runs async, takes ~400ms
    }
}
