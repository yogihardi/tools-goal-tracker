import Foundation
import GRDB
import Testing
@testable import FocusCore

/// The clock starts on Saturday 26 December 2026, 10:00 UTC. That week's Monday is the 21st.
@Suite struct GoalTests {
    private static let week: Int64 = 7 * 24 * 60
    private static let utc = TimeZone(identifier: "UTC")!

    private func store(_ f: Fixture, _ zone: TimeZone = utc) -> GoalStore {
        GoalStore(database: f.database, now: f.clock.read, timeZone: { zone })
    }

    private func draft(_ name: String = "Learn Swift", minutes: Int = 600) -> GoalDraft {
        GoalDraft(name: name, outcome: "Ship an app", dueDay: "2027-01-31", color: .blue, weeklyMinutes: minutes)
    }

    // MARK: Weekly plans

    @Test func P2_changingTheHoursLeavesEarlierWeeksAlone() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.create(draft(minutes: 600)).id)
        f.clock.advance(minutes: Self.week)
        try goals.update(id, draft(minutes: 360))
        #expect(try goals.plannedMinutes(goalId: id, week: "2026-12-21") == 600)
        #expect(try goals.plannedMinutes(goalId: id, week: "2026-12-28") == 360)
        #expect(try goals.plannedMinutes(goalId: id, week: "2027-02-01") == 360)
    }

    @Test func P2_changingTwiceInAWeekKeepsTheLastChange() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.create(draft(minutes: 600)).id)
        try goals.update(id, draft(minutes: 360))
        try goals.update(id, draft(minutes: 480))
        #expect(try goals.plannedMinutes(goalId: id, week: "2026-12-21") == 480)
    }

    @Test func thereIsNoPlanBeforeTheGoalExisted() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.create(draft()).id)
        #expect(try goals.plannedMinutes(goalId: id, week: "2026-12-14") == 0)
    }

    @Test(arguments: [
        ("2026-12-21T00:00:00Z", "2026-12-21"), ("2026-12-27T23:59:59Z", "2026-12-21"),
        ("2026-12-28T00:00:00Z", "2026-12-28"), ("2027-01-01T12:00:00Z", "2026-12-28"),
    ])
    func weeksStartOnMonday(time: String, monday: String) throws {
        let date = try Date(time, strategy: .iso8601)
        #expect(LocalDay.monday(of: date, in: Self.utc) == monday)
    }

    @Test func theWeekFollowsTheTimeZone() throws {
        let jakarta = try #require(TimeZone(identifier: "Asia/Jakarta"))
        let date = try Date("2026-12-27T18:00:00Z", strategy: .iso8601)
        #expect(LocalDay.monday(of: date, in: jakarta) == "2026-12-28")
        #expect(LocalDay.monday(of: date, in: Self.utc) == "2026-12-21")
    }

    @Test(arguments: ["UTC", "Asia/Jakarta", "America/New_York"])
    func aStoredDayReadsBackAsTheSameDay(zone: String) throws {
        let zone = try #require(TimeZone(identifier: zone))
        let date = try #require(LocalDay.date(from: "2027-01-31", in: zone))
        #expect(LocalDay.string(for: date, in: zone) == "2027-01-31")
        #expect(LocalDay.date(from: "soon", in: zone) == nil)
    }

    // MARK: Milestones

    @Test func P3_tickingStoresTheTimeAndUntickingClearsIt() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.addMilestone(goalId: f.goalId, title: "First build").id)
        try goals.setMilestone(id, ticked: true)
        #expect(try goals.summaries().first?.milestones.first?.completedAt == TestClock.start)
        f.clock.advance(minutes: 5)
        try goals.setMilestone(id, ticked: true)
        #expect(try goals.summaries().first?.milestones.first?.completedAt == TestClock.start)
        try goals.setMilestone(id, ticked: false)
        #expect(try goals.summaries().first?.milestones.first?.completedAt == nil)
    }

    @Test func milestonesKeepTheirOrderAndCanBeRenamed() throws {
        let f = try Fixture(), goals = store(f)
        for title in ["A", "B", "C"] { try goals.addMilestone(goalId: f.goalId, title: title) }
        let first = try #require(try goals.summaries().first?.milestones.first?.id)
        try goals.renameMilestone(first, title: " Z ")
        #expect(try goals.summaries().first?.milestones.map(\.title) == ["Z", "B", "C"])
        #expect(throws: GoalError.titleMissing) { try goals.renameMilestone(first, title: " ") }
        #expect(throws: GoalError.titleMissing) { try goals.addMilestone(goalId: f.goalId, title: "") }
    }

    @Test func onlyAnUntickedMilestoneCanBeDeleted() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.addMilestone(goalId: f.goalId, title: "A").id)
        try goals.setMilestone(id, ticked: true)
        #expect(throws: GoalError.milestoneTicked) { try goals.deleteMilestone(id) }
        try goals.setMilestone(id, ticked: false)
        try goals.deleteMilestone(id)
        #expect(try goals.summaries().first?.milestones.isEmpty == true)
    }

    // MARK: Archiving

    @Test func P4_anArchivedGoalLeavesGoalsAndWhatsNextButKeepsItsHistory() throws {
        let f = try Fixture(), goals = store(f), plan = PlanStore(database: f.database)
        let session = try f.start(minutes: 30)
        f.clock.advance(minutes: 30)
        try f.sessions.tick()
        try f.sessions.answer(.done)
        try goals.archive(f.goalId)
        #expect(try goals.summaries().isEmpty)
        #expect(try plan.goals().isEmpty)
        #expect(try plan.blocksWithoutSession(on: "2026-12-26").isEmpty)
        #expect(try plan.goal(id: f.goalId)?.archivedAt == f.clock.now)
        #expect(try f.stored(session.id).spent(at: f.clock.read()) == 30 * 60)
    }

    @Test func aGoalWithAnActiveSessionCannotBeArchived() throws {
        let f = try Fixture(), goals = store(f)
        try f.start(minutes: 30)
        #expect(throws: GoalError.sessionActive) { try goals.archive(f.goalId) }
        #expect(try goals.summaries().count == 1)
    }

    // MARK: Creating, editing and ordering

    @Test func aNewGoalIsSavedLastWithItsDetailsTrimmed() throws {
        let f = try Fixture(), goals = store(f)
        try goals.create(draft("  Learn Swift "))
        let saved = try #require(try goals.summaries().last)
        #expect(saved.goal.name == "Learn Swift")
        #expect(saved.goal.outcome == "Ship an app")
        #expect(saved.goal.dueDay == "2027-01-31")
        #expect(saved.goal.color == .blue)
        #expect(saved.weekPlanMinutes == 600)
        #expect(try goals.summaries().count == 2)
    }

    @Test func editingChangesEveryDetail() throws {
        let f = try Fixture(), goals = store(f)
        try goals.update(
            f.goalId, GoalDraft(name: "New", outcome: "", dueDay: nil, color: .purple, weeklyMinutes: 90))
        let saved = try #require(try goals.summaries().first)
        #expect(saved.goal.name == "New")
        #expect(saved.goal.dueDay == nil)
        #expect(saved.goal.color == .purple)
        #expect(saved.weekPlanMinutes == 90)
    }

    @Test func invalidDetailsAreRefusedAndNothingIsSaved() throws {
        let f = try Fixture(), goals = store(f)
        #expect(throws: GoalError.nameMissing) { try goals.create(draft("  ")) }
        #expect(throws: GoalError.hoursOutOfRange) { try goals.create(draft(minutes: -1)) }
        #expect(throws: GoalError.hoursOutOfRange) { try goals.update(f.goalId, draft(minutes: 168 * 60 + 1)) }
        #expect(throws: GoalError.notFound) { try goals.update(999, draft()) }
        #expect(try goals.summaries().map(\.goal.name) == ["AI todo app"])
    }

    @Test func goalsMoveOnePlaceAndStopAtTheEnds() throws {
        let f = try Fixture(), goals = store(f)
        try goals.create(draft("B"))
        let c = try #require(try goals.create(draft("C")).id)
        try goals.move(c, by: -1)
        #expect(try goals.summaries().map(\.goal.name) == ["AI todo app", "C", "B"])
        try goals.move(c, by: -1)
        try goals.move(c, by: -1)
        #expect(try goals.summaries().map(\.goal.name) == ["C", "AI todo app", "B"])
    }

    @Test(arguments: [
        ("10", 600), ("7.5", 450), ("7,5", 450), (" 0 ", 0), ("168", 10080),
        ("", nil), ("abc", nil), ("-1", nil), ("169", nil), ("nan", nil),
    ] as [(String, Int?)])
    func hoursAreReadFromText(text: String, minutes: Int?) {
        #expect(WeeklyHours.minutes(from: text) == minutes)
    }

    @Test func hoursAreWrittenWithoutExtraDigits() {
        #expect(WeeklyHours.text(600) == "10")
        #expect(WeeklyHours.text(450) == "7.5")
        #expect([0, 5, 20, 125, 599].allSatisfy { WeeklyHours.minutes(from: WeeklyHours.text($0)) == $0 })
    }

    // MARK: Time this week

    @Test func timeThisWeekIncludesTheRunningSessionUpToItsEnd() throws {
        let f = try Fixture(), goals = store(f)
        try f.start(minutes: 60)
        f.clock.advance(minutes: 20)
        #expect(try goals.summaries().first?.weekSeconds == 20 * 60)
        f.clock.advance(minutes: 100)
        #expect(try goals.summaries().first?.weekSeconds == 60 * 60)
    }

    @Test func aSessionAcrossMondayMidnightCountsOnlyThisWeeksPart() throws {
        let f = try Fixture(), goals = store(f)
        f.clock.advance(minutes: 37 * 60 + 30)  // Sunday 23:30
        try f.start(minutes: 60)
        f.clock.advance(minutes: 29)
        #expect(try goals.summaries().first?.weekSeconds == 29 * 60)
        f.clock.advance(minutes: 31)
        #expect(try goals.summaries().first?.weekSeconds == 30 * 60)
    }

    @Test func timeOnOtherGoalsIsNotCounted() throws {
        let f = try Fixture(), goals = store(f)
        try goals.create(draft())
        try f.start(minutes: 60)
        f.clock.advance(minutes: 20)
        #expect(try goals.summaries().map(\.weekSeconds) == [20 * 60, 0])
    }
}
