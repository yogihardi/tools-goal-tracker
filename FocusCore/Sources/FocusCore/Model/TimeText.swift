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
}
