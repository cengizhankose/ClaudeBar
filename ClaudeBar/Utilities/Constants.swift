import Foundation

enum Constants {
    static let defaultPort: UInt16 = 52429
    static let portRange: ClosedRange<UInt16> = 52429...52439
    static let processMonitorInterval: TimeInterval = 5.0
    static let maxActivityItems = 500
    static let maxSessionHistory = 100
    static let maxEndedSessions = 50

    static let claudeDir: URL = {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
    }()

    static let settingsPath: URL = {
        claudeDir.appendingPathComponent("settings.json")
    }()

    static let statsCachePath: URL = {
        claudeDir.appendingPathComponent("stats-cache.json")
    }()

    static let historyPath: URL = {
        claudeDir.appendingPathComponent("history.jsonl")
    }()

    static let hookURLPrefix = "http://localhost:"
    static let hookPathPrefix = "/hooks/"

    static func hookURL(port: UInt16, event: String) -> String {
        "\(hookURLPrefix)\(port)\(hookPathPrefix)\(event)"
    }

    static func hookCommand(port: UInt16, event: String) -> String {
        let url = hookURL(port: port, event: event)
        return "curl -s --max-time \(hookTimeout) -X POST \(url) -H 'Content-Type: application/json' -d @-"
    }

    static let hookEvents = [
        "PreToolUse",
        "PostToolUse",
        "PostToolUseFailure",
        "Stop",
        "Notification",
        "SessionStart",
        "SessionEnd",
        "UserPromptSubmit",
        "PermissionRequest",
        "SubagentStart",
        "SubagentStop",
        "TaskCompleted",
        "TeammateIdle",
        "PreCompact"
    ]

    /// Event names that were previously registered but are no longer valid.
    /// Used during registration to clean up stale entries.
    static let legacyHookEvents = [
        "InstructionsLoaded",
        "ConfigChange",
        "WorktreeCreate",
        "WorktreeRemove"
    ]

    static let hookTimeout = 5

    static let windowWidth: CGFloat = 420
    static let windowHeight: CGFloat = 500

    static let mainWindowWidth: CGFloat = 800
    static let mainWindowHeight: CGFloat = 600

    static let weztermCLI = "/Applications/WezTerm.app/Contents/MacOS/wezterm"
}
