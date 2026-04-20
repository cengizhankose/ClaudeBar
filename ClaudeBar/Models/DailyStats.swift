import Foundation

/// Root structure of ~/.claude/stats-cache.json
struct StatsCache: Codable, Sendable {
    let version: Int
    let lastComputedDate: String?
    let dailyActivity: [DailyActivity]
    let totals: Totals?

    struct Totals: Codable, Sendable {
        let totalMessages: Int?
        let totalSessions: Int?
        let totalToolCalls: Int?
        let totalCost: Double?
    }
}

/// A single day's usage from stats-cache.json.
struct DailyActivity: Codable, Sendable, Identifiable {
    let date: String
    let messageCount: Int
    let sessionCount: Int
    let toolCallCount: Int

    var id: String { date }

    /// Parse the date string into a Date object.
    var parsedDate: Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: date)
    }

    /// Short display label (e.g. "Mar 9").
    var shortLabel: String {
        guard let parsed = parsedDate else { return date }
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d"
        return formatter.string(from: parsed)
    }
}
