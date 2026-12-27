import FocusCore
import Foundation

enum GoalsSheet: Identifiable {
    case new
    case edit(GoalSummary)
    case start(GoalSummary)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let summary): "edit \(summary.id)"
        case .start(let summary): "start \(summary.id)"
        }
    }
}

/// Connects the Goals screen to its store. Shows only what has been saved.
@MainActor
@Observable
final class GoalsModel {
    private(set) var summaries: [GoalSummary] = []
    var errorText: String? { actionError ?? readError }
    private var actionError: String?
    /// Goes away by itself once reading works again.
    private var readError: String?
    var sheet: GoalsSheet? { didSet { actionError = nil } }

    private let store: GoalStore
    private let focus: FocusModel

    init(database: FocusDatabase, focus: FocusModel) {
        store = GoalStore(database: database, now: { Date() }, timeZone: { .current })
        self.focus = focus
        refresh()
    }

    func refresh() {
        do {
            let latest = try store.summaries()
            if latest != summaries { summaries = latest }
            readError = nil
        } catch { readError = text(for: error) }
    }

    // MARK: - Actions. Each returns whether it was saved.

    func save(_ draft: GoalDraft, to goal: Goal?) -> Bool {
        perform {
            if let id = goal?.id { try store.update(id, draft) } else { try store.create(draft) }
        }
    }

    @discardableResult
    func archive(_ summary: GoalSummary) -> Bool { perform { try store.archive(summary.id) } }

    @discardableResult
    func move(_ summary: GoalSummary, by offset: Int) -> Bool {
        perform { try store.move(summary.id, by: offset) }
    }

    func addMilestone(_ title: String, to summary: GoalSummary) -> Bool {
        perform { try store.addMilestone(goalId: summary.id, title: title) }
    }

    func rename(_ milestone: Milestone, to title: String) -> Bool {
        change(milestone) { try store.renameMilestone($0, title: title) }
    }

    @discardableResult
    func set(_ milestone: Milestone, ticked: Bool) -> Bool {
        change(milestone) { try store.setMilestone($0, ticked: ticked) }
    }

    @discardableResult
    func delete(_ milestone: Milestone) -> Bool { change(milestone) { try store.deleteMilestone($0) } }

    // MARK: - Shared steps

    private func change(_ milestone: Milestone, _ action: (Int64) throws -> Void) -> Bool {
        perform { if let id = milestone.id { try action(id) } }
    }

    private func perform(_ action: () throws -> Void) -> Bool {
        do {
            try action()
            actionError = nil
            refresh()
            focus.planChanged()
            return true
        } catch {
            actionError = text(for: error)
            return false
        }
    }

    private func text(for error: any Error) -> String {
        switch error as? GoalError {
        case .nameMissing: "Give the goal a name."
        case .hoursOutOfRange: "Hours per day must be between 0 and 24."
        case .daysMissing: "Choose at least one day."
        case .titleMissing: "Give the milestone a title."
        case .sessionActive: "This goal has a session in progress. Finish it, then archive the goal."
        case .milestoneTicked: "Untick the milestone before deleting it."
        case .notFound, nil: "That couldn't be saved or read. \(error.localizedDescription)"
        }
    }
}
