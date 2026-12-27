import Foundation
import GRDB
import Testing
@testable import FocusCore

/// Today is Saturday 26 December 2026 and the clock starts at 10:00 UTC. The fixture has a block from 10:00 to 12:00.
@Suite struct DayTests {
    private static let utc = TimeZone(identifier: "UTC")!
    private let today = "2026-12-26", tomorrow = "2026-12-27", yesterday = "2026-12-25"

    private func store(_ f: Fixture, _ zone: TimeZone = utc) -> DayStore {
        DayStore(database: f.database, now: f.clock.read, timeZone: { zone })
    }

    private func draft(
        _ f: Fixture, day: String = "2026-12-27", at start: Int, minutes: Int = 60, title: String = "Work"
    ) -> BlockDraft {
        BlockDraft(goalId: f.goalId, title: title, day: day, startMinute: start, minutes: minutes)
    }

    // MARK: Planning

    @Test func P1_anOverlappingBlockIsRefusedAndOneRightAfterIsAccepted() throws {
        let f = try Fixture(), days = store(f)
        try days.addBlock(draft(f, at: 9 * 60, minutes: 120, title: "First"))
        #expect(throws: PlanError.overlaps("First")) { try days.addBlock(draft(f, at: 10 * 60 + 30)) }
        try days.addBlock(draft(f, at: 11 * 60))
        #expect(try days.day(tomorrow).blocks.map(\.block.startMinute) == [540, 660])
    }

