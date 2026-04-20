import Foundation

/// Reads and parses ~/.claude/stats-cache.json.
enum StatsReader {
    static func read() -> StatsCache? {
        guard let data = try? Data(contentsOf: Constants.statsCachePath) else {
            return nil
        }
        return try? JSONDecoder().decode(StatsCache.self, from: data)
    }

    /// Get stats for the last N days.
    static func recentActivity(days: Int = 14) -> [DailyActivity] {
        guard let cache = read() else { return [] }
        let sorted = cache.dailyActivity.sorted { $0.date > $1.date }
        return Array(sorted.prefix(days)).reversed()
    }

    /// Get today's stats if available.
    static func today() -> DailyActivity? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let todayStr = formatter.string(from: Date())

        guard let cache = read() else { return nil }
        return cache.dailyActivity.first { $0.date == todayStr }
    }
}
