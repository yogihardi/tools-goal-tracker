import AppKit
import SwiftUI

@MainActor
final class MainWindowController: NSObject, NSWindowDelegate {
    private let goals: GoalsModel
    private let focus: FocusModel
    private lazy var window = makeWindow()

    init(goals: GoalsModel, focus: FocusModel) {
        self.goals = goals
        self.focus = focus
    }

    func show() {
        goals.refresh()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func showNewGoal() {
        show()
        goals.sheet = .new
    }

    func refresh() { goals.refresh() }

    /// The week may have changed since the window was last used.
    func windowDidBecomeKey(_ notification: Notification) { goals.refresh() }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1280, height: 860),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        window.title = "Focus"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = .white
        let content = NSHostingView(rootView: MainView(goals: goals, focus: focus))
        content.sizingOptions = []
        window.contentView = content
        window.contentMinSize = NSSize(width: 900, height: 640)
        window.delegate = self
        window.center()
        window.setFrameAutosaveName("MainWindow")
        return window
    }
}

/// The sidebar and the chosen screen. Today and Reports join the sidebar when they are built.
struct MainView: View {
    let goals: GoalsModel
    let focus: FocusModel

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Label("Goals", systemImage: "target")
                    .font(.barlow(17, .semibold))
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(.white, in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityAddTraits(.isSelected)
                Spacer()
            }
            .padding(12)
            .frame(width: 200)
            .background(Palette.sidebar)
            GoalsView(model: goals, focus: focus)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.white)
        .foregroundStyle(Palette.ink)
        .environment(\.colorScheme, .light)
    }
}

struct MainButton: View {
    let title: String
    var isQuiet = false
    let action: () -> Void

    init(_ title: String, isQuiet: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isQuiet = isQuiet
        self.action = action
    }

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.barlow(16, .semibold))
                .foregroundStyle(isQuiet ? Palette.ink : .white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(isQuiet ? .white : Palette.ink, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isQuiet ? Palette.line : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.6)
    }
}
