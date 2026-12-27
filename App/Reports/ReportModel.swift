import FocusCore
import Foundation

/// Connects the Reports screen to its store.
@MainActor
@Observable
final class ReportModel {
    private(set) var goals: [Goal] = []
    private(set) var goalId: Int64?
    private(set) var month: Month
    private(set) var report: Report?
    private(set) var errorText: String?

    private let store: ReportStore

    init(database: FocusDatabase) {
        store = ReportStore(database: database, now: { Date() }, timeZone: { .current })
        month = store.currentMonth
    }

    func refresh() {
        do {
            goals = try store.goals()
            if !goals.contains(where: { $0.id == goalId }) { goalId = goals.first?.id }
            let latest = try goalId.map { try store.report(goalId: $0, month: month) }
            if latest != report { report = latest }
            errorText = nil
        } catch {
            errorText = "That couldn't be read. \(error.localizedDescription)"
        }
    }

    func choose(_ goal: Goal) {
        goalId = goal.id
        refresh()
    }

    func move(by months: Int) {
        month = month.adding(months)
        refresh()
    }

    func showThisMonth(for goal: Goal) {
        month = store.currentMonth
        choose(goal)
    }
}
