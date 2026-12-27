import Foundation
import GRDB
import Testing
@testable import FocusCore

/// Reports for one goal with a plan of 10 h a week from Monday 30 November 2026. "Now" is set per test, in UTC.
@Suite struct ReportTests {
    private static let utc = TimeZone(identifier: "UTC")!

    private struct World {
        let database: FocusDatabase
        let goalId: Int64

        init(
            plan: [(week: String, minutes: Int)] = [("2026-11-30", 600)], days: Weekdays = .all, created: String = "2026-01-01T08:00:00Z") throws {
            database = try .inMemory()
            goalId = try database.writer.write { db in
                var goal = Goal(
                    name: "App", color: .orange, sortOrder: 0, createdAt: try ReportTests.time(created))
                try goal.insert(db)
                for (week, minutes) in plan {
                    try db.execute(
                        sql: "INSERT INTO weekly_plan (goal_id, from_week, minutes, weekdays) VALUES (?, ?, ?, ?)",
                        arguments: [goal.id, week, minutes, days.rawValue])
                }
                return goal.id!
            }
        }

        /// A session made of the given stretches. Without an outcome it is still running.
        func log(_ stretches: [(String, String?)], _ outcome: SessionOutcome? = .done, note: String = "") throws {
            try database.writer.write { db in
                let start = try ReportTests.time(stretches[0].0)
                let end = try stretches.last?.1.map(ReportTests.time)
                var session = Session(
                    goalId: goalId, plannedBlockId: nil, title: "S", plannedSeconds: 36000,
                    status: outcome == nil ? .running : .ended, outcome: outcome, note: note, startedAt: start,
                    endedAt: outcome == nil ? nil : end, lastSeenAt: end ?? start)
                try session.insert(db)
                for (from, to) in stretches {
                    var segment = Segment(
                        sessionId: session.id!, startedAt: try ReportTests.time(from),
                        endedAt: try to.map(ReportTests.time))
                    try segment.insert(db)
                }
            }
        }

        /// One stretch starting at that hour of the day.
        func log(_ day: String, hour: Int = 9, minutes: Int = 60, _ outcome: SessionOutcome = .done, note: String = "") throws {
            let start = try ReportTests.time("\(day)T00:00:00Z") + Int64(hour) * 3600
            let format = Date.ISO8601FormatStyle()
            try log(
                [(Date(timeIntervalSince1970: TimeInterval(start)).formatted(format),
                    Date(timeIntervalSince1970: TimeInterval(start + Int64(minutes) * 60)).formatted(format))],
                outcome, note: note)
        }

        func report(_ month: String, now: String, _ zone: TimeZone = utc) throws -> Report {
            let date = try Date(now, strategy: .iso8601)
            return try ReportStore(database: database, now: { date }, timeZone: { zone })
                .report(goalId: goalId, month: try #require(Month(month)))
        }
    }

    private static func time(_ text: String) throws -> Int64 { try Date(text, strategy: .iso8601).unixSeconds }

    // MARK: Time

    @Test func R1_aSegmentAcrossMidnightIsSplitBetweenTheDays() throws {
        let w = try World()
        try w.log([("2026-12-10T23:30:00Z", "2026-12-11T00:30:00Z")])
        let report = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(report.days.count == 31)
        #expect(report.days[9].seconds == 1800 && report.days[10].seconds == 1800)
        #expect(report.totalSeconds == 3600)
        #expect(report.activeDays == 2 && report.daysSoFar == 26)
    }

    @Test func R1_aSegmentAcrossTheMonthsEndIsSplitBetweenTheMonths() throws {
        let w = try World()
        try w.log([("2026-11-30T23:30:00Z", "2026-12-01T00:30:00Z")])
        let november = try w.report("2026-11", now: "2026-12-26T12:00:00Z")
        let december = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(november.totalSeconds == 1800 && november.days.last?.seconds == 1800)
        #expect(december.totalSeconds == 1800 && december.days.first?.seconds == 1800)
        #expect(november.outcomes.done == 1 && december.outcomes.done == 0)
    }

    @Test func daysFollowTheTimeZone() throws {
        let w = try World()
        try w.log([("2026-12-10T18:00:00Z", "2026-12-10T19:00:00Z")])
        let jakarta = try #require(TimeZone(identifier: "Asia/Jakarta"))
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z", jakarta).days[10].seconds == 3600)
    }

    @Test func R4_aRunningSessionCountsInTheTotalButNotInTheOutcomes() throws {
        let w = try World()
        try w.log("2026-12-20", minutes: 30, .extended)
        try w.log([("2026-12-26T11:00:00Z", nil)], nil)
        let report = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(report.totalSeconds == 90 * 60)
        #expect(report.outcomes == Report.Outcomes(done: 0, extended: 1, distracted: 0))
    }

