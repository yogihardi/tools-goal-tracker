import AppKit

/// Floats above other apps, full-screen ones included, without activating Focus.
final class WidgetPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
    }

    func setShowsOverFullScreen(_ shows: Bool) {
        // .floating and .statusBar are reported to sit below full-screen content.
        level = shows ? .screenSaver : .floating
        // An app without a Dock icon still shows over full-screen apps unless .fullScreenNone rules it out.
        let fullScreen: NSWindow.CollectionBehavior =
            shows ? [.canJoinAllApplications, .fullScreenAuxiliary] : .fullScreenNone
        collectionBehavior = fullScreen.union([.canJoinAllSpaces, .stationary, .ignoresCycle])
    }

    // A borderless window refuses key status by default, and the note field needs it.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
