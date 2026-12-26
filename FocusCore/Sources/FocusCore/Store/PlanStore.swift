import Foundation
import GRDB

public struct UpcomingBlock: Equatable, Sendable, Identifiable {
    public let block: PlannedBlock
    public let goal: Goal
    public var id: Int64 { block.id! }
}

/// Goals and planned blocks.
public final class PlanStore: Sendable {
    private let writer: any DatabaseWriter

    public init(database: FocusDatabase) { writer = database.writer }

    public func goal(id: Int64) throws -> Goal? {
        try writer.read { try Goal.fetchOne($0, key: id) }
    }

    /// Goals that are not archived, in the user's order.
    public func goals() throws -> [Goal] {
        try writer.read { try Self.fetchGoals($0) }
    }

    /// The day's blocks that no session came from, earliest first, including ones whose time has passed.
    public func blocksWithoutSession(on day: String) throws -> [UpcomingBlock] {
        try writer.read { db in
            let goals = Dictionary(uniqueKeysWithValues: try Self.fetchGoals(db).map { ($0.id!, $0) })
            return try PlannedBlock.fetchAll(
                db,
                sql: """
                    SELECT * FROM planned_block WHERE day = ?
                    AND NOT EXISTS (SELECT 1 FROM session WHERE planned_block_id = planned_block.id)
                    ORDER BY start_minute, id
                    """, arguments: [day]
            ).compactMap { block in goals[block.goalId].map { UpcomingBlock(block: block, goal: $0) } }
        }
    }

    private static func fetchGoals(_ db: Database) throws -> [Goal] {
        try Goal.fetchAll(db, sql: "SELECT * FROM goal WHERE archived_at IS NULL ORDER BY sort_order, id")
    }

    #if DEBUG
    /// Fills an empty day in the development database. Does nothing if the day already has blocks.
    public func addSampleData(day: String, at date: Date) throws {
        try writer.write { db in
            guard try Int.fetchOne(
                db, sql: "SELECT COUNT(*) FROM planned_block WHERE day = ?", arguments: [day]) == 0
            else { return }
            func goalId(_ name: String, _ color: GoalColor, _ order: Int) throws -> Int64 {
                if let id = try Int64.fetchOne(db, sql: "SELECT id FROM goal WHERE name = ?", arguments: [name]) {
                    return id
                }
                var goal = Goal(name: name, color: color, sortOrder: order, createdAt: date.unixSeconds)
                try goal.insert(db)
                return goal.id!
            }
            let app = try goalId("AI todo app", .orange, 0)
            let books = try goalId("Read 12 books", .purple, 1)
            for (goal, title, start, minutes) in [
                (app, "One-minute test", 480, 1), (app, "Coding", 540, 120), (books, "Reading", 780, 60),
            ] {
                var block = PlannedBlock(
                    goalId: goal, title: title, day: day, startMinute: start, minutes: minutes)
                try block.insert(db)
            }
        }
    }
    #endif
}
