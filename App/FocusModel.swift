import FocusCore
import Foundation

/// Connects the views to the stores. Shows only what has been saved.
@MainActor
@Observable
final class FocusModel {
    private(set) var presentation = WidgetPresentation(status: nil)
    private(set) var snapshot: SessionSnapshot?
    private(set) var goal: Goal?
    private(set) var upcoming: [UpcomingBlock] = []
    private(set) var goals: [Goal] = []
    /// What the last check-in saved, shown above What's next until the widget collapses.
    private(set) var justLogged: String?
    private(set) var errorText: String?
    /// The time the screen was last drawn for.
    private(set) var now = Date()

    @ObservationIgnored var onModeChange: (() -> Void)?
    /// Opens the main window with a new goal ready to fill in.
    @ObservationIgnored var onAddGoal: (() -> Void)?
    @ObservationIgnored var onOpenToday: (() -> Void)?
    @ObservationIgnored private var timer: Timer?
    private let sessions: SessionStore
    private let plan: PlanStore

    init(database: FocusDatabase) {
        sessions = SessionStore(database: database, now: { Date() })
        plan = PlanStore(database: database)
        perform { try sessions.recoverAfterLaunch() }
    }

    var mode: WidgetMode { presentation.mode }
    var remaining: Int64 { snapshot?.remaining(at: now) ?? 0 }
    var spent: Int64 { snapshot?.spent(at: now) ?? 0 }
    var fractionLeft: Double {
        guard let snapshot, snapshot.allowedSeconds > 0 else { return 0 }
        return Double(remaining) / Double(snapshot.allowedSeconds)
    }
    var isPaused: Bool { snapshot?.session.status == .paused }

    // MARK: - Actions

    func start(blockId: Int64) { perform { try sessions.start(blockId: blockId) } }

    /// Without a title, the session takes the goal's name.
    func start(_ goal: Goal, title: String = "", minutes: Int64) {
        guard let id = goal.id else { return }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        perform {
            try sessions.start(
                goalId: id, title: title.isEmpty ? goal.name : title, plannedSeconds: minutes * 60)
        }
    }

    func togglePause() { perform { try isPaused ? sessions.resume() : sessions.pause() } }
    func addTime() { perform { try sessions.addTime() } }
    func finish() { perform { try sessions.finish() } }
    /// The note field can send its text again as it closes, just after an answer has ended the check-in.
    /// Every edit was already saved as it was typed, so that late copy is ignored.
    func saveNote(_ note: String) {
        guard mode == .checkIn else { return }
        perform { try sessions.saveNote(note) }
    }
    func pauseForInterruption() { perform { try sessions.pauseForInterruption() } }

    func answer(_ answer: CheckInAnswer) {
        perform {
            let answered = try sessions.answer(answer)
            if answered.session.status == .ended {
                let time = TimeText.duration(answered.spent(at: Date()))
                justLogged = answered.session.outcome == .distracted
                    ? "\(time) logged, marked as distracted"
                    : "\(time) logged to \(goal?.name ?? answered.session.title)"
            }
            return answered
        }
    }

    func expand() {
        refreshPlan()
        changeMode { $0.expand() }
    }

    /// Call after goals or blocks were changed in the main window.
    func planChanged() {
        refreshPlan()
        do { goal = try snapshot.flatMap { try plan.goal(id: $0.session.goalId) } } catch { show(error) }
    }

    func collapse() {
        changeMode { $0.collapse() }
        if mode == .slim { justLogged = nil }
    }

    #if DEBUG
    func addSampleData() {
        do { try plan.addSampleData(day: today, at: Date()) } catch { show(error) }
        refreshPlan()
    }
    #endif

    // MARK: - Applying what was saved

    private func perform(_ action: () throws -> SessionSnapshot?) {
        do {
            let saved = try action()
            errorText = nil
            try apply(saved)
        } catch {
            show(error)
            try? apply(sessions.active())
        }
    }

    private func apply(_ saved: SessionSnapshot?) throws {
        let active = saved?.session.status == .ended ? nil : saved
        now = Date()
        if active?.session.goalId != goal?.id {
            goal = try active.flatMap { try plan.goal(id: $0.session.goalId) }
        }
        snapshot = active
        if active == nil { refreshPlan() } else { justLogged = nil }
        changeMode { $0.sessionChanged(to: active?.session.status) }
        updateTimer()
    }

    private func changeMode(_ change: (inout WidgetPresentation) -> Void) {
        let before = mode
        change(&presentation)
        if mode != before { onModeChange?() }
    }

    private var today: String { LocalDay.string(for: Date(), in: .current) }

    private func refreshPlan() {
        do {
            upcoming = try plan.blocksWithoutSession(on: today)
            goals = try plan.goals()
        } catch { show(error) }
    }

    private func show(_ error: any Error) {
        errorText = "That couldn't be saved or read. \(error.localizedDescription)"
    }

    // MARK: - Redrawing

    /// Only redraws and checks whether time has run out. The time itself comes from saved timestamps.
    private func updateTimer() {
        guard snapshot?.session.status == .running else {
            timer?.invalidate()
            timer = nil
            return
        }
        guard timer == nil else { return }
        let nextSecond = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down) + 1.01)
        let timer = Timer(
            fireAt: nextSecond, interval: 1, target: self, selector: #selector(tick), userInfo: nil,
            repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func tick() { perform { try sessions.tick() } }
}
