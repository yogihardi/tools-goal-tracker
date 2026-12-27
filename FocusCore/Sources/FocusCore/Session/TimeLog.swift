import Foundation
import GRDB

/// Reads the time spent on a goal from its saved segments.
enum TimeLog {
    /// Unbroken stretches of work, cut to the given range. The running one ends now, or when its time ran out.
    static func stretches(
        _ db: Database, goalId: Int64, from: Int64, to: Int64, at date: Date
    ) throws -> [Range<Int64>] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT segment.started_at, segment.ended_at
                FROM segment JOIN session ON session.id = segment.session_id
                WHERE session.goal_id = ? AND segment.started_at < ?
                AND (segment.ended_at IS NULL OR segment.ended_at > ?)
                ORDER BY segment.started_at
                """, arguments: [goalId, to, from])
        let runsOutAt = try SessionStore.fetchActive(db)?.runsOutAt ?? .max
        return rows.compactMap { row in
            let started: Int64 = row["started_at"], closed: Int64? = row["ended_at"]
            let start = max(started, from), end = min(closed ?? min(date.unixSeconds, runsOutAt), to)
            return end > start ? start..<end : nil
        }
    }
}
