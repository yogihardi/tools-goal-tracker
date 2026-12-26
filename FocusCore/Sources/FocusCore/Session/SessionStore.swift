import Foundation
import GRDB

public enum SessionError: Error, Equatable {
    case alreadyActive
    case noActiveSession
    case notAllowed(SessionStatus)
    case blockNotFound
}

public enum CheckInAnswer: Sendable {
    case done, needMoreTime, distracted
}

/// The session lifecycle. Every method returns what was saved, after it was saved.
public final class SessionStore: Sendable {
    public static let addedTime: Int64 = 15 * 60
    static let heartbeat: Int64 = 30

    private let writer: any DatabaseWriter
    private let now: @Sendable () -> Date

    public init(database: FocusDatabase, now: @escaping @Sendable () -> Date) {
        writer = database.writer
        self.now = now
    }

    // MARK: - Reading

    /// The one session that has not ended, if any.
    public func active() throws -> SessionSnapshot? {
        try writer.read { try Self.fetchActive($0) }
    }

    public func snapshot(id: Int64) throws -> SessionSnapshot? {
        try writer.read { db in
            try Session.fetchOne(db, key: id).map { try Self.withSegments($0, db) }
        }
    }

    // MARK: - Starting

    @discardableResult
    public func start(blockId: Int64) throws -> SessionSnapshot {
        try writer.write { db in
            guard let block = try PlannedBlock.fetchOne(db, key: blockId) else {
                throw SessionError.blockNotFound
            }
            return try start(
                db, goalId: block.goalId, blockId: blockId, title: block.title,
                plannedSeconds: Int64(block.minutes) * 60)
        }
    }

    @discardableResult
    public func start(goalId: Int64, title: String, plannedSeconds: Int64) throws -> SessionSnapshot {
        try writer.write { db in
            try start(db, goalId: goalId, blockId: nil, title: title, plannedSeconds: plannedSeconds)
        }
    }

    private func start(
        _ db: Database, goalId: Int64, blockId: Int64?, title: String, plannedSeconds: Int64
    ) throws -> SessionSnapshot {
        guard try Self.fetchActive(db) == nil else { throw SessionError.alreadyActive }
        let time = now().unixSeconds
        var session = Session(
            goalId: goalId, plannedBlockId: blockId, title: title, plannedSeconds: plannedSeconds,
            status: .running, startedAt: time, lastSeenAt: time)
        try session.insert(db)
        var snapshot = SessionSnapshot(session: session, segments: [])
        try Self.openSegment(in: &snapshot, at: time, db)
        return snapshot
    }

    // MARK: - While a session is active

    @discardableResult
    public func pause() throws -> SessionSnapshot {
        try change(from: [.running]) { snapshot, time, db in
            try Self.closeSegment(in: &snapshot, at: time, db)
            snapshot.session.status = .paused
        }
    }

    @discardableResult
    public func resume() throws -> SessionSnapshot {
        try change(from: [.paused]) { snapshot, time, db in
            snapshot.session.status = .running
            try Self.openSegment(in: &snapshot, at: time, db)
        }
    }

    @discardableResult
    public func addTime() throws -> SessionSnapshot {
        try change(from: [.running, .paused]) { snapshot, _, _ in
            snapshot.session.addedSeconds += Self.addedTime
        }
    }

    /// Opens the check-in now, before time has run out.
    @discardableResult
    public func finish() throws -> SessionSnapshot {
        try change(from: [.running, .paused]) { snapshot, time, db in
            try Self.closeSegment(in: &snapshot, at: time, db)
            snapshot.session.status = .checkin
        }
    }

    @discardableResult
    public func saveNote(_ note: String) throws -> SessionSnapshot {
        try change(from: [.checkin]) { snapshot, _, _ in snapshot.session.note = note }
    }

    @discardableResult
    public func answer(_ answer: CheckInAnswer) throws -> SessionSnapshot {
        try change(from: [.checkin]) { snapshot, time, db in
            switch answer {
            case .needMoreTime:
                snapshot.session.addedSeconds += Self.addedTime
                snapshot.session.status = .running
                try Self.openSegment(in: &snapshot, at: time, db)
            case .done:
                Self.end(&snapshot, snapshot.session.addedSeconds > 0 ? .extended : .done, at: time)
            case .distracted:
                Self.end(&snapshot, .distracted, at: time)
            }
        }
    }

