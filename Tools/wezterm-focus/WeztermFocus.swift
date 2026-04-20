// WeztermFocus.swift — Reusable SDK for WezTerm pane focus and workspace switching.
//
// Provides:
//   - Pane discovery via `wezterm cli list`
//   - Pane matching by TTY, CWD (ancestor), or pane ID
//   - Mux-level tab/pane activation
//   - GUI-level workspace switching via JXA (osascript) subprocess
//
// Designed to work from any context: standalone CLI, menu bar app, or agent process.

import Foundation

// MARK: - Configuration

public struct WeztermConfig {
    public var cliPath: String
    public var workspaceSwitchDelay: TimeInterval
    public var postKeystrokeDelay: TimeInterval
    public var verbose: Bool

    public init(
        cliPath: String = "/Applications/WezTerm.app/Contents/MacOS/wezterm",
        workspaceSwitchDelay: TimeInterval = 0.5,
        postKeystrokeDelay: TimeInterval = 0.2,
        verbose: Bool = false
    ) {
        self.cliPath = cliPath
        self.workspaceSwitchDelay = workspaceSwitchDelay
        self.postKeystrokeDelay = postKeystrokeDelay
        self.verbose = verbose
    }
}

// MARK: - Models

public struct WeztermPane: Decodable, CustomStringConvertible {
    public let window_id: Int
    public let tab_id: Int
    public let pane_id: Int
    public let workspace: String
    public let cwd: String          // URL: file://hostname/path
    public let is_active: Bool
    public let tty_name: String
    public let title: String

    /// Filesystem path extracted from the file:// URL cwd.
    public var cwdPath: String {
        if let url = URL(string: cwd) {
            return url.path
        }
        // Fallback: manually strip scheme+host
        if let range = cwd.range(of: "//") {
            let afterScheme = cwd[range.upperBound...]
            if let slashIdx = afterScheme.firstIndex(of: "/") {
                return String(afterScheme[slashIdx...])
            }
        }
        return cwd
    }

    public var description: String {
        "Pane(\(pane_id), tab=\(tab_id), ws=\"\(workspace)\", cwd=\"\(cwdPath)\", tty=\(tty_name), active=\(is_active))"
    }
}

// MARK: - Result Types

public struct FocusResult {
    public let success: Bool
    public let pane: WeztermPane?
    public let steps: [StepResult]
    public let error: String?

    public struct StepResult {
        public let name: String
        public let success: Bool
        public let detail: String
    }
}

// MARK: - WeztermFocus SDK

public final class WeztermFocus {
    public let config: WeztermConfig
    private let log: (String) -> Void

    public init(config: WeztermConfig = WeztermConfig()) {
        self.config = config
        self.log = config.verbose ? { msg in print("[wezterm-focus] \(msg)") } : { _ in }
    }

    // MARK: - Pane Discovery

    /// List all WezTerm panes.
    public func listPanes() -> [WeztermPane] {
        let result = runProcess(config.cliPath, arguments: ["cli", "list", "--format", "json"])
        guard result.exitCode == 0 else {
            log("wezterm cli list failed (exit \(result.exitCode)): \(result.stderr)")
            return []
        }
        guard let data = result.stdout.data(using: .utf8) else { return [] }
        do {
            return try JSONDecoder().decode([WeztermPane].self, from: data)
        } catch {
            log("JSON decode failed: \(error)")
            return []
        }
    }

    /// Compute workspace → slot mapping (alphabetical sort, 1-indexed).
    public func workspaceSlots(from panes: [WeztermPane]) -> [(slot: Int, name: String)] {
        Set(panes.map(\.workspace)).sorted().enumerated().map { (slot: $0.offset + 1, name: $0.element) }
    }

    // MARK: - Pane Matching

    /// Find a pane by its TTY device path.
    public func findPane(byTTY tty: String, in panes: [WeztermPane]) -> WeztermPane? {
        panes.first { $0.tty_name == tty }
    }

    /// Find the best pane for a CWD using ancestor matching (longest prefix wins).
    /// If `sessionCwd` is `/foo/bar/ios`, matches pane with `/foo/bar` over `/foo`.
    /// Ties broken by `is_active`.
    public func findPane(byCWD sessionCwd: String, in panes: [WeztermPane]) -> WeztermPane? {
        var bestMatch: WeztermPane?
        var bestLength = 0

        for pane in panes {
            let panePath = pane.cwdPath

            // Ancestor or exact match with boundary check
            guard sessionCwd == panePath ||
                  sessionCwd.hasPrefix(panePath + "/") else { continue }

            if panePath.count > bestLength {
                bestLength = panePath.count
                bestMatch = pane
            } else if panePath.count == bestLength, pane.is_active, !(bestMatch?.is_active ?? false) {
                bestMatch = pane
            }
        }

        return bestMatch
    }

