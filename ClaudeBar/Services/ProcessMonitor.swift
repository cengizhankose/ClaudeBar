import Foundation

/// Polls for running Claude Code processes using ps and lsof.
final class ProcessMonitor: @unchecked Sendable {
    private var timer: Timer?
    private var onUpdate: ((_ pids: [(pid: Int32, cwd: String)]) -> Void)?

    func start(interval: TimeInterval = Constants.processMonitorInterval,
               onUpdate: @escaping (_ pids: [(pid: Int32, cwd: String)]) -> Void) {
        self.onUpdate = onUpdate

        // Initial scan
        Task.detached { [weak self] in
            let results = self?.scanProcesses() ?? []
            await MainActor.run { onUpdate(results) }
        }

        // Periodic polling
        DispatchQueue.main.async { [weak self] in
            self?.timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
                Task.detached { [weak self] in
                    let results = self?.scanProcesses() ?? []
                    await MainActor.run { [weak self] in
                        self?.onUpdate?(results)
                    }
                }
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// Scan for Claude Code processes and resolve their working directories.
    private func scanProcesses() -> [(pid: Int32, cwd: String)] {
        let pids = findClaudeProcesses()
        return pids.compactMap { pid in
            if let cwd = resolveWorkingDirectory(pid: pid) {
                return (pid: pid, cwd: cwd)
            }
            return nil
        }
    }

    /// Find PIDs of running Claude Code processes.
    private func findClaudeProcesses() -> [Int32] {
        let output = runCommand("/bin/ps", arguments: ["aux"])
        var pids: [Int32] = []

        for line in output.components(separatedBy: .newlines) {
            let lower = line.lowercased()
            guard lower.contains("claude") && !lower.contains("claudebar") else { continue }

            // ps aux columns: USER PID %CPU %MEM VSZ RSS TT STAT STARTED TIME COMMAND...
            let components = line.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: true)
            guard components.count > 10, let pid = Int32(components[1]) else { continue }

            // Check the command column for the Claude CLI process
            let command = String(components[10]).lowercased()
            guard command.hasPrefix("claude") || command.contains("claude-code") ||
                  (command.contains("node") && command.contains("claude")) else { continue }

            pids.append(pid)
        }

        return pids
    }

    /// Resolve the current working directory of a process using lsof.
    private func resolveWorkingDirectory(pid: Int32) -> String? {
        let output = runCommand("/usr/sbin/lsof", arguments: ["-p", "\(pid)", "-Fn", "-d", "cwd"])
        for line in output.components(separatedBy: .newlines) {
            if line.hasPrefix("n") && line.count > 1 {
                let path = String(line.dropFirst())
                if path != "/" && FileManager.default.fileExists(atPath: path) {
                    return path
                }
            }
        }
        return nil
    }

    private func runCommand(_ path: String, arguments: [String]) -> String {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }
}
