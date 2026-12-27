/// Days of the week a goal is planned for. Stored as one number, with Monday as the lowest bit.
public struct Weekdays: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let monday = Weekdays(rawValue: 1)
    public static let tuesday = Weekdays(rawValue: 2)
    public static let wednesday = Weekdays(rawValue: 4)
    public static let thursday = Weekdays(rawValue: 8)
    public static let friday = Weekdays(rawValue: 16)
    public static let saturday = Weekdays(rawValue: 32)
    public static let sunday = Weekdays(rawValue: 64)

    public static let all = Weekdays(rawValue: 127)
    public static let workdays: Weekdays = [.monday, .tuesday, .wednesday, .thursday, .friday]
    /// Single days, from Monday to Sunday.
    public static let each = (0..<7).map { Weekdays(rawValue: 1 << $0) }

    public var count: Int { rawValue.nonzeroBitCount }
}

/// A goal's plan for a week.
public struct WeekPlan: Equatable, Sendable {
    /// For the whole week.
    public var minutes: Int
    public var days: Weekdays

    public init(minutes: Int, days: Weekdays) {
        self.minutes = minutes
        self.days = days
    }

    /// The share for part of a week, given as places in it (0 is Monday), to the nearest 5 minutes.
    func minutes(in part: Range<Int>) -> Int {
        let planned = part.count { days.contains(Weekdays.each[$0]) }
        if planned == days.count { return minutes }
        return Int((Double(minutes * planned) / Double(days.count) / 5).rounded()) * 5
    }
}
