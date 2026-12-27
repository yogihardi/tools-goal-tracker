import Foundation
import GRDB
import Testing
@testable import FocusCore

@Suite struct DatabaseTests {
    @Test func aFileThatIsNotADatabaseIsReportedAndLeftAlone() throws {
        try withTemporaryDatabase { url in
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let bytes = Data(repeating: 0x41, count: 4096)
            try bytes.write(to: url)
            do {
                _ = try FocusDatabase.open(at: url)
                Issue.record("Opening should have failed")
            } catch let error as DatabaseOpenError {
                #expect(error.url == url)
            }
            #expect(try Data(contentsOf: url) == bytes)
        }
    }

    @Test func aDatabaseFromANewerVersionIsRefused() throws {
        try withTemporaryDatabase { url in
            do {
                let database = try FocusDatabase.open(at: url)
                try database.writer.write {
                    try $0.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('v999')")
                }
            }
            #expect(throws: DatabaseOpenError.self) { try FocusDatabase.open(at: url) }
        }
    }

    @Test func aDatabaseFromTheFirstVersionKeepsItsPlansForEveryDay() throws {
        try withTemporaryDatabase { url in
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            do {
                let old = try DatabaseQueue(path: url.path(percentEncoded: false))
                try FocusDatabase.migrator.migrate(old, upTo: "v1")
                try old.write {
                    try $0.execute(
                        sql: """
                            INSERT INTO goal (id, name, color, sort_order, created_at) VALUES (1, 'Old', 'blue', 0, 0);
                            INSERT INTO weekly_plan VALUES (1, '2026-12-21', 600);
                            """)
                }
            }
            let goals = GoalStore(
                database: try .open(at: url), now: TestClock().read, timeZone: { TimeZone(identifier: "UTC")! })
            #expect(try goals.summaries().map(\.goal.name) == ["Old"])
            #expect(try goals.summaries().first?.weekPlan == WeekPlan(minutes: 600, days: .all))
        }
    }

    @Test func reopeningKeepsData() throws {
        try withTemporaryDatabase { url in
            _ = try Fixture(url: url)
            let goals = try FocusDatabase.open(at: url).writer.read { try Goal.fetchAll($0) }
            #expect(goals.map(\.name) == ["AI todo app"])
        }
    }

    @Test func foreignKeysAreEnforced() throws {
        let f = try Fixture()
        #expect(throws: DatabaseError.self) {
            try f.sessions.start(goalId: 999, title: "Nothing", plannedSeconds: 60)
        }
        #expect(try f.sessions.active() == nil)
    }
}
