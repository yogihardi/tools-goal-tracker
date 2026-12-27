import Foundation
import GRDB

public enum PlanError: Error, Equatable {
    /// Carries the title of the block already there.
    case overlaps(String)
    case outsideDay
    case pastDay
    case futureDay
    case notFound
    case titleMissing
}

/// What the user fills in for a new or edited block.
public struct BlockDraft: Equatable, Sendable {
    public var goalId: Int64
    public var title: String
    public var day: String
    public var startMinute: Int
    public var minutes: Int

    public init(goalId: Int64, title: String, day: String, startMinute: Int, minutes: Int) {
        self.goalId = goalId
        self.title = title
        self.day = day
        self.startMinute = startMinute
        self.minutes = minutes
    }
}

/// One day's plan, what was really done, habits and note.
public final class DayStore: Sendable {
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

    public var today: String { LocalDay.string(for: now(), in: timeZone()) }

    // MARK: - Reading

    public func day(_ day: String) throws -> DaySummary {
        let date = now(), zone = timeZone(), today = LocalDay.string(for: date, in: zone)
        guard let interval = LocalDay.interval(of: day, in: zone) else { throw PlanError.outsideDay }
        return try writer.read { db in
            let goals = Dictionary(uniqueKeysWithValues: try Goal.fetchAll(db).map { ($0.id!, $0) })
            let active = try SessionStore.fetchActive(db)
            let segments = try Self.segments(db, in: interval, goals: goals, active: active, at: date, zone)
            return DaySummary(
                day: day,
                position: day < today ? .past : day == today ? .today : .future,
                blocks: try Self.blocks(db, on: day).map { block in
                    let goal = goals[block.goalId]!
                    let start: DayBlock.Start =
                        if try Self.hasSession(db, block) { .alreadyStarted }
                        else if goal.archivedAt != nil { .goalArchived }
                        else if day != today { .notToday }
                        else if let active { .sessionActive(active.session.title) }
                        else { .ready }
                    return DayBlock(block: block, goal: goal, start: start)
                },
                segments: segments,
                doneSeconds: segments.reduce(0) { $0 + $1.seconds },
                habits: try Self.habits(db, on: day, isPast: day < today, dayEnd: interval.end.unixSeconds),
                note: try String.fetchOne(
                    db, sql: "SELECT body FROM day_note WHERE day = ?", arguments: [day]) ?? "",
                nowMinute: day == today ? LocalDay.minute(of: date, in: zone) : nil)
        }
    }

    /// The next free quarter-hour with room for an hour, or 09:00 on a day that hasn't come yet.
    public func suggestedStart(on day: String) throws -> Int {
        let date = now(), zone = timeZone()
        var start = 9 * 60
        if day == LocalDay.string(for: date, in: zone) {
            start = (LocalDay.minute(of: date, in: zone) + 14) / 15 * 15
        }
        for block in try writer.read({ try Self.blocks($0, on: day) })
        where block.startMinute < start + 60 && block.startMinute + block.minutes > start {
            start = block.startMinute + block.minutes
        }
        return min(start, 23 * 60)
    }

    // MARK: - Planning

    @discardableResult
    public func addBlock(_ draft: BlockDraft) throws -> PlannedBlock {
        try writer.write { db in
            var block = PlannedBlock(
                goalId: draft.goalId, title: "", day: "", startMinute: 0, minutes: 0)
            try apply(draft, to: &block, db)
            try block.insert(db)
            return block
        }
    }

    public func updateBlock(_ id: Int64, _ draft: BlockDraft) throws {
        try writer.write { db in
            var block = try changeableBlock(db, id)
            try apply(draft, to: &block, db)
            try block.update(db)
        }
    }

    /// A session that came from the block is kept.
    public func deleteBlock(_ id: Int64) throws {
        try writer.write { db in _ = try changeableBlock(db, id).delete(db) }
    }

    private func changeableBlock(_ db: Database, _ id: Int64) throws -> PlannedBlock {
        guard let block = try PlannedBlock.fetchOne(db, key: id) else { throw PlanError.notFound }
        guard block.day >= today else { throw PlanError.pastDay }
        return block
    }

    private func apply(_ draft: BlockDraft, to block: inout PlannedBlock, _ db: Database) throws {
        guard draft.day >= today else { throw PlanError.pastDay }
        guard draft.startMinute >= 0, draft.minutes > 0, draft.startMinute + draft.minutes <= 1440 else {
            throw PlanError.outsideDay
        }
        guard let goal = try Goal.fetchOne(db, key: draft.goalId) else { throw PlanError.notFound }
        let clash = try Self.blocks(db, on: draft.day).first {
            $0.id != block.id && $0.startMinute < draft.startMinute + draft.minutes
                && draft.startMinute < $0.startMinute + $0.minutes
        }
        if let clash { throw PlanError.overlaps(clash.title) }
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        block.goalId = draft.goalId
        block.title = title.isEmpty ? goal.name : title
        block.day = draft.day
        block.startMinute = draft.startMinute
        block.minutes = draft.minutes
    }

    // MARK: - Habits

    @discardableResult
    public func addHabit(_ title: String) throws -> Habit {
        let title = try Self.checked(title)
        return try writer.write { db in
            let last = try Int.fetchOne(db, sql: "SELECT MAX(sort_order) FROM habit") ?? -1
            var habit = Habit(title: title, sortOrder: last + 1, createdAt: now().unixSeconds)
            try habit.insert(db)
            return habit
        }
    }