    @Test func pausesAreNotCounted() throws {
        let w = try World()
        try w.log([("2026-12-10T09:00:00Z", "2026-12-10T09:30:00Z"), ("2026-12-10T10:00:00Z", "2026-12-10T10:10:00Z")])
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").totalSeconds == 40 * 60)
    }

    // MARK: Plans

    @Test func R2_aWeekCutByTheMonthsEdgeGetsItsShareOfThePlan() throws {
        let report = try World().report("2026-12", now: "2027-01-10T12:00:00Z")
        #expect(report.weeks.map(\.firstDay) == ["2026-12-01", "2026-12-07", "2026-12-14", "2026-12-21", "2026-12-28"])
        #expect(report.weeks.map(\.lastDay).first == "2026-12-06" && report.weeks.map(\.lastDay).last == "2026-12-31")
        #expect(report.weeks.map(\.plannedMinutes) == [8 * 60 + 35, 600, 600, 600, 345])
        #expect(report.plannedMinutes == 515 + 1800 + 345)
        #expect(report.plannedThrough == "2026-12-31")
    }

    @Test func aCutWeekCountsOnlyThePlannedDaysInIt() throws {
        // 1 to 6 December has four weekdays, and 28 to 31 December has four.
        let december = try World(days: .workdays).report("2026-12", now: "2027-01-10T12:00:00Z")
        #expect(december.weeks.map(\.plannedMinutes) == [480, 600, 600, 600, 480])
        // November 2026 starts on a Sunday and ends on a Monday.
        let november = try World(plan: [("2026-10-05", 600)], days: .workdays).report("2026-11", now: "2027-01-10T12:00:00Z")
        #expect(november.weeks.map(\.plannedMinutes) == [0, 600, 600, 600, 600, 120])
        // Mondays and Sundays only: December's first week has just the Sunday, and its last just the Monday.
        let ends = try World(days: [.monday, .sunday]).report("2026-12", now: "2027-01-10T12:00:00Z")
        #expect(ends.weeks.map(\.plannedMinutes) == [300, 600, 600, 600, 300])
    }

    @Test func thisMonthsPlanStopsAtTheEndOfTheCurrentWeek() throws {
        let report = try World().report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(report.plannedMinutes == 515 + 1800)
        #expect(report.plannedThrough == "2026-12-27")
        #expect(report.weeks.count == 4)
        let last = try World().report("2026-12", now: "2026-12-29T12:00:00Z")
        #expect(last.plannedThrough == "2026-12-31" && last.weeks.count == 5)
    }

    @Test func R6_weeksBeforeTheGoalExistedAddNoPlannedTime() throws {
        let w = try World(plan: [("2026-12-14", 600)], created: "2026-12-16T09:00:00Z")
        let report = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(report.weeks.map(\.plannedMinutes) == [0, 0, 600, 600])
        #expect(report.plannedMinutes == 1200)
    }

    @Test func P2_eachWeekUsesThePlanItHad() throws {
        let w = try World(plan: [("2026-11-30", 600), ("2026-12-21", 360)])
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").weeks.map(\.plannedMinutes) == [515, 600, 600, 360])
    }

    @Test func eachWeekHasItsTime() throws {
        let w = try World()
        for day in ["2026-12-06", "2026-12-07", "2026-12-13", "2026-12-26"] { try w.log(day) }
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").weeks.map(\.seconds) == [3600, 7200, 0, 3600])
    }

    // MARK: Comparison

    @Test func R3_thisMonthIsComparedWithTheSameDaysOfLastMonth() throws {
        let w = try World()
        try w.log("2026-11-01")
        try w.log("2026-11-26")
        try w.log("2026-11-27", minutes: 120)
        try w.log("2026-12-05")
        let report = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(report.comparison == Report.Comparison(seconds: 7200, firstDay: "2026-11-01", lastDay: "2026-11-26"))
    }

    @Test func R7_theLastOfMarchIsComparedWithAllOfFebruaryOnly() throws {
        let w = try World()
        try w.log("2027-02-28")
        try w.log("2027-03-01", minutes: 30)
        let report = try w.report("2027-03", now: "2027-03-31T12:00:00Z")
        #expect(report.comparison == Report.Comparison(seconds: 3600, firstDay: "2027-02-01", lastDay: "2027-02-28"))
    }

    @Test func aFinishedMonthIsComparedWithAWholeMonth() throws {
        let w = try World()
        try w.log("2026-10-31")
        let report = try w.report("2026-11", now: "2026-12-05T12:00:00Z")
        #expect(report.comparison == Report.Comparison(seconds: 3600, firstDay: "2026-10-01", lastDay: "2026-10-31"))
        #expect(report.daysSoFar == 30)
    }

