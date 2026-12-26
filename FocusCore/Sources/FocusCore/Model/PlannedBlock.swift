import GRDB

public struct PlannedBlock: Record, Identifiable {
    public static let databaseTableName = "planned_block"

    public var id: Int64?
    public var goalId: Int64
    public var title: String
    public var day: String
    public var startMinute: Int
    public var minutes: Int

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}
