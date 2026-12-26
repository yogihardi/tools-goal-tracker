import GRDB
import Testing
@testable import FocusCore

@Suite struct SessionTests {
    let f: Fixture
    init() throws { f = try Fixture() }

    @Test func S1_startingATwoHourBlockRunsWithTwoHoursLeft() throws {
        let s = try f.sessions.start(blockId: f.blockId)
        #expect(s.session.status == .running)
        #expect(s.session.plannedBlockId == f.blockId)
        #expect(s.session.goalId == f.goalId)
        #expect(s.session.title == "Coding")
        #expect(s.remaining(at: f.clock.read()) == 2 * 3600)
        #expect(s.segments.count == 1)
        #expect(s.segments[0].endedAt == nil)
        #expect(try f.sessions.active() == s)
    }

    @Test(arguments: [SessionStatus.running, .paused, .checkin])
    func S2_aSecondSessionIsRefusedAndTheFirstIsUnchanged(status: SessionStatus) throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: 5)
        if status == .paused { try f.sessions.pause() }
        if status == .checkin { try f.sessions.finish() }
        let before = try #require(try f.sessions.active())
        #expect(before.session.status == status)

        #expect(throws: SessionError.alreadyActive) { try f.start(minutes: 30) }
        #expect(throws: SessionError.alreadyActive) { try f.sessions.start(blockId: f.blockId) }
        #expect(try f.sessions.active() == before)
    }

    @Test func S2_theDatabaseItselfRefusesASecondActiveSession() throws {
        try f.start(minutes: 60)
        #expect(throws: DatabaseError.self) {
            try f.database.writer.write { db in
                try db.execute(
                    sql: """
                        INSERT INTO session (goal_id, title, planned_seconds, status, started_at, last_seen_at)
                        VALUES (?, 'Other', 60, 'paused', 0, 0)
                        """, arguments: [f.goalId])
            }
        }
    }

    @Test func S3_pausedTimeIsNotCounted() throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: 30)
        try f.sessions.pause()
        f.clock.advance(minutes: 10)
        let s = try f.sessions.resume()
        #expect(s.session.status == .running)
        #expect(s.spent(at: f.clock.read()) == 30 * 60)
        #expect(s.segments.count == 2)
        f.clock.advance(minutes: 5)
        #expect(s.spent(at: f.clock.read()) == 35 * 60)
    }

    @Test func S4_answeringHoursLateCountsOnlyTheSessionLength() throws {
        let id = try f.start(minutes: 60).id
        f.clock.advance(minutes: 60)
        let waiting = try #require(try f.sessions.tick())
        #expect(waiting.session.status == .checkin)
        f.clock.advance(minutes: 180)
        try f.sessions.answer(.done)
        let s = try f.stored(id)
        #expect(s.session.status == .ended)
        #expect(s.session.outcome == .done)
        #expect(s.spent(at: f.clock.read()) == 60 * 60)
    }

    @Test func S4_aLateTickClosesTheSegmentAtTheExactMoment() throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: 20)
        try f.sessions.pause()
        f.clock.advance(minutes: 7)
        try f.sessions.resume()
        let resumedAt = f.clock.now
        f.clock.advance(minutes: 200)
        let s = try #require(try f.sessions.tick())
        #expect(s.session.status == .checkin)
        #expect(s.segments.last?.endedAt == resumedAt + 40 * 60)
        #expect(s.remaining(at: f.clock.read()) == 0)
    }

    @Test func S5_moreTimeThenDoneIsExtended() throws {
        let id = try f.start(minutes: 60).id
        f.clock.advance(minutes: 60)
        try f.sessions.tick()
        f.clock.advance(minutes: 30)
        let more = try f.sessions.answer(.needMoreTime)
        #expect(more.session.status == .running)
        #expect(more.remaining(at: f.clock.read()) == 15 * 60)
        f.clock.advance(minutes: 15)
        try f.sessions.tick()
        try f.sessions.answer(.done)
        let s = try f.stored(id)
        #expect(s.session.outcome == .extended)
        #expect(s.spent(at: f.clock.read()) == 75 * 60)
    }

    @Test func S5_addingTimeFromTheOpenWidgetAlsoCountsAsExtended() throws {
        let id = try f.start(minutes: 60).id
        try f.sessions.addTime()
        try f.sessions.finish()
        try f.sessions.answer(.done)
        #expect(try f.stored(id).session.outcome == .extended)
    }

    @Test func S5_moreTimeAddsToWhateverIsLeft() throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: 50)
        try f.sessions.finish()
        let s = try f.sessions.answer(.needMoreTime)
        #expect(s.remaining(at: f.clock.read()) == 25 * 60)
    }

    @Test func S6_distractedWinsOverAddedTime() throws {
        let id = try f.start(minutes: 60).id
        try f.sessions.addTime()
        f.clock.advance(minutes: 10)
        try f.sessions.finish()
        try f.sessions.answer(.distracted)
        #expect(try f.stored(id).session.outcome == .distracted)
    }

    @Test func S7_finishingEarlyLogsTheTimeSpentAsDone() throws {
        let id = try f.sessions.start(blockId: f.blockId).id
        f.clock.advance(minutes: 48)
        #expect(try f.sessions.finish().session.status == .checkin)
        f.clock.advance(minutes: 3)
        try f.sessions.answer(.done)
        let s = try f.stored(id)
        #expect(s.session.outcome == .done)
        #expect(s.spent(at: f.clock.read()) == 48 * 60)
        #expect(try f.sessions.active() == nil)
    }

    @Test func S7_finishingWhilePausedDoesNotCountThePause() throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: 20)
        try f.sessions.pause()
        f.clock.advance(minutes: 20)
        let s = try f.sessions.finish()
        #expect(s.session.status == .checkin)
        #expect(s.spent(at: f.clock.read()) == 20 * 60)
    }

    @Test func S8_theNoteSurvivesNeedingMoreTime() throws {
        try f.start(minutes: 60)
        try f.sessions.finish()
        try f.sessions.saveNote("Parser done")
        try f.sessions.answer(.needMoreTime)
        f.clock.advance(minutes: 5)
        #expect(try f.sessions.finish().session.note == "Parser done")
    }

    // Rules in 4.3 and 4.4 that have no scenario of their own.

    @Test func pressingPauseJustAfterTimeRanOutGoesToTheCheckIn() throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: 60, seconds: 2)
        let s = try f.sessions.pause()
        #expect(s.session.status == .checkin)
        #expect(s.spent(at: f.clock.read()) == 60 * 60)
    }

    @Test func addingTimeWhilePausedKeepsItPaused() throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: 10)
        try f.sessions.pause()
        let s = try f.sessions.addTime()
        #expect(s.session.status == .paused)
        #expect(s.remaining(at: f.clock.read()) == 65 * 60)
    }

    @Test func actionsThatDoNotFitTheStateAreRefused() throws {
        #expect(throws: SessionError.noActiveSession) { try f.sessions.pause() }
        try f.start(minutes: 60)
        #expect(throws: SessionError.notAllowed(.running)) { try f.sessions.resume() }
        #expect(throws: SessionError.notAllowed(.running)) { try f.sessions.answer(.done) }
        try f.sessions.finish()
        #expect(throws: SessionError.notAllowed(.checkin)) { try f.sessions.addTime() }
    }

    @Test func aClockSetBackNeverCountsNegativeTime() throws {
        try f.start(minutes: 60)
        f.clock.advance(minutes: -30)
        let s = try f.sessions.pause()
        #expect(s.session.status == .paused)
        #expect(s.spent(at: f.clock.read()) == 0)
    }
}