    @Test(arguments: [(480, 60, true), (480, 61, false), (570, 10, false), (400, 400, false), (660, 60, true)])
    func P1_blocksMayTouchButNotOverlap(start: Int, minutes: Int, accepted: Bool) throws {
        let f = try Fixture(), days = store(f)
        try days.addBlock(draft(f, at: 540, minutes: 120, title: "First"))
        let add = { _ = try days.addBlock(draft(f, at: start, minutes: minutes)) }
        if accepted { try add() } else { #expect(throws: PlanError.overlaps("First"), performing: add) }
        #expect(try days.day(tomorrow).blocks.count == (accepted ? 2 : 1))
    }

    @Test func P1_theSameTimeOnAnotherDayIsAccepted() throws {
        let f = try Fixture(), days = store(f)
        try days.addBlock(draft(f, at: 600))
        #expect(try days.day(tomorrow).blocks.count == 1)
    }

    @Test func aBlockCanMoveWithinItsOwnTimeButNotOntoAnother() throws {
        let f = try Fixture(), days = store(f)
        let id = try #require(try days.addBlock(draft(f, at: 540, minutes: 120)).id)
        try days.addBlock(draft(f, at: 720, title: "Later"))
        try days.updateBlock(id, draft(f, at: 570, minutes: 120, title: "Moved"))
        #expect(try days.day(tomorrow).blocks.first?.block.title == "Moved")
        #expect(throws: PlanError.overlaps("Later")) { try days.updateBlock(id, draft(f, at: 700)) }
        #expect(try days.day(tomorrow).blocks.first?.block.startMinute == 570)
    }

    @Test func aBlockMustFitInItsDay() throws {
        let f = try Fixture(), days = store(f)
        try days.addBlock(draft(f, at: 23 * 60, minutes: 60))
        #expect(throws: PlanError.outsideDay) { try days.addBlock(draft(f, at: 23 * 60 + 30, minutes: 31)) }
        #expect(throws: PlanError.outsideDay) { try days.addBlock(draft(f, at: 0, minutes: 0)) }
        #expect(throws: PlanError.outsideDay) { try days.addBlock(draft(f, at: -1)) }
    }

    @Test func aBlockWithoutATitleTakesTheGoalsName() throws {
        let f = try Fixture(), days = store(f)
        #expect(try days.addBlock(draft(f, at: 540, title: "  ")).title == "AI todo app")
    }

    @Test func pastDaysCannotBePlannedOrChanged() throws {
        let f = try Fixture(), days = store(f)
        #expect(throws: PlanError.pastDay) { try days.addBlock(draft(f, day: yesterday, at: 540)) }
        #expect(throws: PlanError.pastDay) { try days.updateBlock(f.blockId, draft(f, day: yesterday, at: 540)) }
        f.clock.advance(minutes: 24 * 60)
        #expect(throws: PlanError.pastDay) { try days.updateBlock(f.blockId, draft(f, at: 540)) }
        #expect(throws: PlanError.pastDay) { try days.deleteBlock(f.blockId) }
    }

    @Test func deletingABlockKeepsItsSession() throws {
        let f = try Fixture(), days = store(f)
        let session = try f.sessions.start(blockId: f.blockId)
        try days.deleteBlock(f.blockId)
        #expect(try days.day(today).blocks.isEmpty)
        #expect(try f.stored(session.id).session.title == "Coding")
        #expect(throws: PlanError.notFound) { try days.deleteBlock(f.blockId) }
    }

    @Test func aBlockSaysWhyItCannotStart() throws {
        let f = try Fixture(), days = store(f)
        try days.addBlock(draft(f, day: today, at: 900))
        try days.addBlock(draft(f, at: 900))
        #expect(try days.day(today).blocks.map(\.start) == [.ready, .ready])
        #expect(try days.day(tomorrow).blocks.map(\.start) == [.notToday])
        try f.sessions.start(blockId: f.blockId)
        #expect(try days.day(today).blocks.map(\.start) == [.alreadyStarted, .sessionActive("Coding")])
        try f.sessions.finish()
        try f.sessions.answer(.done)
        try f.database.writer.write { try $0.execute(sql: "UPDATE goal SET archived_at = 1") }
        #expect(try days.day(today).blocks.map(\.start) == [.alreadyStarted, .goalArchived])
    }

    @Test func theSuggestedStartIsTheNextFreeQuarterHour() throws {
        let f = try Fixture(), days = store(f)
        #expect(try days.suggestedStart(on: tomorrow) == 540)
        #expect(try days.suggestedStart(on: today) == 720)
        try days.addBlock(draft(f, day: today, at: 750))
        #expect(try days.suggestedStart(on: today) == 810)
        f.clock.advance(minutes: 4 * 60 + 1)
        #expect(try days.suggestedStart(on: today) == 14 * 60 + 15)
        f.clock.advance(minutes: 9 * 60 + 50)
        #expect(try days.suggestedStart(on: today) == 23 * 60)
    }

    // MARK: Totals and the Actual column

    @Test func theHeadingCountsAllGoalsIncludingTheRunningSession() throws {
        let f = try Fixture(), days = store(f)
        let other = try f.database.writer.write { db in
            var goal = Goal(name: "Books", color: .purple, sortOrder: 1, createdAt: 0)
            try goal.insert(db)
            return goal.id!
        }
        try days.addBlock(BlockDraft(goalId: other, title: "Read", day: today, startMinute: 780, minutes: 30))
        try f.start(minutes: 60)
        f.clock.advance(minutes: 18)
        try f.sessions.finish()
        try f.sessions.answer(.done)
        try f.sessions.start(goalId: other, title: "Read", plannedSeconds: 3600)
        f.clock.advance(minutes: 10)
        let day = try days.day(today)
        #expect(day.doneSeconds == 28 * 60)
        #expect(day.plannedMinutes == 150)
    }

    @Test func pausesShowAsGapsAndARunningSegmentStopsWhenTimeRunsOut() throws {
        let f = try Fixture(), days = store(f)
        try f.start(minutes: 60)
        f.clock.advance(minutes: 20)
        try f.sessions.pause()
        f.clock.advance(minutes: 10)
        try f.sessions.resume()
        f.clock.advance(minutes: 5)
        #expect(try days.day(today).segments.map(\.minutes) == [600..<620, 630..<635])
        f.clock.advance(minutes: 120)
        #expect(try days.day(today).segments.map(\.minutes) == [600..<620, 630..<670])
    }

    @Test func aSegmentAcrossMidnightIsSplitBetweenTheDays() throws {
        let f = try Fixture(), days = store(f)
        f.clock.advance(minutes: 13 * 60 + 30)  // 23:30
        try f.start(minutes: 60)
        f.clock.advance(minutes: 60)
        try f.sessions.tick()
        let first = try days.day(today), second = try days.day(tomorrow)
        #expect(first.segments.map(\.minutes) == [1410..<1440])
        #expect(second.segments.map(\.minutes) == [0..<30])
        #expect(first.doneSeconds == 1800 && second.doneSeconds == 1800)
    }

    @Test func daysFollowTheTimeZone() throws {
        let f = try Fixture(), days = store(f, try #require(TimeZone(identifier: "Asia/Jakarta")))
        try f.start(minutes: 60)
        f.clock.advance(minutes: 30)
        #expect(try days.day(today).segments.map(\.minutes) == [1020..<1050])
        #expect(try days.day(today).nowMinute == 1050)
    }

    @Test func theTimelineShowsSixToSixAndGrows() throws {
        let f = try Fixture(), days = store(f)
        #expect(try days.day(tomorrow).hours == 6..<18)
        try days.addBlock(draft(f, at: 5 * 60 + 30, minutes: 30))
        try days.addBlock(draft(f, at: 18 * 60, minutes: 61))
        #expect(try days.day(tomorrow).hours == 5..<20)
        f.clock.advance(minutes: 9 * 60 + 30)  // 19:30, so the line for now has to fit
        #expect(try days.day(today).hours == 6..<20)
        #expect(try days.day(tomorrow).nowMinute == nil)
    }

    // MARK: Habits

    @Test func habitsStartEmptyEachDayAndKeepTheirTicks() throws {
        let f = try Fixture(), days = store(f)
        let id = try #require(try days.addHabit("Walk").id)
        try days.setHabit(id, on: today, ticked: true)
        try days.setHabit(id, on: today, ticked: true)
        #expect(try days.day(today).habits.map(\.isTicked) == [true])
        #expect(try days.day(yesterday).habits.map(\.isTicked) == [false])
        f.clock.advance(minutes: 24 * 60)
        #expect(try days.day(tomorrow).habits.map(\.isTicked) == [false])
        #expect(try days.day(today).habits.map(\.isTicked) == [true])
        try days.setHabit(id, on: today, ticked: false)
        #expect(try days.day(today).habits.map(\.isTicked) == [false])
    }

    @Test func habitsCannotBeTickedAheadOfTime() throws {
        let f = try Fixture(), days = store(f)
        let id = try #require(try days.addHabit("Walk").id)
        #expect(throws: PlanError.futureDay) { try days.setHabit(id, on: tomorrow, ticked: true) }
    }

    @Test func habitsCanBeRenamedAndReordered() throws {
        let f = try Fixture(), days = store(f)
        for title in ["A", "B", "C"] { try days.addHabit(title) }
        let c = try #require(try days.day(today).habits.last?.id)
        try days.renameHabit(c, title: " Z ")
        try days.moveHabit(c, by: -1)
        #expect(try days.day(today).habits.map(\.habit.title) == ["A", "Z", "B"])
        #expect(throws: PlanError.titleMissing) { try days.addHabit(" ") }
        #expect(throws: PlanError.titleMissing) { try days.renameHabit(c, title: "") }
    }

    @Test func archivingAHabitKeepsPastTicks() throws {
        let f = try Fixture(), days = store(f)
        let walk = try #require(try days.addHabit("Walk").id), read = try #require(try days.addHabit("Read").id)
        try days.setHabit(walk, on: today, ticked: true)
        f.clock.advance(minutes: 24 * 60)
        try days.setHabit(read, on: tomorrow, ticked: true)
        try days.archiveHabit(walk)
        try days.archiveHabit(read)
        #expect(try days.day(tomorrow).habits.isEmpty)
        #expect(try days.day(today).habits.map(\.isTicked) == [true, false])
        f.clock.advance(minutes: 24 * 60)
        #expect(try days.day(tomorrow).habits.map(\.habit.title) == ["Read"])
    }

    // MARK: Notes

    @Test func eachDayHasItsOwnNote() throws {
        let f = try Fixture(), days = store(f)
        #expect(try days.day(today).note == "")
        try days.saveNote("Good day", on: today)
        try days.saveNote("Better", on: today)
        try days.saveNote("Past", on: yesterday)
        #expect(try days.day(today).note == "Better")
        #expect(try days.day(yesterday).note == "Past")
        try days.saveNote("", on: today)
        #expect(try days.day(today).note == "")
        #expect(try f.database.writer.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM day_note") } == 1)
    }

    // MARK: Moving between days

    @Test(arguments: [("2026-12-31", 1, "2027-01-01"), ("2027-03-01", -1, "2027-02-28"), ("2028-02-28", 1, "2028-02-29")])
    func daysAreCountedAcrossMonths(day: String, offset: Int, expected: String) {
        #expect(LocalDay.adding(offset, to: day) == expected)
    }

    @Test func aDayWithAClockChangeKeepsClockTimes() throws {
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        let interval = try #require(LocalDay.interval(of: "2026-03-08", in: newYork))
        #expect(interval.duration == 23 * 3600)
        // 09:00 on the clock is only 8 hours after midnight that day.
        #expect(LocalDay.minute(of: interval.start.addingTimeInterval(8 * 3600), in: newYork) == 540)
    }
}
