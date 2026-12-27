import Foundation

public enum TimeText {
    /// "1 h 18 min", "2 h" or "45 min". Part minutes are dropped.
    public static func duration(_ seconds: Int64) -> String {
        let hours = seconds / 3600, minutes = seconds / 60 % 60
        if hours == 0 { return "\(minutes) min" }
        return minutes == 0 ? "\(hours) h" : "\(hours) h \(minutes) min"
    }

    /// `h:mm:ss`
    public static func clock(_ seconds: Int64) -> String {
        "\(seconds / 3600):\(twoDigits(seconds / 60 % 60)):\(twoDigits(seconds % 60))"
    }

    /// `h:mm`, or `0:ss` under a minute so it never reads 0:00 while running.
    public static func slim(_ seconds: Int64) -> String {
        seconds < 60
            ? "0:\(twoDigits(seconds))"
            : "\(seconds / 3600):\(twoDigits(seconds / 60 % 60))"
    }

    private static func twoDigits(_ value: Int64) -> String { value < 10 ? "0\(value)" : "\(value)" }
}

public enum LocalDay {
    /// The date in the given time zone, as `YYYY-MM-DD`.
    public static func string(for date: Date, in timeZone: TimeZone) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
    }

    /// The start of a stored day, or nil if the text isn't a day.
    public static func date(from day: String, in timeZone: TimeZone) -> Date? {
        try? Date(day, strategy: Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
    }

    /// The stored day that many days later, or earlier if negative.
    public static func adding(_ days: Int, to day: String) -> String {
        guard let date = date(from: day, in: .gmt) else { return day }
        return string(for: date.addingTimeInterval(TimeInterval(days) * 86400), in: .gmt)
    }

    /// Midnight to midnight. 23 or 25 hours long when the clocks change.
    static func interval(of day: String, in timeZone: TimeZone) -> DateInterval? {
        guard let start = date(from: day, in: timeZone),
            let end = date(from: adding(1, to: day), in: timeZone)
        else { return nil }
        return DateInterval(start: start, end: end)
    }

    /// Minutes since midnight as a clock shows them.
    public static func minute(of date: Date, in timeZone: TimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return parts.hour! * 60 + parts.minute!
    }

    /// The Monday of the week the date falls in, as `YYYY-MM-DD`.
    public static func monday(of date: Date, in timeZone: TimeZone) -> String {
        string(for: week(of: date, in: timeZone).start, in: timeZone)
    }

    /// Monday 00:00 to the next Monday 00:00, whatever day the Mac's own calendar starts on.
    static func week(of date: Date, in timeZone: TimeZone) -> DateInterval {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        return calendar.dateInterval(of: .weekOfYear, for: date)!
    }
}
