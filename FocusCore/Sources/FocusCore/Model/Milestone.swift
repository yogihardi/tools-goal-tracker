import GRDB

/// A step within a goal, ticked when reached.
public struct Milestone: Record, Identifiable {
    public static let databaseTableName = "milestone"

    public internal(set) var id: Int64?
    public internal(set) var goalId: Int64
    public internal(set) var title: String
    public internal(set) var sortOrder: Int
    public internal(set) var completedAt: Int64?

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}
