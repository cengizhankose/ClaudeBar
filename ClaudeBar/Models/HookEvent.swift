import Foundation

/// Decoded JSON payload from Claude Code HTTP hooks.
struct HookEvent: Codable, Sendable {
    let sessionId: String
    let transcriptPath: String?
    let cwd: String?
    let hookEventName: String
    let toolName: String?
    let toolInput: [String: AnyCodable]?
    let toolResult: AnyCodable?
    let permissionMode: String?

    // Extended fields for new hook events
    let source: String?
    let model: String?
    let prompt: String?
    let message: String?
    let title: String?
    let lastAssistantMessage: String?
    let agentId: String?
    let agentType: String?
    let error: String?
    let isInterrupt: Bool?
    let toolUseId: String?
    let reason: String?
    let taskId: String?
    let taskSubject: String?
    let teammateName: String?
    let teamName: String?
    let name: String?
    let worktreePath: String?
    let trigger: String?
    let filePath: String?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case transcriptPath = "transcript_path"
        case cwd
        case hookEventName = "hook_event_name"
        case toolName = "tool_name"
        case toolInput = "tool_input"
        case toolResult = "tool_result"
        case permissionMode = "permission_mode"
        case source
        case model
        case prompt
        case message
        case title
        case lastAssistantMessage = "last_assistant_message"
        case agentId = "agent_id"
        case agentType = "agent_type"
        case error
        case isInterrupt = "is_interrupt"
        case toolUseId = "tool_use_id"
        case reason
        case taskId = "task_id"
        case taskSubject = "task_subject"
        case teammateName = "teammate_name"
        case teamName = "team_name"
        case name
        case worktreePath = "worktree_path"
        case trigger
        case filePath = "file_path"
    }
}

extension HookEvent {
    /// Extract a human-readable summary of the event or tool operation.
    var toolSummary: String {
        // Tool-based events: delegate to tool input parsing
        if let toolName = toolName {
            let detail: String
            if let input = toolInput {
                if let command = input["command"]?.stringValue {
                    let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
                    detail = String(trimmed.prefix(60))
                } else if let filePath = input["file_path"]?.stringValue ?? input["path"]?.stringValue {
                    detail = (filePath as NSString).lastPathComponent
                } else if let pattern = input["pattern"]?.stringValue {
                    detail = pattern
                } else if let query = input["query"]?.stringValue {
                    detail = String(query.prefix(60))
                } else {
                    detail = ""
                }
            } else {
                detail = ""
            }
            return detail.isEmpty ? toolName : "\(toolName): \(detail)"
        }

        // Non-tool events: provide contextual summaries
        switch hookEventName {
        case "SessionStart":
            if let model = model {
                return "Session started (\(model))"
            }
            return "Session started"
        case "SessionEnd":
            return "Session ended"
        case "Stop":
            if let reason = reason {
                return "Stopped: \(reason)"
            }
            return "Stopped"
        case "Notification":
            if let message = message {
                return String(message.prefix(80))
            }
            return "Notification"
        case "UserPromptSubmit":
            if let prompt = prompt {
                return "Prompt: \(String(prompt.prefix(60)))"
            }
            return "User prompt"
        case "PermissionRequest":
            return "Permission request"
        case "SubagentStart":
            if let agentType = agentType {
                return "Subagent started: \(agentType)"
            }
            return "Subagent started"
        case "SubagentStop":
            return "Subagent stopped"
        case "TaskCompleted":
            if let taskSubject = taskSubject {
                return "Task done: \(String(taskSubject.prefix(50)))"
            }
            return "Task completed"
        case "TeammateIdle":
            if let teammateName = teammateName {
                return "Teammate idle: \(teammateName)"
            }
            return "Teammate idle"
        case "InstructionsLoaded":
            if let filePath = filePath {
                return "Instructions: \((filePath as NSString).lastPathComponent)"
            }
            return "Instructions loaded"
        case "ConfigChange":
            if let name = name {
                return "Config changed: \(name)"
            }
            return "Config changed"
        case "WorktreeCreate":
            if let worktreePath = worktreePath {
                return "Worktree created: \((worktreePath as NSString).lastPathComponent)"
            }
            return "Worktree created"
        case "WorktreeRemove":
            if let worktreePath = worktreePath {
                return "Worktree removed: \((worktreePath as NSString).lastPathComponent)"
            }
            return "Worktree removed"
        case "PreCompact":
            return "Compacting context"
        default:
            return hookEventName
        }
    }

    /// SF Symbol name for the tool or event type.
    var toolIcon: String {
        // Tool-specific icons take priority
        if let toolName = toolName {
            switch toolName {
            case "Bash": return "terminal"
            case "Read": return "doc.text"
            case "Write": return "square.and.pencil"
            case "Edit": return "pencil.line"
            case "Glob": return "magnifyingglass"
            case "Grep": return "text.magnifyingglass"
            case "WebSearch": return "globe"
            case "WebFetch": return "arrow.down.doc"
            case "Task": return "arrow.triangle.branch"
            case "TodoWrite", "TodoRead": return "checklist"
            default: return "wrench"
            }
        }

        // Event-specific icons
        switch hookEventName {
        case "SessionStart": return "play.circle"
        case "SessionEnd": return "stop.circle"
        case "Stop": return "stop.fill"
        case "Notification": return "bell"
        case "UserPromptSubmit": return "text.bubble"
        case "PermissionRequest": return "lock.shield"
        case "SubagentStart": return "arrow.triangle.branch"
        case "SubagentStop": return "arrow.triangle.merge"
        case "TaskCompleted": return "checkmark.circle"
        case "TeammateIdle": return "person.crop.circle.badge.clock"
        case "InstructionsLoaded": return "doc.badge.gearshape"
        case "ConfigChange": return "gearshape"
        case "WorktreeCreate": return "folder.badge.plus"
        case "WorktreeRemove": return "folder.badge.minus"
        case "PreCompact": return "arrow.down.right.and.arrow.up.left"
        default: return "circle"
        }
    }

    /// Whether this is a failure event.
    var isFailure: Bool {
        hookEventName == "PostToolUseFailure"
    }

    /// Whether this is a session lifecycle event.
    var isSessionEvent: Bool {
        hookEventName == "SessionStart" || hookEventName == "SessionEnd"
    }

    /// Whether this is a subagent-related event.
    var isSubagentEvent: Bool {
        hookEventName == "SubagentStart" || hookEventName == "SubagentStop"
    }

    /// Whether this is a user-initiated event.
    var isUserEvent: Bool {
        hookEventName == "UserPromptSubmit" || hookEventName == "PermissionRequest"
    }

    /// Whether this is a system/config event.
    var isSystemEvent: Bool {
        ["InstructionsLoaded", "ConfigChange", "WorktreeCreate", "WorktreeRemove", "PreCompact"].contains(hookEventName)
    }
}
