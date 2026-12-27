import FocusCore
import Foundation

enum BlockSheet: Identifiable {
    case new(day: String, startMinute: Int)
    case edit(DayBlock)

    var id: String {
        switch self {
        case .new: "new"
        case .edit(let block): "edit \(block.id)"
        }
    }
}

/// Connects the Today screen to its store. Shows only what has been saved, apart from a note being typed.
@MainActor
@Observable
final class DayModel {
    private(set) var day: String
    private(set) var summary: DaySummary?
    /// Goals a block can be planned for.
    private(set) var goals: [Goal] = []
    private(set) var noteText = ""
    var errorText: String? { actionError ?? readError }
    private var actionError: String?
    /// Goes away by itself once reading works again.
    private var readError: String?
    var sheet: BlockSheet? { didSet { actionError = nil } }

    @ObservationIgnored private var today: String
    /// True from the first keystroke until the note is saved.
    @ObservationIgnored private var noteIsWaiting = false
    @ObservationIgnored private var noteTask: Task<Void, Never>?
    private let store: DayStore
    private let plan: PlanStore
    private let focus: FocusModel

    init(database: FocusDatabase, focus: FocusModel) {
        store = DayStore(database: database, now: { Date() }, timeZone: { .current })
        plan = PlanStore(database: database)
        self.focus = focus
        today = store.today
        day = store.today
        refresh()
    }

    func refresh() {
        // If today was showing when midnight passed, move on to the new day.
        let current = store.today
        if current != today {
            let wasShowingToday = day == today
            today = current
            if wasShowingToday { return show(current) }
        }
        do {
            let latest = try store.day(day)
            if latest != summary { summary = latest }
            if !noteIsWaiting, noteText != latest.note { noteText = latest.note }
            goals = try plan.goals()
            readError = nil
        } catch { readError = text(for: error) }
    }

    // MARK: - Moving between days

    var isToday: Bool { day == today }
    func move(by days: Int) { show(LocalDay.adding(days, to: day)) }
    func showToday() { show(store.today) }

    private func show(_ newDay: String) {
        // Never leave a day while its note is unsaved.
        guard newDay != day, saveNoteNow() else { return }
        day = newDay
        actionError = nil
        refresh()
    }

    // MARK: - Planning

    func planBlock() {
        do { sheet = .new(day: day, startMinute: try store.suggestedStart(on: day)) } catch { actionError = text(for: error) }
    }

    func save(_ draft: BlockDraft, to block: DayBlock?) -> Bool {
        perform {
            if let block { try store.updateBlock(block.id, draft) } else { try store.addBlock(draft) }
        }
    }

    func delete(_ block: DayBlock) -> Bool { perform { try store.deleteBlock(block.id) } }

    // MARK: - Habits

    func addHabit(_ title: String) -> Bool { perform { try store.addHabit(title) } }
    func rename(_ habit: DayHabit, to title: String) -> Bool {
        perform { try store.renameHabit(habit.id, title: title) }
    }
    @discardableResult
    func archive(_ habit: DayHabit) -> Bool { perform { try store.archiveHabit(habit.id) } }
    @discardableResult
    func move(_ habit: DayHabit, by offset: Int) -> Bool {
        perform { try store.moveHabit(habit.id, by: offset) }
    }
    @discardableResult
    func set(_ habit: DayHabit, ticked: Bool) -> Bool {
        perform { try store.setHabit(habit.id, on: day, ticked: ticked) }
    }

    // MARK: - Note

    /// Saves one second after typing stops. The editor can send its text again as it closes, so text for
    /// another day is ignored.
    func noteChanged(_ text: String, on editedDay: String) {
        guard editedDay == day, text != noteText else { return }
        noteText = text
        noteIsWaiting = true
        noteTask?.cancel()
        noteTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { self?.saveNoteNow() }
        }
    }

    /// Returns false if there was a note to save and it couldn't be saved.
    @discardableResult
    func saveNoteNow() -> Bool {
        noteTask?.cancel()
        guard noteIsWaiting else { return true }
        do {
            try store.saveNote(noteText, on: day)
            noteIsWaiting = false
            return true
        } catch {
            actionError = text(for: error)
            return false
        }
    }

    // MARK: - Shared steps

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
        switch error as? PlanError {
        case .overlaps(let title): "This overlaps \u{201C}\(title)\u{201D}. Choose another time or length."
        case .outsideDay: "The block has to end by midnight."
        case .pastDay: "That day is over, so its plan can't change."
        case .futureDay: "Habits can't be ticked ahead of time."
        case .titleMissing: "Give the habit a name."
        case .notFound, nil: "That couldn't be saved or read. \(error.localizedDescription)"
        }
    }
}
