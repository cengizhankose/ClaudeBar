import Foundation

/// Manages Claude Code hook registration in ~/.claude/settings.json.
/// Preserves existing hooks while adding/removing ClaudeBar command hook entries.
final class HookRegistrar: Sendable {
    private let settingsURL = Constants.settingsPath

    /// Check if ClaudeBar hooks are currently registered.
    func isRegistered(port: UInt16 = Constants.defaultPort) -> Bool {
        guard let settings = readSettings() else { return false }
        guard let hooks = settings["hooks"] as? [String: Any] else { return false }

        // Check if any hook event has a ClaudeBar command entry
        for eventName in Constants.hookEvents {
            if let eventHooks = hooks[eventName] as? [[String: Any]] {
                for hookGroup in eventHooks {
                    if let hookList = hookGroup["hooks"] as? [[String: Any]] {
                        for hook in hookList {
                            if isClaudeBarHook(hook) {
                                return true
                            }
                        }
                    }
                }
            }
        }
        return false
    }

    /// Register ClaudeBar command hooks alongside existing hooks.
    func register(port: UInt16) throws {
        var settings = readSettings() ?? [:]
        var hooks = (settings["hooks"] as? [String: Any]) ?? [:]

        // Clean up legacy invalid event names from previous versions
        for legacyEvent in Constants.legacyHookEvents {
            if var eventHooks = hooks[legacyEvent] as? [[String: Any]] {
                eventHooks.removeAll { isClaudeBarHookGroup($0) }
                if eventHooks.isEmpty {
                    hooks.removeValue(forKey: legacyEvent)
                } else {
                    hooks[legacyEvent] = eventHooks
                }
            }
        }

        for eventName in Constants.hookEvents {
            let command = Constants.hookCommand(port: port, event: eventName)
            let claudeBarHook: [String: Any] = [
                "hooks": [
                    [
                        "type": "command",
                        "command": command
                    ] as [String: Any]
                ]
            ]

            if var existing = hooks[eventName] as? [[String: Any]] {
                // Remove any old ClaudeBar entries first (both legacy http and current command)
                existing.removeAll { isClaudeBarHookGroup($0) }
                existing.append(claudeBarHook)
                hooks[eventName] = existing
            } else {
                hooks[eventName] = [claudeBarHook]
            }
        }

        settings["hooks"] = hooks
        try writeSettings(settings)
    }

    /// Remove only ClaudeBar hook entries, preserving everything else.
    func deregister() throws {
        guard var settings = readSettings() else { return }
        guard var hooks = settings["hooks"] as? [String: Any] else { return }

        let allEvents = Constants.hookEvents + Constants.legacyHookEvents
        for eventName in allEvents {
            guard var eventHooks = hooks[eventName] as? [[String: Any]] else { continue }

            eventHooks.removeAll { isClaudeBarHookGroup($0) }

            if eventHooks.isEmpty {
                hooks.removeValue(forKey: eventName)
            } else {
                hooks[eventName] = eventHooks
            }
        }

        settings["hooks"] = hooks
        try writeSettings(settings)
    }

    // MARK: - Hook Identification

    /// Whether a single hook entry belongs to ClaudeBar (either legacy http or current command).
    private func isClaudeBarHook(_ hook: [String: Any]) -> Bool {
        guard let type = hook["type"] as? String else { return false }

        switch type {
        case "command":
            guard let command = hook["command"] as? String else { return false }
            return command.contains("localhost") && command.contains("/hooks/")
        case "http":
            // Legacy format — match for cleanup
            guard let url = hook["url"] as? String else { return false }
            return url.contains("localhost") && url.contains("/hooks/")
        default:
            return false
        }
    }

    /// Whether a hook group contains only ClaudeBar hooks.
    private func isClaudeBarHookGroup(_ hookGroup: [String: Any]) -> Bool {
        guard let hookList = hookGroup["hooks"] as? [[String: Any]] else { return false }
        return hookList.allSatisfy { isClaudeBarHook($0) }
    }

    // MARK: - File I/O

    private func readSettings() -> [String: Any]? {
        guard let data = try? Data(contentsOf: settingsURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return json
    }

    private func writeSettings(_ settings: [String: Any]) throws {
        let data = try JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        )

        try data.write(to: settingsURL, options: .atomic)
    }
}
