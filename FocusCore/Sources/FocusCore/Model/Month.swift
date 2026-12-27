import Foundation

/// A calendar month, written `YYYY-MM`.
public struct Month: Hashable, Comparable, Sendable {
    /// Months since year 0, so moving between them is plain arithmetic.
    private let index: Int

    private init(index: Int) { self.index = index }

    public init?(_ text: String) {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, let year = Int(parts[0]), year > 0,
            let month = Int(parts[1]), (1...12).contains(month)
        else { return nil }
        index = year * 12 + month - 1
    }

    /// The month a stored day falls in.
    public init?(containing day: String) { self.init(String(day.prefix(7))) }

    public var text: String { String(format: "%04d-%02d", index / 12, index % 12 + 1) }
    public var firstDay: String { text + "-01" }
    /// Every day of the month, as `YYYY-MM-DD`.
    public var days: [String] {
        let count = Int(LocalDay.adding(-1, to: adding(1).firstDay).suffix(2))!
        return (1...count).map { text + String(format: "-%02d", $0) }
    }

    public func adding(_ months: Int) -> Month { Month(index: index + months) }
    public static func < (a: Month, b: Month) -> Bool { a.index < b.index }
}
