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
        GoalDraft(name: name, outcome: "Ship an app", dueDay: "2027-01-31", color: .blue,
            plan: WeekPlan(minutes: minutes, days: .all))
    }

    // MARK: Weekly plans

    @Test func P2_changingTheHoursLeavesEarlierWeeksAlone() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.create(draft(minutes: 600)).id)
        f.clock.advance(minutes: Self.week)
        try goals.update(id, draft(minutes: 360))
        #expect(try goals.plan(goalId: id, week: "2026-12-21").minutes == 600)
        #expect(try goals.plan(goalId: id, week: "2026-12-28").minutes == 360)
        #expect(try goals.plan(goalId: id, week: "2027-02-01").minutes == 360)
    }

    @Test func P2_changingTwiceInAWeekKeepsTheLastChange() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.create(draft(minutes: 600)).id)
        try goals.update(id, draft(minutes: 360))
        try goals.update(id, draft(minutes: 480))
        #expect(try goals.plan(goalId: id, week: "2026-12-21").minutes == 480)
    }

    @Test func thereIsNoPlanBeforeTheGoalExisted() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.create(draft()).id)
        #expect(try goals.plan(goalId: id, week: "2026-12-14").minutes == 0)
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
        #expect(saved.weekPlan.minutes == 600)
        #expect(try goals.summaries().count == 2)
    }

    @Test func editingChangesEveryDetail() throws {
        let f = try Fixture(), goals = store(f)
        try goals.update(
            f.goalId, GoalDraft(name: "New", outcome: "", dueDay: nil, color: .purple,
                plan: WeekPlan(minutes: 90, days: .all)))
        let saved = try #require(try goals.summaries().first)
        #expect(saved.goal.name == "New")
        #expect(saved.goal.dueDay == nil)
        #expect(saved.goal.color == .purple)
        #expect(saved.weekPlan.minutes == 90)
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
        ("2", 840, 600), ("1.5", 630, 450), ("1,5", 630, 450), (" 0 ", 0, 0), ("24", 10080, 7200),
        ("", nil, nil), ("abc", nil, nil), ("-1", nil, nil), ("24.5", nil, nil), ("nan", nil, nil),
    ] as [(String, Int?, Int?)])
    func hoursPerDayBecomeAPlanForTheChosenDays(text: String, seven: Int?, five: Int?) {
        #expect(DailyHours.plan(from: text, days: .all)?.minutes == seven)
        #expect(DailyHours.plan(from: text, days: .workdays)?.minutes == five)
    }

    @Test func hoursPerDayAreWrittenWithoutExtraDigits() {
        #expect(DailyHours.text(WeekPlan(minutes: 840, days: .all)) == "2")
        #expect(DailyHours.text(WeekPlan(minutes: 600, days: .workdays)) == "2")
        #expect(DailyHours.text(WeekPlan(minutes: 600, days: .all)) == "1.43")
    }

    @Test(arguments: [Weekdays.all, .workdays, [.monday, .wednesday, .friday], .sunday])
    func savingWithoutTouchingTheHoursKeepsThePlanExactly(days: Weekdays) {
        // 10 h a week doesn't divide evenly into seven days.
        for minutes in [0, 5, 600, 601, 1000, 1440] {
            let plan = WeekPlan(minutes: minutes, days: days)
            #expect(DailyHours.plan(from: DailyHours.text(plan), days: days, current: plan) == plan)
        }
    }

    @Test func changingOnlyTheDaysKeepsTheHoursPerDay() {
        let plan = WeekPlan(minutes: 840, days: .all)
        #expect(DailyHours.plan(from: "2", days: .workdays, current: plan) == WeekPlan(minutes: 600, days: .workdays))
    }

    @Test func theDaysAreSavedAndApplyFromThisWeekOn() throws {
        let f = try Fixture(), goals = store(f)
        let id = try #require(try goals.create(draft(minutes: 600)).id)
        #expect(try goals.summaries().last?.weekPlan == WeekPlan(minutes: 600, days: .all))
        f.clock.advance(minutes: Self.week)
        // The same minutes on other days is still a change.
        var changed = draft(minutes: 600)
        changed.plan.days = .workdays
        try goals.update(id, changed)
        #expect(try goals.summaries().last?.weekPlan == WeekPlan(minutes: 600, days: .workdays))
        #expect(try goals.plan(goalId: id, week: "2026-12-21") == WeekPlan(minutes: 600, days: .all))
        #expect(try goals.plan(goalId: id, week: "2026-12-28") == WeekPlan(minutes: 600, days: .workdays))
    }

    @Test func anyDaysCanBeChosen() throws {
        let f = try Fixture(), goals = store(f)
        var chosen = draft(minutes: 360)
        chosen.plan.days = [.monday, .wednesday, .saturday]
        try goals.create(chosen)
        #expect(try goals.summaries().last?.weekPlan.days == [.monday, .wednesday, .saturday])
        #expect(DailyHours.plan(from: "2", days: chosen.plan.days)?.minutes == 360)
    }

    @Test func atLeastOneDayIsNeeded() throws {
        let f = try Fixture(), goals = store(f)
        var none = draft(minutes: 0)
        none.plan.days = []
        #expect(throws: GoalError.daysMissing) { try goals.create(none) }
        #expect(DailyHours.plan(from: "2", days: []) == nil)
        #expect(try goals.summaries().count == 1)
    }

    @Test func theDaysAreListedFromMonday() {
        #expect(Weekdays.each == [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday])
        #expect(Weekdays.all.count == 7 && Weekdays.workdays.count == 5)
        #expect(!Weekdays.workdays.contains(.saturday) && !Weekdays.workdays.contains(.sunday))
    }

    @Test func aPlanMustFitInItsDays() throws {
        let f = try Fixture(), goals = store(f)
        var tooLong = draft(minutes: 7201)
        tooLong.plan.days = .workdays
        #expect(throws: GoalError.hoursOutOfRange) { try goals.create(tooLong) }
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
