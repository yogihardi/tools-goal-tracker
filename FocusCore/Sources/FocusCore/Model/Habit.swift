import GRDB

public struct Habit: Record, Identifiable {
    public static let databaseTableName = "habit"

    public internal(set) var id: Int64?
    public internal(set) var title: String
    public internal(set) var sortOrder: Int
    public internal(set) var createdAt: Int64
    public internal(set) var archivedAt: Int64?

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}
