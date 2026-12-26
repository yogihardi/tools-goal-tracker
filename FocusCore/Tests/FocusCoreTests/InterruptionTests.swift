import GRDB
import Testing
@testable import FocusCore

@Suite struct InterruptionTests {
    @Test func I1_sleepPausesAndIsNotCounted() throws {
        let f = try Fixture()
        try f.start(minutes: 120)
        f.clock.advance(minutes: 20)
        try f.sessions.pauseForInterruption()
        f.clock.advance(minutes: 60)
        let s = try #require(try f.sessions.active())
        #expect(s.session.status == .paused)
        #expect(s.spent(at: f.clock.read()) == 20 * 60)
    }

    @Test func I1_sleepLeavesOtherStatesAlone() throws {
        let f = try Fixture()
        #expect(try f.sessions.pauseForInterruption() == nil)
        try f.start(minutes: 60)
        try f.sessions.finish()
        #expect(try f.sessions.pauseForInterruption()?.session.status == .checkin)
    }

    @Test func I2_afterACrashTheSegmentClosesAtTheLastSeenTime() throws {
        try withTemporaryDatabase { url in
            let clock: TestClock
            do {
                let f = try Fixture(url: url)
                clock = f.clock
                try f.start(minutes: 120)
                f.clock.advance(minutes: 20)
                try f.sessions.tick()
            }
            let lastSeen = clock.now
            clock.advance(minutes: 40)

            let reopened = SessionStore(database: try .open(at: url), now: clock.read)
            let s = try #require(try reopened.recoverAfterLaunch())
            #expect(s.session.status == .paused)
            #expect(s.segments.map(\.endedAt) == [lastSeen])
            #expect(s.spent(at: clock.read()) == 20 * 60)
        }
    }

    @Test func I2_lastSeenIsSavedEveryThirtySeconds() throws {
        let f = try Fixture()
        let start = try f.start(minutes: 60).session.lastSeenAt
        f.clock.advance(seconds: 29)
        #expect(try f.sessions.tick()?.session.lastSeenAt == start)
        f.clock.advance(seconds: 1)
        #expect(try f.sessions.tick()?.session.lastSeenAt == start + 30)
    }

    @Test func I2_lastSeenIsStillSavedAfterTheClockIsSetBack() throws {
        let f = try Fixture()
        try f.start(minutes: 60)
        f.clock.advance(minutes: -30)
        #expect(try f.sessions.tick()?.session.lastSeenAt == f.clock.now)
    }

    @Test func I3_ifTimeHadRunOutByLastSeenTheCheckInShows() throws {
        let f = try Fixture()
        let started = f.clock.now
        let id = try f.start(minutes: 60).id
        // The app was seen after the end, but died before it moved to the check-in.
        try f.database.writer.write { db in
            try db.execute(
                sql: "UPDATE session SET last_seen_at = ? WHERE id = ?", arguments: [started + 3605, id])
        }
        f.clock.advance(minutes: 300)
        let s = try #require(try f.sessions.recoverAfterLaunch())
        #expect(s.session.status == .checkin)
        #expect(s.segments.last?.endedAt == started + 3600)
    }

    @Test func I3_ifTimeRanOutOnlyAfterLastSeenTheSessionIsPaused() throws {
        let f = try Fixture()
        try f.start(minutes: 60)
        f.clock.advance(minutes: 59)
        try f.sessions.tick()
        f.clock.advance(minutes: 60)
        let s = try #require(try f.sessions.recoverAfterLaunch())
        #expect(s.session.status == .paused)
        #expect(s.remaining(at: f.clock.read()) == 60)
    }

    @Test func I4_aWaitingCheckInSurvivesQuitAndReopen() throws {
        try withTemporaryDatabase { url in
            let clock: TestClock
            let before: SessionSnapshot
            do {
                let f = try Fixture(url: url)
                clock = f.clock
                try f.start(minutes: 60)
                f.clock.advance(minutes: 60)
                try f.sessions.tick()
                try f.sessions.saveNote("Half typed")
                before = try #require(try f.sessions.pauseForInterruption())
            }
            clock.advance(minutes: 90)
            let reopened = SessionStore(database: try .open(at: url), now: clock.read)
            let after = try reopened.recoverAfterLaunch()
            #expect(after?.session.status == .checkin)
            #expect(after == before)
        }
    }
}
