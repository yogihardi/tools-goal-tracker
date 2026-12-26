import Foundation
import GRDB
import Testing
@testable import FocusCore

@Suite struct WidgetTests {
    // MARK: What the widget shows

    @Test func W6_theCheckInStaysOpenWhenThePointerLeaves() {
        var widget = WidgetPresentation(status: .checkin)
        widget.expand()
        widget.collapse()
        #expect(widget.mode == .checkIn)
    }

    @Test func W6_theCheckInOpensByItselfFromTheSlimBar() {
        var widget = WidgetPresentation(status: .running)
        #expect(widget.mode == .slim)
        widget.sessionChanged(to: .checkin)
        #expect(widget.mode == .checkIn)
    }

    @Test(arguments: [SessionStatus.running, .paused])
    func anActiveSessionOpensAndCollapses(status: SessionStatus) {
        var widget = WidgetPresentation(status: status)
        widget.expand()
        #expect(widget.mode == .open)
        widget.collapse()
        #expect(widget.mode == .slim)
    }

    @Test func withNoSessionItOpensWhatsNext() {
        var widget = WidgetPresentation(status: nil)
        #expect(widget.mode == .slim)
        widget.expand()
        #expect(widget.mode == .whatsNext)
    }

    @Test func answeringTheCheckInLeadsToWhatsNextOrBackToTheSession() {
        var widget = WidgetPresentation(status: .checkin)
        widget.sessionChanged(to: nil)
        #expect(widget.mode == .whatsNext)

        widget = WidgetPresentation(status: .checkin)
        widget.sessionChanged(to: .running)
        #expect(widget.mode == .open)
    }

    // MARK: What's next

    @Test func W7_onlyBlocksWithoutASessionAreListed() throws {
        let f = try Fixture()
        let plan = PlanStore(database: f.database)
        #expect(try plan.blocksWithoutSession(on: "2026-12-26").map(\.block.id) == [f.blockId])
        try f.sessions.start(blockId: f.blockId)
        #expect(try plan.blocksWithoutSession(on: "2026-12-26").isEmpty)
        try f.sessions.finish()
        try f.sessions.answer(.done)
        #expect(try plan.blocksWithoutSession(on: "2026-12-26").isEmpty)
    }

    @Test func W7_blocksAreEarliestFirstAndOnlyForThatDay() throws {
        let f = try Fixture()
        try f.database.writer.write { db in
            for (day, start) in [("2026-12-26", 900), ("2026-12-26", 300), ("2026-12-27", 60)] {
                var block = PlannedBlock(goalId: f.goalId, title: "B", day: day, startMinute: start, minutes: 30)
                try block.insert(db)
            }
        }
        let blocks = try PlanStore(database: f.database).blocksWithoutSession(on: "2026-12-26")
        #expect(blocks.map(\.block.startMinute) == [300, 600, 900])
        #expect(blocks.first?.goal.name == "AI todo app")
    }

    @Test func archivedGoalsAreNotOffered() throws {
        let f = try Fixture()
        try f.database.writer.write { try $0.execute(sql: "UPDATE goal SET archived_at = 1") }
        let plan = PlanStore(database: f.database)
        #expect(try plan.goals().isEmpty)
        #expect(try plan.blocksWithoutSession(on: "2026-12-26").isEmpty)
    }

    @Test func sampleDataIsAddedOnce() throws {
        let plan = PlanStore(database: try .inMemory())
        try plan.addSampleData(day: "2026-12-26", at: Date())
        let count = try plan.blocksWithoutSession(on: "2026-12-26").count
        #expect(count > 0)
        try plan.addSampleData(day: "2026-12-26", at: Date())
        #expect(try plan.blocksWithoutSession(on: "2026-12-26").count == count)
    }

    // MARK: Text and days

    @Test(arguments: [(7200, "2 h"), (4680, "1 h 18 min"), (2700, "45 min"), (59, "0 min"), (3659, "1 h")])
    func durationsReadInHoursAndMinutes(seconds: Int64, text: String) {
        #expect(TimeText.duration(seconds) == text)
    }

    @Test(arguments: [(4324, "1:12"), (60, "0:01"), (59, "0:59"), (45, "0:45"), (5, "0:05"), (0, "0:00")])
    func theSlimBarShowsSecondsUnderAMinute(seconds: Int64, text: String) {
        #expect(TimeText.slim(seconds) == text)
    }

    @Test func theOpenWidgetShowsSeconds() {
        #expect(TimeText.clock(4324) == "1:12:04")
        #expect(TimeText.clock(5) == "0:00:05")
    }

    @Test func daysFollowTheTimeZone() throws {
        let date = Date(timeIntervalSince1970: TimeInterval(TestClock.start + 15 * 3600))  // 01:00 UTC on the 27th
        #expect(LocalDay.string(for: date, in: try #require(TimeZone(identifier: "UTC"))) == "2026-12-27")
        #expect(LocalDay.string(for: date, in: try #require(TimeZone(identifier: "America/New_York"))) == "2026-12-26")
    }
}