    public func renameHabit(_ id: Int64, title: String) throws {
        let title = try Self.checked(title)
        try changeHabit(id) { $0.title = title }
    }

    /// It leaves today and later. Days that are over keep it.
    public func archiveHabit(_ id: Int64) throws {
        let time = now().unixSeconds
        try changeHabit(id) { $0.archivedAt = time }
    }

    /// Moves a habit up (negative) or down the list, stopping at the ends.
    public func moveHabit(_ id: Int64, by offset: Int) throws {
        try writer.write { db in
            var habits = try Habit.fetchAll(
                db, sql: "SELECT * FROM habit WHERE archived_at IS NULL ORDER BY sort_order, id")
            guard let from = habits.firstIndex(where: { $0.id == id }) else { throw PlanError.notFound }
            let habit = habits.remove(at: from)
            habits.insert(habit, at: min(max(0, from + offset), habits.count))
            for index in habits.indices {
                habits[index].sortOrder = index
                try habits[index].update(db)
            }
        }
    }

    public func setHabit(_ id: Int64, on day: String, ticked: Bool) throws {
        guard day <= today else { throw PlanError.futureDay }
        try writer.write { db in
            try db.execute(
                sql: ticked
                    ? "INSERT INTO habit_check (habit_id, day) VALUES (?, ?) ON CONFLICT DO NOTHING"
                    : "DELETE FROM habit_check WHERE habit_id = ? AND day = ?",
                arguments: [id, day])
        }
    }

    private func changeHabit(_ id: Int64, _ change: (inout Habit) -> Void) throws {
        try writer.write { db in
            guard var habit = try Habit.fetchOne(db, key: id) else { throw PlanError.notFound }
            change(&habit)
            try habit.update(db)
        }
    }

    // MARK: - Note

    public func saveNote(_ body: String, on day: String) throws {
        try writer.write { db in
            if body.isEmpty {
                try db.execute(sql: "DELETE FROM day_note WHERE day = ?", arguments: [day])
            } else {
                try db.execute(
                    sql: """
                        INSERT INTO day_note (day, body) VALUES (?, ?)
                        ON CONFLICT (day) DO UPDATE SET body = excluded.body
                        """, arguments: [day, body])
            }
        }
    }

    // MARK: - Shared steps

    private static func checked(_ title: String) throws -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw PlanError.titleMissing }
        return title
    }

    private static func blocks(_ db: Database, on day: String) throws -> [PlannedBlock] {
        try PlannedBlock.fetchAll(
            db, sql: "SELECT * FROM planned_block WHERE day = ? ORDER BY start_minute, id", arguments: [day])
    }

    private static func hasSession(_ db: Database, _ block: PlannedBlock) throws -> Bool {
        try Bool.fetchOne(
            db, sql: "SELECT EXISTS (SELECT 1 FROM session WHERE planned_block_id = ?)",
            arguments: [block.id]) ?? false
    }

    /// A past day also shows habits archived later, and any that were ticked on it.
    private static func habits(
        _ db: Database, on day: String, isPast: Bool, dayEnd: Int64
    ) throws -> [DayHabit] {
        let ticked = try Set(
            Int64.fetchAll(db, sql: "SELECT habit_id FROM habit_check WHERE day = ?", arguments: [day]))
        return try Habit.fetchAll(db, sql: "SELECT * FROM habit ORDER BY sort_order, id")
            .filter { habit in
                guard let archivedAt = habit.archivedAt else { return true }
                return isPast && (archivedAt >= dayEnd || ticked.contains(habit.id!))
            }
            .map { DayHabit(habit: $0, isTicked: ticked.contains($0.id!)) }
    }

    /// Segments cut at midnight. The running one counts up to now, or to when its time ran out.
    private static func segments(
        _ db: Database, in day: DateInterval, goals: [Int64: Goal], active: SessionSnapshot?, at date: Date,
        _ zone: TimeZone
    ) throws -> [DaySegment] {
        let from = day.start.unixSeconds, to = day.end.unixSeconds
        func minute(_ time: Int64) -> Int {
            time >= to ? 1440 : LocalDay.minute(of: Date(timeIntervalSince1970: TimeInterval(time)), in: zone)
        }
        return try Row.fetchAll(
            db,
            sql: """
                SELECT segment.id, segment.started_at, segment.ended_at, session.title, session.goal_id
                FROM segment JOIN session ON session.id = segment.session_id
                WHERE segment.started_at < ? AND (segment.ended_at IS NULL OR segment.ended_at > ?)
                ORDER BY segment.started_at, segment.id
                """, arguments: [to, from]
        ).compactMap { row in
            let started: Int64 = row["started_at"], goalId: Int64 = row["goal_id"]
            let closed: Int64? = row["ended_at"]
            let ended = closed ?? min(date.unixSeconds, active?.runsOutAt ?? date.unixSeconds)
            let start = max(started, from), end = min(max(ended, started), to)
            guard end >= start else { return nil }
            let first = minute(start)
            return DaySegment(
                id: row["id"], title: row["title"], goal: goals[goalId]!,
                // When the clocks go back, an end can read earlier than its start.
                minutes: first..<max(first, minute(end)), seconds: end - start)
        }
    }
}
