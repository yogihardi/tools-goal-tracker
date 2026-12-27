import Foundation
import GRDB

public enum GoalError: Error, Equatable {
    case nameMissing
    case hoursOutOfRange
    case notFound
    case sessionActive
    case titleMissing
    case milestoneTicked
}

/// What the user fills in for a new or edited goal.
public struct GoalDraft: Equatable, Sendable {
    public var name: String
    public var outcome: String
    public var dueDay: String?
    public var color: GoalColor
    public var weeklyMinutes: Int

    public init(name: String, outcome: String, dueDay: String?, color: GoalColor, weeklyMinutes: Int) {
        self.name = name
        self.outcome = outcome
        self.dueDay = dueDay
        self.color = color
        self.weeklyMinutes = weeklyMinutes
    }
}

/// A goal as its card shows it.
public struct GoalSummary: Equatable, Sendable, Identifiable {
    public let goal: Goal
    public let milestones: [Milestone]
    /// Time spent since Monday, including a running session.
    public let weekSeconds: Int64
    public let weekPlanMinutes: Int
    public var id: Int64 { goal.id! }
}

/// Goals with their weekly plans and milestones.
public final class GoalStore: Sendable {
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

    // MARK: - Reading

    /// Goals that are not archived, in the user's order.
    public func summaries() throws -> [GoalSummary] {
        let date = now(), zone = timeZone(), week = LocalDay.week(of: date, in: zone)
        return try writer.read { db in
            try PlanStore.fetchGoals(db).map { goal in
                GoalSummary(
                    goal: goal,
                    milestones: try Milestone.filter(sql: "goal_id = ?", arguments: [goal.id])
                        .order(sql: "sort_order, id").fetchAll(db),
                    weekSeconds: try Self.secondsSpent(
                        db, goalId: goal.id!, from: week.start.unixSeconds, to: week.end.unixSeconds, at: date),
                    weekPlanMinutes: try Self.plannedMinutes(
                        db, goalId: goal.id!, week: LocalDay.string(for: week.start, in: zone)))
            }
        }
    }

    /// The plan for the week starting on the given Monday.
    public func plannedMinutes(goalId: Int64, week: String) throws -> Int {
        try writer.read { try Self.plannedMinutes($0, goalId: goalId, week: week) }
    }

    // MARK: - Goals

    @discardableResult
    public func create(_ draft: GoalDraft) throws -> Goal {
        let draft = try Self.checked(draft)
        return try writer.write { db in
            let last = try Int.fetchOne(db, sql: "SELECT MAX(sort_order) FROM goal") ?? -1
            var goal = Goal(
                name: draft.name, outcome: draft.outcome, dueDay: draft.dueDay, color: draft.color,
                sortOrder: last + 1, createdAt: now().unixSeconds)
            try goal.insert(db)
            try setPlan(db, goalId: goal.id!, minutes: draft.weeklyMinutes)
            return goal
        }
    }

    /// A change to the hours applies from the current week on.
    public func update(_ id: Int64, _ draft: GoalDraft) throws {
        let draft = try Self.checked(draft)
        try writer.write { db in
            var goal = try Self.find(db, id)
            goal.name = draft.name
            goal.outcome = draft.outcome
            goal.dueDay = draft.dueDay
            goal.color = draft.color
            try goal.update(db)
            try setPlan(db, goalId: id, minutes: draft.weeklyMinutes)
        }
    }

    public func archive(_ id: Int64) throws {
        try writer.write { db in
            var goal = try Self.find(db, id)
            if try SessionStore.fetchActive(db)?.session.goalId == id { throw GoalError.sessionActive }
            goal.archivedAt = now().unixSeconds
            try goal.update(db)
        }
    }

    /// Moves a goal up (negative) or down the list, stopping at the ends.
    public func move(_ id: Int64, by offset: Int) throws {
        try writer.write { db in
            var goals = try PlanStore.fetchGoals(db)
            guard let from = goals.firstIndex(where: { $0.id == id }) else { throw GoalError.notFound }
            let goal = goals.remove(at: from)
            goals.insert(goal, at: min(max(0, from + offset), goals.count))
            for index in goals.indices {
                goals[index].sortOrder = index
                try goals[index].update(db)
            }
        }
    }

