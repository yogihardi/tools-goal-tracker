import Foundation
import GRDB
import Testing
import os
@testable import FocusCore

/// A clock the tests move by hand.
final class TestClock: Sendable {
    /// 26 December 2026, 10:00 UTC.
    static let start: Int64 = 1_798_279_200

    private let seconds = OSAllocatedUnfairLock(initialState: TestClock.start)

    var now: Int64 { seconds.withLock { $0 } }
    var read: @Sendable () -> Date {
        { [self] in Date(timeIntervalSince1970: TimeInterval(now)) }
    }
    func advance(minutes: Int64 = 0, seconds extra: Int64 = 0) {
        seconds.withLock { $0 += minutes * 60 + extra }
    }
}

/// A database with one goal and a 2 h block, plus a clock.
struct Fixture {
    let clock = TestClock()
    let database: FocusDatabase
    let sessions: SessionStore
    let goalId: Int64
    let blockId: Int64

    init(url: URL? = nil) throws {
        if let url { database = try .open(at: url) } else { database = try .inMemory() }
        sessions = SessionStore(database: database, now: clock.read)
        (goalId, blockId) = try database.writer.write { db in
            var goal = Goal(name: "AI todo app", color: .orange, sortOrder: 0, createdAt: TestClock.start)
            try goal.insert(db)
            var block = PlannedBlock(
                goalId: goal.id!, title: "Coding", day: "2026-12-26", startMinute: 600, minutes: 120)
            try block.insert(db)
            return (goal.id!, block.id!)
        }
    }

    @discardableResult
    func start(minutes: Int64) throws -> SessionSnapshot {
        try sessions.start(goalId: goalId, title: "Coding", plannedSeconds: minutes * 60)
    }

    func stored(_ id: Int64) throws -> SessionSnapshot {
        try #require(try sessions.snapshot(id: id))
    }
}

func withTemporaryDatabase(_ body: (URL) throws -> Void) throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "focus-tests-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    try body(folder.appending(path: "test.sqlite"))
}