    /// Find a pane for a process using TTY lookup (exact) then CWD fallback (ancestor).
    public func findPane(forPID pid: Int32, cwd: String, in panes: [WeztermPane]) -> WeztermPane? {
        // Strategy 1: TTY match — exact and unambiguous
        if pid > 0, let tty = lookupTTY(pid: pid) {
            log("PID \(pid) → TTY \(tty)")
            if let match = findPane(byTTY: tty, in: panes) {
                log("TTY match: \(match)")
                return match
            }
            log("No TTY match found")
        }

        // Strategy 2: CWD ancestor match
        log("Trying CWD ancestor match for \(cwd)")
        let match = findPane(byCWD: cwd, in: panes)
        if let m = match {
            log("CWD match: \(m)")
        } else {
            log("No CWD match found")
        }
        return match
    }

    // MARK: - Focus Operations

    /// Full focus: activate mux tab+pane, then switch GUI workspace.
    /// This is the main entry point for focusing a pane.
    @discardableResult
    public func focus(pane: WeztermPane, allPanes: [WeztermPane]) -> FocusResult {
        var steps: [FocusResult.StepResult] = []

        log("Focusing: \(pane)")

        // Step 1: Mux-level tab activation
        let tabResult = runProcess(config.cliPath,
                                   arguments: ["cli", "activate-tab", "--tab-id", "\(pane.tab_id)"])
        let tabOk = tabResult.exitCode == 0
        steps.append(.init(name: "activate-tab", success: tabOk,
                          detail: tabOk ? "tab \(pane.tab_id)" : "exit \(tabResult.exitCode): \(tabResult.stderr)"))
        log("activate-tab \(pane.tab_id): \(tabOk ? "OK" : "FAIL")")

        // Step 2: Mux-level pane activation
        let paneResult = runProcess(config.cliPath,
                                    arguments: ["cli", "activate-pane", "--pane-id", "\(pane.pane_id)"])
        let paneOk = paneResult.exitCode == 0
        steps.append(.init(name: "activate-pane", success: paneOk,
                          detail: paneOk ? "pane \(pane.pane_id)" : "exit \(paneResult.exitCode): \(paneResult.stderr)"))
        log("activate-pane \(pane.pane_id): \(paneOk ? "OK" : "FAIL")")

        // Step 3: Compute workspace slot
        let slots = workspaceSlots(from: allPanes)
        guard let slot = slots.first(where: { $0.name == pane.workspace })?.slot else {
            let err = "Workspace \"\(pane.workspace)\" not found in slots"
            log(err)
            steps.append(.init(name: "workspace-slot", success: false, detail: err))
            return FocusResult(success: false, pane: pane, steps: steps, error: err)
        }
        steps.append(.init(name: "workspace-slot", success: true,
                          detail: "\"\(pane.workspace)\" → slot \(slot)"))
        log("Workspace \"\(pane.workspace)\" → slot \(slot)")

        guard slot >= 1, slot <= 7 else {
            let err = "Slot \(slot) out of range 1-7"
            steps.append(.init(name: "workspace-switch", success: false, detail: err))
            return FocusResult(success: false, pane: pane, steps: steps, error: err)
        }

        // Step 4: Focus WezTerm GUI + switch workspace via JXA
        let switchOk = switchWorkspace(slot: slot)
        steps.append(.init(name: "workspace-switch", success: switchOk,
                          detail: switchOk ? "CMD+CTRL+\(slot)" : "JXA failed"))
        log("Workspace switch: \(switchOk ? "OK" : "FAIL")")

        let allOk = tabOk && paneOk && switchOk
        return FocusResult(success: allOk, pane: pane, steps: steps,
                          error: allOk ? nil : "One or more steps failed")
    }

    /// Focus a pane found by PID + CWD.
    @discardableResult
    public func focus(pid: Int32, cwd: String) -> FocusResult {
        let panes = listPanes()
        guard !panes.isEmpty else {
            return FocusResult(success: false, pane: nil, steps: [], error: "No WezTerm panes found")
        }

        guard let pane = findPane(forPID: pid, cwd: cwd, in: panes) else {
            return FocusResult(success: false, pane: nil, steps: [],
                              error: "No pane matching pid=\(pid) cwd=\(cwd)")
        }

        return focus(pane: pane, allPanes: panes)
    }