    // MARK: - Milestones

    @discardableResult
    public func addMilestone(goalId: Int64, title: String) throws -> Milestone {
        let title = try Self.checked(title: title)
        return try writer.write { db in
            let last = try Int.fetchOne(
                db, sql: "SELECT MAX(sort_order) FROM milestone WHERE goal_id = ?", arguments: [goalId]) ?? -1
            var milestone = Milestone(goalId: goalId, title: title, sortOrder: last + 1)
            try milestone.insert(db)
            return milestone
        }
    }

    public func renameMilestone(_ id: Int64, title: String) throws {
        let title = try Self.checked(title: title)
        try changeMilestone(id) { $0.title = title }
    }

    /// Ticking stores the time, and ticking again keeps the first one. Unticking clears it.
    public func setMilestone(_ id: Int64, ticked: Bool) throws {
        let time = now().unixSeconds
        try changeMilestone(id) { $0.completedAt = ticked ? $0.completedAt ?? time : nil }
    }

    /// Ticked milestones belong to a report, so they must be unticked first.
    public func deleteMilestone(_ id: Int64) throws {
        try writer.write { db in
            guard let milestone = try Milestone.fetchOne(db, key: id) else { throw GoalError.notFound }
            guard milestone.completedAt == nil else { throw GoalError.milestoneTicked }
            try milestone.delete(db)
        }
    }

    // MARK: - Shared steps

    private func changeMilestone(_ id: Int64, _ change: (inout Milestone) -> Void) throws {
        try writer.write { db in
            guard var milestone = try Milestone.fetchOne(db, key: id) else { throw GoalError.notFound }
            change(&milestone)
            try milestone.update(db)
        }
    }

    private static func checked(_ draft: GoalDraft) throws -> GoalDraft {
        var draft = draft
        draft.name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.outcome = draft.outcome.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draft.name.isEmpty else { throw GoalError.nameMissing }
        guard WeeklyHours.allowed.contains(draft.weeklyMinutes) else { throw GoalError.hoursOutOfRange }
        return draft
    }

    private static func checked(title: String) throws -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { throw GoalError.titleMissing }
        return title
    }

    private static func find(_ db: Database, _ id: Int64) throws -> Goal {
        guard let goal = try Goal.fetchOne(db, key: id) else { throw GoalError.notFound }
        return goal
    }

    private func setPlan(_ db: Database, goalId: Int64, minutes: Int) throws {
        let week = LocalDay.monday(of: now(), in: timeZone())
        guard try Self.plannedMinutes(db, goalId: goalId, week: week) != minutes else { return }
        try db.execute(
            sql: """
                INSERT INTO weekly_plan (goal_id, from_week, minutes) VALUES (?, ?, ?)
                ON CONFLICT (goal_id, from_week) DO UPDATE SET minutes = excluded.minutes
                """, arguments: [goalId, week, minutes])
    }

    private static func plannedMinutes(_ db: Database, goalId: Int64, week: String) throws -> Int {
        try Int.fetchOne(
            db,
            sql: """
                SELECT minutes FROM weekly_plan WHERE goal_id = ? AND from_week <= ?
                ORDER BY from_week DESC LIMIT 1
                """, arguments: [goalId, week]) ?? 0
    }

    /// Time on a goal inside a stretch of time. Segments that cross its edges are cut there.
    private static func secondsSpent(
        _ db: Database, goalId: Int64, from: Int64, to: Int64, at date: Date
    ) throws -> Int64 {
        let closed = try Int64.fetchOne(
            db,
            sql: """
                SELECT SUM(MIN(segment.ended_at, :to) - MAX(segment.started_at, :from))
                FROM segment JOIN session ON session.id = segment.session_id
                WHERE session.goal_id = :goal AND segment.started_at < :to AND segment.ended_at > :from
                """, arguments: ["goal": goalId, "from": from, "to": to]) ?? 0
        guard let active = try SessionStore.fetchActive(db), active.session.goalId == goalId,
            let open = active.openSegment, let runsOutAt = active.runsOutAt
        else { return closed }
        return closed + max(0, min(date.unixSeconds, runsOutAt, to) - max(open.startedAt, from))
    }
}
