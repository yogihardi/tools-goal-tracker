import Foundation
import GRDB

/// Works out monthly reports from the saved segments, sessions and plans.
public final class ReportStore: Sendable {
    private let writer: any DatabaseWriter
    private let now: @Sendable () -> Date
    private let timeZone: @Sendable () -> TimeZone

    public init(
        database: FocusDatabase, now: @escaping @Sendable () -> Date,
        timeZone: @escaping @Sendable () -> TimeZone
    ) {
        writer = database.writer
        self.now = now
        self.timeZone = timeZone
    }

    public var currentMonth: Month { Month(containing: LocalDay.string(for: now(), in: timeZone()))! }

    /// Every goal, in the user's order, with archived ones last.
    public func goals() throws -> [Goal] {
        try writer.read {
            try Goal.fetchAll($0, sql: "SELECT * FROM goal ORDER BY archived_at IS NOT NULL, sort_order, id")
        }
    }

    public func report(goalId: Int64, month: Month) throws -> Report {
        let date = now(), zone = timeZone()
        let today = LocalDay.string(for: date, in: zone)
        let isCurrent = Month(containing: today) == month
        return try writer.read { db in
            guard let goal = try Goal.fetchOne(db, key: goalId) else { throw GoalError.notFound }
            func day(of time: Int64) -> String {
                LocalDay.string(for: Date(timeIntervalSince1970: TimeInterval(time)), in: zone)
            }

            let days = try Self.time(db, goalId: goalId, on: month.days, at: date, zone)
            let daysSoFar = isCurrent ? days.count { $0.day <= today } : days.count
            let from = LocalDay.interval(of: month.firstDay, in: zone)!.start.unixSeconds
            let to = LocalDay.interval(of: month.adding(1).firstDay, in: zone)!.start.unixSeconds

            let previous = try Self.time(db, goalId: goalId, on: month.adding(-1).days, at: date, zone)
            let compared = isCurrent ? previous.prefix(daysSoFar) : previous[...]
            let comparison = previous.contains { $0.seconds > 0 }
                ? Report.Comparison(
                    seconds: compared.reduce(0) { $0 + $1.seconds }, firstDay: compared.first!.day,
                    lastDay: compared.last!.day) : nil

            let ended = try Session.fetchAll(
                db,
                sql: """
                    SELECT * FROM session WHERE goal_id = ? AND status = 'ended'
                    AND started_at >= ? AND started_at < ? ORDER BY started_at DESC, id DESC
                    """, arguments: [goalId, from, to])
            let mornings = ended.filter {
                LocalDay.minute(of: Date(timeIntervalSince1970: TimeInterval($0.startedAt)), in: zone) < 12 * 60
            }
            func count(_ outcome: SessionOutcome, _ sessions: [Session]) -> Int {
                sessions.count { $0.outcome == outcome }
            }

            return Report(
                goal: goal, month: month, isCurrent: isCurrent,
                hasPrevious: Month(containing: day(of: goal.createdAt)).map { $0 < month } ?? false,
                days: days,
                weeks: try Self.weeks(db, goalId: goalId, days: days, through: isCurrent ? today : nil),
                daysSoFar: daysSoFar, comparison: comparison,
                outcomes: Report.Outcomes(
                    done: count(.done, ended), extended: count(.extended, ended),
                    distracted: count(.distracted, ended)),
                partOfDay: Report.PartOfDay(
                    morningDone: count(.done, mornings), morningTotal: mornings.count,
                    laterDone: count(.done, ended) - count(.done, mornings),
                    laterTotal: ended.count - mornings.count),
                milestones: try Milestone.fetchAll(
                    db,
                    sql: """
                        SELECT * FROM milestone WHERE goal_id = ? AND completed_at >= ? AND completed_at < ?
                        ORDER BY completed_at, id
                        """, arguments: [goalId, from, to]),
                notes: ended.filter { !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                    .prefix(3)
                    .map { Report.Note(id: $0.id!, day: day(of: $0.startedAt), title: $0.title, text: $0.note) })
        }
    }

    // MARK: - Steps

    /// Time on each of some days in a row. Stretches that cross midnight are split between them.
    private static func time(
        _ db: Database, goalId: Int64, on days: [String], at date: Date, _ zone: TimeZone
    ) throws -> [Report.Day] {
        let edges = days.map { LocalDay.interval(of: $0, in: zone)! }
        let stretches = try TimeLog.stretches(
            db, goalId: goalId, from: edges.first!.start.unixSeconds, to: edges.last!.end.unixSeconds, at: date)
        return zip(days, edges).map { day, edge in
            let from = edge.start.unixSeconds, to = edge.end.unixSeconds
            return Report.Day(
                day: day,
                seconds: stretches.reduce(0) { $0 + max(0, min($1.upperBound, to) - max($1.lowerBound, from)) })
        }
    }

    /// Weeks cut at the month's edges, up to the one that holds `last`.
    private static func weeks(
        _ db: Database, goalId: Int64, days: [Report.Day], through last: String?
    ) throws -> [Report.Week] {
        var groups: [(monday: String, days: [Report.Day])] = []
        for day in days {
            let monday = LocalDay.monday(of: LocalDay.date(from: day.day, in: .gmt)!, in: .gmt)
            if groups.last?.monday == monday {
                groups[groups.count - 1].days.append(day)
            } else {
                groups.append((monday, [day]))
            }
        }
        return try groups.filter { group in last.map { group.days[0].day <= $0 } ?? true }.map { group in
            let plan = try GoalStore.plan(db, goalId: goalId, week: group.monday)
            let count = group.days.count
            // Only the month's first week can start late, and only its last can end early.
            let first = group.days[0].day == group.monday ? 0 : 7 - count
            return Report.Week(
                firstDay: group.days[0].day, lastDay: group.days[count - 1].day,
                seconds: group.days.reduce(0) { $0 + $1.seconds },
                plannedMinutes: plan.minutes(in: first..<first + count))
        }
    }
}
