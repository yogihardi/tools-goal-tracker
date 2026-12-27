/// One goal's month (spec 5.3).
public struct Report: Equatable, Sendable {
    public struct Day: Equatable, Sendable, Identifiable {
        public let day: String
        public let seconds: Int64
        public var id: String { day }
    }

    /// A Monday to Sunday week, cut at the month's edges.
    public struct Week: Equatable, Sendable, Identifiable {
        public let firstDay: String
        public let lastDay: String
        public let seconds: Int64
        public let plannedMinutes: Int
        public var id: String { firstDay }
    }

    /// Time in the matching part of the month before.
    public struct Comparison: Equatable, Sendable {
        public let seconds: Int64
        public let firstDay: String
        public let lastDay: String
    }

    public struct Outcomes: Equatable, Sendable {
        public var done = 0
        public var extended = 0
        public var distracted = 0
        public var total: Int { done + extended + distracted }
    }

    /// How often sessions ended as planned, before and after noon.
    public struct PartOfDay: Equatable, Sendable {
        public let morningDone: Int
        public let morningTotal: Int
        public let laterDone: Int
        public let laterTotal: Int
        public var morningIsBetter: Bool { morningDone * laterTotal > laterDone * morningTotal }

        /// Nil unless both parts have at least three sessions and their shares differ.
        init?(morningDone: Int, morningTotal: Int, laterDone: Int, laterTotal: Int) {
            guard morningTotal >= 3, laterTotal >= 3, morningDone * laterTotal != laterDone * morningTotal
            else { return nil }
            self.morningDone = morningDone
            self.morningTotal = morningTotal
            self.laterDone = laterDone
            self.laterTotal = laterTotal
        }
    }

    public struct Note: Equatable, Sendable, Identifiable {
        public let id: Int64
        public let day: String
        public let title: String
        public let text: String
    }

    public let goal: Goal
    public let month: Month
    public let isCurrent: Bool
    public let hasPrevious: Bool
    /// Every day of the month, including ones still to come.
    public let days: [Day]
    /// Weeks that have started.
    public let weeks: [Week]
    public let daysSoFar: Int
    /// Nil when the month before has no time at all.
    public let comparison: Comparison?
    public let outcomes: Outcomes
    public let partOfDay: PartOfDay?
    public let milestones: [Milestone]
    /// Newest first, at most three.
    public let notes: [Note]

    public var hasNext: Bool { !isCurrent }
    public var totalSeconds: Int64 { days.reduce(0) { $0 + $1.seconds } }
    public var plannedMinutes: Int { weeks.reduce(0) { $0 + $1.plannedMinutes } }
    /// The last day the planned time covers.
    public var plannedThrough: String { weeks.last?.lastDay ?? month.firstDay }
    public var activeDays: Int { days.count { $0.seconds > 0 } }
    /// The top of the daily chart, in whole hours.
    public var chartHours: Int { max(1, Int(((days.map(\.seconds).max() ?? 0) + 3599) / 3600)) }
}