    @Test func thereIsNothingToCompareOnlyWhenLastMonthIsEmpty() throws {
        let w = try World()
        try w.log("2026-12-05")
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").comparison == nil)
        try w.log("2026-11-30")
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").comparison?.seconds == 0)
    }

    // MARK: Outcomes and part of the day

    @Test func R5_tooFewMorningSessionsHideThePartOfTheDay() throws {
        let w = try World()
        for day in 1...2 { try w.log("2026-12-0\(day)") }
        for day in 1...9 { try w.log("2026-12-0\(day)", hour: 14, .distracted) }
        let report = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(report.partOfDay == nil)
        #expect(report.outcomes == Report.Outcomes(done: 2, extended: 0, distracted: 9))
    }

    @Test func thePartOfTheDayComparesSharesAndIgnoresTies() throws {
        let w = try World()
        for day in 1...3 { try w.log("2026-12-0\(day)", hour: 11) }
        for day in 1...4 { try w.log("2026-12-0\(day)", hour: 12, day < 4 ? .done : .extended) }
        let report = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(report.partOfDay == Report.PartOfDay(morningDone: 3, morningTotal: 3, laterDone: 3, laterTotal: 4))
        #expect(report.partOfDay?.morningIsBetter == true)

        let tie = try World()
        for day in 1...4 { try tie.log("2026-12-0\(day)", day % 2 == 0 ? .done : .distracted) }
        for day in 1...6 { try tie.log("2026-12-0\(day)", hour: 15, day % 2 == 0 ? .done : .distracted) }
        #expect(try tie.report("2026-12", now: "2026-12-26T12:00:00Z").partOfDay == nil)
    }

    // MARK: Milestones, notes and archived goals

    @Test func P3_anUntickedMilestoneLeavesTheReport() throws {
        let w = try World()
        let date = try Date("2026-12-20T12:00:00Z", strategy: .iso8601)
        let goals = GoalStore(database: w.database, now: { date }, timeZone: { Self.utc })
        let id = try #require(try goals.addMilestone(goalId: w.goalId, title: "Launch").id)
        try goals.addMilestone(goalId: w.goalId, title: "Not reached")
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").milestones.isEmpty)
        try goals.setMilestone(id, ticked: true)
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").milestones.map(\.title) == ["Launch"])
        #expect(try w.report("2026-11", now: "2026-12-26T12:00:00Z").milestones.isEmpty)
        try goals.setMilestone(id, ticked: false)
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").milestones.isEmpty)
    }

    @Test func P4_anArchivedGoalsReportStillOpens() throws {
        let w = try World()
        try w.log("2026-12-05")
        let date = try Date("2026-12-20T12:00:00Z", strategy: .iso8601)
        try GoalStore(database: w.database, now: { date }, timeZone: { Self.utc }).archive(w.goalId)
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").totalSeconds == 3600)
        let store = ReportStore(database: w.database, now: { date }, timeZone: { Self.utc })
        #expect(try store.goals().map(\.id) == [w.goalId])
    }

    @Test func theThreeMostRecentNotesAreShown() throws {
        let w = try World()
        try w.log("2026-11-30", note: "November")
        for day in 1...4 { try w.log("2026-12-0\(day)", note: "Day \(day)") }
        try w.log("2026-12-05")
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").notes.map(\.text) == ["Day 4", "Day 3", "Day 2"])
    }

    // MARK: Chart scale and months

    @Test(arguments: [(0, 1), (20, 1), (60, 1), (61, 2), (150, 3)])
    func theChartTopIsTheBusiestDayRoundedUp(minutes: Int, hours: Int) throws {
        let w = try World()
        if minutes > 0 { try w.log("2026-12-05", minutes: minutes) }
        #expect(try w.report("2026-12", now: "2026-12-26T12:00:00Z").chartHours == hours)
    }

    @Test func monthsRunFromTheGoalsFirstToTheCurrentOne() throws {
        let w = try World(created: "2026-11-15T09:00:00Z")
        let november = try w.report("2026-11", now: "2026-12-26T12:00:00Z")
        let december = try w.report("2026-12", now: "2026-12-26T12:00:00Z")
        #expect(!november.hasPrevious && november.hasNext && !november.isCurrent)
        #expect(december.hasPrevious && !december.hasNext && december.isCurrent)
    }

    @Test func monthsAreCountedAcrossYears() throws {
        let december = try #require(Month("2026-12"))
        #expect(december.adding(1).text == "2027-01")
        #expect(december.adding(-12).text == "2025-12")
        #expect(december.adding(2).days.count == 28)
        #expect(Month("2028-02")?.days.last == "2028-02-29")
        #expect(Month(containing: "2026-12-26") == december)
        #expect(Month("2026-13") == nil && Month("soon") == nil)
    }
}
