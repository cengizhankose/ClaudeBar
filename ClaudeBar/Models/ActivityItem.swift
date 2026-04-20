import Foundation

/// A single activity feed entry derived from a hook event.
struct ActivityItem: Identifiable, Sendable {
    let id: UUID
    let timestamp: Date
    let sessionId: String
    let projectName: String
    let eventType: String
    let toolName: String?
    let summary: String
    let icon: String
    let isFailure: Bool

    init(from event: HookEvent, projectName: String) {
        self.id = UUID()
        self.timestamp = Date()
        self.sessionId = event.sessionId
        self.projectName = projectName
        self.eventType = event.hookEventName
        self.toolName = event.toolName
        self.summary = event.toolSummary
        self.icon = event.toolIcon
        self.isFailure = event.isFailure
    }

    /// Filter categories for the activity feed.
    enum Filter: String, CaseIterable, Identifiable {
        case all = "All"
        case bash = "Bash"
        case fileOps = "Files"
        case search = "Search"
        case web = "Web"
        case session = "Session"
        case agents = "Agents"
        case system = "System"

        var id: String { rawValue }

        func matches(_ item: ActivityItem) -> Bool {
            switch self {
            case .all: return true
            case .bash: return item.toolName == "Bash"
            case .fileOps: return ["Read", "Write", "Edit", "Glob"].contains(item.toolName ?? "")
            case .search: return ["Grep", "Glob", "WebSearch"].contains(item.toolName ?? "")
            case .web: return ["WebSearch", "WebFetch"].contains(item.toolName ?? "")
            case .session:
                return ["SessionStart", "SessionEnd", "Stop", "Notification",
                        "UserPromptSubmit", "PermissionRequest"].contains(item.eventType)
            case .agents:
                return ["SubagentStart", "SubagentStop", "TaskCompleted",
                        "TeammateIdle"].contains(item.eventType)
            case .system:
                return ["InstructionsLoaded", "ConfigChange", "WorktreeCreate",
                        "WorktreeRemove", "PreCompact"].contains(item.eventType)
            }
        }
    }
}
