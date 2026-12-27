import Foundation

/// Hours per day as the user types them. Plans are stored per week, counting all seven days.
public enum DailyHours {
    /// Accepts "1.5" and "1,5". Nil if it isn't a number of hours that fits in a day.
    /// Text that still shows the current plan keeps it exactly, because not every plan divides evenly by seven.
    public static func weeklyMinutes(from text: String, current: Int? = nil) -> Int? {
        let plain = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        if let current, plain == Self.text(weeklyMinutes: current) { return current }
        guard let hours = Double(plain), (0...24).contains(hours) else { return nil }
        return Int((hours * 60 * 7).rounded())
    }

    /// "2" or "1.5", with at most two decimals.
    public static func text(weeklyMinutes: Int) -> String {
        (Double(weeklyMinutes) / 60 / 7).formatted(
            .number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
