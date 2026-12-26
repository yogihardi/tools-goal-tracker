import GRDB

public enum GoalColor: String, Codable, Sendable, CaseIterable {
    case orange, purple, blue
}

public struct Goal: Record, Identifiable {
    public static let databaseTableName = "goal"

    public var id: Int64?
    public var name: String
    public var outcome = ""
    public var dueDay: String?
    public var color: GoalColor
    public var sortOrder: Int
    public var createdAt: Int64
    public var archivedAt: Int64?

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}
