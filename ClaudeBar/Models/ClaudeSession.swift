import Foundation

/// Represents a running Claude Code instance.
struct ClaudeSession: Identifiable, Sendable {
    let id: String  // session_id from hooks, or pid-based fallback
    let pid: Int32
    var cwd: String
    var sessionId: String?
    var lastActivity: Date
    var toolCallCount: Int
    var messageCount: Int
    var status: Status
    var currentTool: String?
    var modelName: String?
    var lastPrompt: String?
    var subagentCount: Int

    enum Status: String, Sendable {
        case active     // Received hook event in last 30s
        case idle       // Process running but no recent activity
        case unknown    // Detected by process monitor only
        case ended      // Session finished or process gone

        var color: String {
            switch self {
            case .active: return "green"
            case .idle: return "yellow"
            case .unknown: return "gray"
            case .ended: return "gray"
            }
        }
    }

    /// The project directory name (last path component).
    var projectName: String {
        (cwd as NSString).lastPathComponent
    }

    init(pid: Int32, cwd: String, id: String? = nil) {
        self.id = id ?? "\(pid)"
        self.pid = pid
        self.cwd = cwd
        self.sessionId = nil
        self.lastActivity = Date()
        self.toolCallCount = 0
        self.messageCount = 0
        self.status = .unknown
        self.currentTool = nil
        self.modelName = nil
        self.lastPrompt = nil
        self.subagentCount = 0
    }

    /// Merge hook event data into this session.
    mutating func updateFromHook(_ event: HookEvent) {
        self.sessionId = event.sessionId
        self.lastActivity = Date()
        self.status = .active

        if let cwd = event.cwd, !cwd.isEmpty {
            self.cwd = cwd
        }

        switch event.hookEventName {
        case "SessionStart":
            if let model = event.model {
                self.modelName = model
            }

        case "UserPromptSubmit":
            self.messageCount += 1
            self.lastPrompt = event.prompt

        case "PreToolUse", "PostToolUse", "PostToolUseFailure":
            self.toolCallCount += 1
            self.currentTool = event.toolName

        case "SubagentStart":
            self.subagentCount += 1

        case "SubagentStop":
            self.subagentCount = max(0, self.subagentCount - 1)

        case "Stop":
            self.currentTool = nil

        case "SessionEnd":
            self.currentTool = nil
            self.status = .ended

        default:
            break
        }
    }

    /// Update status based on time since last activity.
    mutating func refreshStatus() {
        let elapsed = Date().timeIntervalSince(lastActivity)
        if elapsed > 30 {
            status = .idle
            currentTool = nil
        }
    }
}
