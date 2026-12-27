import Foundation

/// Hours per day as the user types them. Plans are stored per week.
public enum DailyHours {
    /// Accepts "1.5" and "1,5". Nil if it isn't a number of hours that fits in a day,
    /// or no day is chosen.
    /// Text that still shows the current plan keeps it exactly, because not every plan divides evenly into days.
    public static func plan(from text: String, days: Weekdays, current: WeekPlan? = nil) -> WeekPlan? {
        let plain = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        if let current, current.days == days, plain == Self.text(current) { return current }
        guard !days.isEmpty, let hours = Double(plain), (0...24).contains(hours) else { return nil }
        return WeekPlan(minutes: Int((hours * 60 * Double(days.count)).rounded()), days: days)
    }

    /// "2" or "1.5", with at most two decimals.
    public static func text(_ plan: WeekPlan) -> String {
        (Double(plan.minutes) / 60 / Double(plan.days.count)).formatted(
            .number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
