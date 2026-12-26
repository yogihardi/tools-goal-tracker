import AppKit

/// Floats above other apps, full-screen ones included, without activating Focus.
final class WidgetPanel: NSPanel {
    init() {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false)
        // .floating and .statusBar are reported to sit below full-screen content.
        level = .screenSaver
        collectionBehavior = [
            .canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .stationary, .ignoresCycle,
        ]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
    }

    // A borderless window refuses key status by default, and the note field needs it.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
