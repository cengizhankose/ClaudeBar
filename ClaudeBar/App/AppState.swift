import Foundation
import SwiftUI

/// Central observable state object for the entire app.
@Observable
final class AppState {
    // MARK: - Sessions
    var sessions: [String: ClaudeSession] = [:]
    var sortedSessions: [ClaudeSession] {
        sessions.values.sorted { a, b in
            // Active/idle/unknown sessions sort above ended ones
            if (a.status == .ended) != (b.status == .ended) {
                return b.status == .ended
            }
            return a.lastActivity > b.lastActivity
        }
    }

    // MARK: - Activity Feed
    var activityFeed: [ActivityItem] = []
    var activityFilter: ActivityItem.Filter = .all

    var filteredActivity: [ActivityItem] {
        activityFeed.filter { activityFilter.matches($0) }
    }

    // MARK: - Stats
    var dailyStats: [DailyActivity] = []
    var totalMessages: Int = 0
    var totalSessions: Int = 0
    var totalToolCalls: Int = 0

    // MARK: - App State
    var selectedTab: Tab = .sessions
    var hooksRegistered: Bool = false
    var serverPort: UInt16 = Constants.defaultPort
    var serverRunning: Bool = false
    var lastError: String?

    enum Tab: String, CaseIterable, Identifiable {
        case sessions = "Sessions"
        case activity = "Activity"
        case stats = "Stats"
        case settings = "Settings"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .sessions: return "list.bullet"
            case .activity: return "bolt.fill"
            case .stats: return "chart.bar"
            case .settings: return "gear"
            }
        }
    }

    // MARK: - Session Management

    func handleHookEvent(_ event: HookEvent) {
        let projectName = projectNameFromCwd(event.cwd)

        // Find or create session
        if var session = findSession(for: event) {
            session.updateFromHook(event)
            sessions[session.id] = session
        } else if event.hookEventName == "SessionStart" || !event.sessionId.isEmpty {
            // Create session from hook event -- we may not have pid info
            var session = ClaudeSession(pid: 0, cwd: event.cwd ?? "~", id: event.sessionId)
            session.updateFromHook(event)
            sessions[event.sessionId] = session
        }

        // Session end is handled inside updateFromHook (sets .ended status)

        // Add to activity feed
        let item = ActivityItem(from: event, projectName: projectName)
        activityFeed.insert(item, at: 0)

        // Cap feed size
        if activityFeed.count > Constants.maxActivityItems {
            activityFeed = Array(activityFeed.prefix(Constants.maxActivityItems))
        }

        // Cap ended sessions
        pruneEndedSessions()
    }

    func updateFromProcessMonitor(pids: [(pid: Int32, cwd: String)]) {
        let currentPids = Set(pids.map { "\($0.pid)" })

        // Refresh status for all non-ended sessions based on time since last activity.
        // This ensures hook-created sessions (pid == 0) transition to .idle
        // when they haven't received events recently.
        for (key, session) in sessions where session.status != .ended {
            var updated = session
            updated.refreshStatus()
            if updated.status != session.status {
                sessions[key] = updated
            }
        }

        // Mark sessions as ended when their process disappears
        for (key, session) in sessions {
            if session.pid != 0 && !currentPids.contains("\(session.pid)") && session.status != .ended {
                var updated = session
                updated.status = .ended
                updated.currentTool = nil
                sessions[key] = updated
            }
        }

        // Add or update sessions from process list
        for (pid, cwd) in pids {
            let key = "\(pid)"
            if var existing = sessions[key] {
                existing.cwd = cwd
                existing.refreshStatus()
                sessions[key] = existing
            } else {
                // Check if we already have a hook-created session matching this cwd
                let matchingHookSession = sessions.values.first { $0.pid == 0 && $0.cwd == cwd }
                if var hookSession = matchingHookSession {
                    sessions.removeValue(forKey: hookSession.id)
                    hookSession = ClaudeSession(pid: pid, cwd: cwd)
                    hookSession.sessionId = matchingHookSession?.sessionId
                    sessions[key] = hookSession
                } else {
                    sessions[key] = ClaudeSession(pid: pid, cwd: cwd)
                }
            }
        }
    }

    func updateStats(from cache: StatsCache) {
        dailyStats = cache.dailyActivity
        if let totals = cache.totals {
            totalMessages = totals.totalMessages ?? dailyStats.reduce(0) { $0 + $1.messageCount }
            totalSessions = totals.totalSessions ?? dailyStats.reduce(0) { $0 + $1.sessionCount }
            totalToolCalls = totals.totalToolCalls ?? dailyStats.reduce(0) { $0 + $1.toolCallCount }
        } else {
            totalMessages = dailyStats.reduce(0) { $0 + $1.messageCount }
            totalSessions = dailyStats.reduce(0) { $0 + $1.sessionCount }
            totalToolCalls = dailyStats.reduce(0) { $0 + $1.toolCallCount }
        }
    }

    func clearEndedSessions() {
        sessions = sessions.filter { $0.value.status != .ended }
    }

    // MARK: - Helpers

    private func pruneEndedSessions() {
        let ended = sessions.filter { $0.value.status == .ended }
        if ended.count > Constants.maxEndedSessions {
            let sorted = ended.sorted { $0.value.lastActivity > $1.value.lastActivity }
            let toRemove = sorted.dropFirst(Constants.maxEndedSessions)
            for (key, _) in toRemove {
                sessions.removeValue(forKey: key)
            }
        }
    }

    private func findSession(for event: HookEvent) -> ClaudeSession? {
        // First try by session ID
        if let session = sessions.values.first(where: { $0.sessionId == event.sessionId }) {
            return session
        }
        // Then try by cwd match
        if let cwd = event.cwd {
            return sessions.values.first { $0.cwd == cwd }
        }
        return nil
    }

    private func projectNameFromCwd(_ cwd: String?) -> String {
        guard let cwd = cwd, !cwd.isEmpty else { return "Unknown" }
        return (cwd as NSString).lastPathComponent
    }
}
