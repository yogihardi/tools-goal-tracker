import GRDB

public enum SessionStatus: String, Codable, Sendable {
    case running, paused, checkin, ended
}

public enum SessionOutcome: String, Codable, Sendable {
    case done, extended, distracted
}

public struct Session: Record, Identifiable {
    public static let databaseTableName = "session"

    public internal(set) var id: Int64?
    public internal(set) var goalId: Int64
    public internal(set) var plannedBlockId: Int64?
    public internal(set) var title: String
    public internal(set) var plannedSeconds: Int64
    public internal(set) var addedSeconds: Int64 = 0
    public internal(set) var status: SessionStatus
    public internal(set) var outcome: SessionOutcome?
    public internal(set) var note = ""
    public internal(set) var startedAt: Int64
    public internal(set) var endedAt: Int64?
    public internal(set) var lastSeenAt: Int64

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}

/// An unbroken run of the clock inside a session.
public struct Segment: Record, Identifiable {
    public static let databaseTableName = "segment"

    public internal(set) var id: Int64?
    public internal(set) var sessionId: Int64
    public internal(set) var startedAt: Int64
    public internal(set) var endedAt: Int64?

    public mutating func didInsert(_ inserted: InsertionSuccess) { id = inserted.rowID }
}
