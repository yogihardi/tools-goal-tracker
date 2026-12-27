import AppKit
import SwiftUI

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private let today: DayModel
    private let goals: GoalsModel
    private let reports: ReportModel
    private let focus: FocusModel
    private let navigation = Navigation()
    private lazy var window = makeWindow()

    init(today: DayModel, goals: GoalsModel, reports: ReportModel, focus: FocusModel) {
        self.today = today
        self.goals = goals
        self.reports = reports
        self.focus = focus
    }

    func show() {
        refresh()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func showNewGoal() {
        navigation.screen = .goals
        show()
        goals.sheet = .new
    }

    func showToday() {
        navigation.screen = .today
        today.showToday()
        show()
    }

    func refresh() {
        today.refresh()
        goals.refresh()
        reports.refresh()
    }

    /// Saves a note that is still waiting for typing to stop.
    func saveNote() { today.saveNoteNow() }

    /// The day or week may have changed since the window was last used.
    func windowDidBecomeKey(_ notification: Notification) { refresh() }

    func windowWillClose(_ notification: Notification) { saveNote() }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        window.title = "Focus"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = .white
        let content = NSHostingView(rootView: MainView(
            navigation: navigation, today: today, goals: goals, reports: reports, focus: focus))
        content.sizingOptions = []
        window.contentView = content
        window.contentMinSize = NSSize(width: 900, height: 640)
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("MainWindow")
        return window
    }
}