    // MARK: - Time passing and interruptions

    /// Call about once a second. Moves to the check-in when time runs out and records that the app is alive.
    /// The time spent never depends on how often this runs.
    @discardableResult
    public func tick() throws -> SessionSnapshot? {
        guard let snapshot = try active() else { return nil }
        let time = now().unixSeconds
        guard let runsOutAt = snapshot.runsOutAt,
            time >= runsOutAt || abs(time - snapshot.session.lastSeenAt) >= Self.heartbeat
        else { return snapshot }
        // change() handles time running out, and always saves lastSeenAt.
        return try change(from: [.running]) { _, _, _ in }
    }

    /// The Mac is about to sleep, or the app is about to quit.
    @discardableResult
    public func pauseForInterruption() throws -> SessionSnapshot? {
        guard let snapshot = try active() else { return nil }
        return snapshot.session.status == .running ? try pause() : snapshot
    }

    /// Call once at launch. A session still running means the app died, so it stops at the last time it was seen.
    @discardableResult
    public func recoverAfterLaunch() throws -> SessionSnapshot? {
        try writer.write { db in
            guard var snapshot = try Self.fetchActive(db) else { return nil }
            guard snapshot.session.status == .running else { return snapshot }
            let lastSeen = snapshot.session.lastSeenAt
            if try !Self.checkInIfTimeRanOut(&snapshot, at: lastSeen, db) {
                try Self.closeSegment(in: &snapshot, at: lastSeen, db)
                snapshot.session.status = .paused
            }
            try snapshot.session.update(db)
            return snapshot
        }
    }

    // MARK: - Shared steps

    /// Applies one change in a transaction. If time had already run out, the session goes to the check-in instead.
    private func change(
        from allowed: Set<SessionStatus>,
        _ apply: (inout SessionSnapshot, _ time: Int64, Database) throws -> Void
    ) throws -> SessionSnapshot {
        try writer.write { db in
            guard var snapshot = try Self.fetchActive(db) else { throw SessionError.noActiveSession }
            guard allowed.contains(snapshot.session.status) else {
                throw SessionError.notAllowed(snapshot.session.status)
            }
            let time = now().unixSeconds
            if try !Self.checkInIfTimeRanOut(&snapshot, at: time, db) {
                try apply(&snapshot, time, db)
            }
            snapshot.session.lastSeenAt = time
            try snapshot.session.update(db)
            return snapshot
        }
    }

    private static func checkInIfTimeRanOut(
        _ snapshot: inout SessionSnapshot, at time: Int64, _ db: Database
    ) throws -> Bool {
        guard let runsOutAt = snapshot.runsOutAt, time >= runsOutAt else { return false }
        try closeSegment(in: &snapshot, at: runsOutAt, db)
        snapshot.session.status = .checkin
        return true
    }

    private static func openSegment(in snapshot: inout SessionSnapshot, at time: Int64, _ db: Database) throws {
        var segment = Segment(sessionId: snapshot.id, startedAt: time)
        try segment.insert(db)
        snapshot.segments.append(segment)
    }

    private static func closeSegment(in snapshot: inout SessionSnapshot, at time: Int64, _ db: Database) throws {
        guard let index = snapshot.segments.lastIndex(where: { $0.endedAt == nil }) else { return }
        // The clock may have been set back since the segment started.
        snapshot.segments[index].endedAt = max(time, snapshot.segments[index].startedAt)
        try snapshot.segments[index].update(db)
    }

    private static func end(_ snapshot: inout SessionSnapshot, _ outcome: SessionOutcome, at time: Int64) {
        snapshot.session.status = .ended
        snapshot.session.outcome = outcome
        snapshot.session.endedAt = time
    }

    private static func fetchActive(_ db: Database) throws -> SessionSnapshot? {
        try Session.filter(sql: "ended_at IS NULL").fetchOne(db).map { try withSegments($0, db) }
    }

    private static func withSegments(_ session: Session, _ db: Database) throws -> SessionSnapshot {
        SessionSnapshot(
            session: session,
            segments: try Segment.filter(sql: "session_id = ?", arguments: [session.id])
                .order(sql: "id").fetchAll(db))
    }
}