    /// Focus a pane found by CWD only (no PID).
    @discardableResult
    public func focus(cwd: String) -> FocusResult {
        return focus(pid: 0, cwd: cwd)
    }

    // MARK: - Workspace Switching

    /// Switch WezTerm GUI to workspace at the given slot (1-7).
    /// Uses JXA via osascript subprocess for reliable CGEvent posting.
    public func switchWorkspace(slot: Int) -> Bool {
        let keyCodes: [Int: String] = [
            1: "0x12", 2: "0x13", 3: "0x14", 4: "0x15",
            5: "0x17", 6: "0x16", 7: "0x1A",
        ]
        guard let hex = keyCodes[slot] else {
            log("No keycode for slot \(slot)")
            return false
        }

        // JXA script that:
        // 1. Finds WezTerm by bundle ID
        // 2. Activates it with NSApplicationActivateIgnoringOtherApps (forces to front)
        // 3. Polls until WezTerm is actually frontmost (up to 2s)
        // 4. Posts CMD+CTRL+N keystroke via CGEvent
        let jxa = """
        ObjC.import("Cocoa");
        ObjC.import("CoreGraphics");

        // Find WezTerm
        var apps = $.NSRunningApplication.runningApplicationsWithBundleIdentifier("com.github.wez.wezterm");
        if (apps.count == 0) {
            $.NSThread.sleepForTimeInterval(0.01);
            -1;  // WezTerm not running
        }

        var wez = apps.objectAtIndex(0);

        // Activate with force-to-front flag
        wez.activateWithOptions($.NSApplicationActivateIgnoringOtherApps);

        // Poll until WezTerm is actually frontmost (up to 2 seconds)
        var attempts = 0;
        while (!wez.isActive && attempts < 40) {
            $.NSThread.sleepForTimeInterval(0.05);
            attempts++;
        }

        if (!wez.isActive) {
            -2;  // Failed to activate
        }

        // Small extra delay for window manager to settle
        $.NSThread.sleepForTimeInterval(\(config.workspaceSwitchDelay));

        // Post CMD+CTRL+N keystroke
        var kd = $.CGEventCreateKeyboardEvent(null, \(hex), true);
        var ku = $.CGEventCreateKeyboardEvent(null, \(hex), false);
        var flags = (1 << 20) | (1 << 18);  // CMD + CTRL
        $.CGEventSetFlags(kd, flags);
        $.CGEventSetFlags(ku, flags);
        $.CGEventPost(1, kd);  // 1 = kCGSessionEventTap
        $.CGEventPost(1, ku);

        // Wait for keystroke to be processed
        $.NSThread.sleepForTimeInterval(\(config.postKeystrokeDelay));

        0;  // Success
        """

        let process = Process()
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", jxa]
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()

            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            let outStr = String(data: outData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let errStr = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            if process.terminationStatus != 0 {
                log("JXA exit \(process.terminationStatus), out=\"\(outStr)\", err=\"\(errStr)\"")
                return false
            }

            // Check our return code
            if let code = Int(outStr) {
                switch code {
                case 0:
                    return true
                case -1:
                    log("WezTerm not running")
                    return false
                case -2:
                    log("Failed to activate WezTerm (timeout)")
                    return false
                default:
                    log("Unexpected JXA return code: \(code)")
                    return false
                }
            }

            return true
        } catch {
            log("Failed to launch osascript: \(error)")
            return false
        }
    }

    // MARK: - TTY Lookup

    /// Look up the controlling TTY of a process via `ps`.
    public func lookupTTY(pid: Int32) -> String? {
        let result = runProcess("/bin/ps", arguments: ["-p", "\(pid)", "-o", "tty="])
        let raw = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty, raw != "??" else { return nil }
        return raw.hasPrefix("/dev/") ? raw : "/dev/\(raw)"
    }

    // MARK: - Process Helpers

    private struct ProcessResult {
        let stdout: String
        let stderr: String
        let exitCode: Int32
    }

    private func runProcess(_ path: String, arguments: [String]) -> ProcessResult {
        let process = Process()
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
            process.waitUntilExit()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            return ProcessResult(
                stdout: String(data: outData, encoding: .utf8) ?? "",
                stderr: String(data: errData, encoding: .utf8) ?? "",
                exitCode: process.terminationStatus
            )
        } catch {
            return ProcessResult(stdout: "", stderr: "launch error: \(error)", exitCode: -1)
        }
    }
}
