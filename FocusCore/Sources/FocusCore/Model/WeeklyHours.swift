import Foundation

/// Hours per week as the user types them, stored as minutes.
public enum WeeklyHours {
    static let allowed = 0...(168 * 60)

    /// Accepts "7.5" and "7,5". Nil if it isn't a number of hours that fits in a week.
    public static func minutes(from text: String) -> Int? {
        let plain = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard let hours = Double(plain), (0...168).contains(hours) else { return nil }
        return Int((hours * 60).rounded())
    }

    /// "10" or "7.5". Two decimals are enough to get the same minutes back.
    public static func text(_ minutes: Int) -> String {
        (Double(minutes) / 60).formatted(
            .number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
    }
}
