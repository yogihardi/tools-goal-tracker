import AppKit
import SwiftUI

/// Places the widget's window and opens and closes it as the pointer comes and goes.
@MainActor
final class WidgetController: NSObject {
    private static let edgeGap: CGFloat = 12
    private static let openDelay = Duration.milliseconds(150)
    private static let collapseDelay = Duration.milliseconds(300)
    /// When the widget shrinks away from a still pointer, the pointer hasn't left. Leave time to reach it.
    private static let shrinkDelay = Duration.seconds(5)

    private let model: FocusModel
    private let panel = WidgetPanel()
    private var size = CGSize(width: 60, height: 400)
    private var hoverTask: Task<Void, Never>?
    private var shrankFromPointer = false

    init(model: FocusModel) {
        self.model = model
        super.init()
        let content = WidgetHostingView(rootView: WidgetView(
            model: model, onResize: { [weak self] in self?.contentResized(to: $0) }))
        content.sizingOptions = []
        content.onHover = { [weak self] inside in self?.pointerMoved(inside: inside) }
        panel.contentView = content
        model.onModeChange = { [weak self] in self?.releaseKeyboard() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
    }

    func show() {
        layOut(animated: false)
        panel.orderFrontRegardless()
    }

    #if DEBUG
    func moveToNextDisplay() {
        let screens = NSScreen.screens
        guard let current = WidgetDisplay.screen, let index = screens.firstIndex(of: current) else { return }
        WidgetDisplay.choose(screens[(index + 1) % screens.count])
        layOut(animated: false)
    }
    #endif

    // MARK: - Hover

    private func pointerMoved(inside: Bool) {
        if inside {
            shrankFromPointer = false
            after(Self.openDelay) { [self] in
                if model.mode == .slim, pointerIsInside { model.expand() }
            }
        } else if !shrankFromPointer {
            collapse(after: Self.collapseDelay)
        }
    }

    private func collapse(after delay: Duration) {
        after(delay) { [self] in
            shrankFromPointer = false
            if !pointerIsInside { model.collapse() }
        }
    }

    private func after(_ delay: Duration, _ action: @escaping @MainActor () -> Void) {
        hoverTask?.cancel()
        hoverTask = Task {
            try? await Task.sleep(for: delay)
            if !Task.isCancelled { action() }
        }
    }

    /// Uses the size the widget is moving to, so a resize in progress doesn't count as leaving.
    private var pointerIsInside: Bool { targetFrame?.contains(NSEvent.mouseLocation) ?? false }

    // MARK: - Keyboard

    /// If the note field had the keyboard, hands typing back to the app the user was in.
    private func releaseKeyboard() {
        guard panel.isKeyWindow else { return }
        panel.orderOut(nil)
        panel.orderFrontRegardless()
    }

    // MARK: - Size and position

    private func contentResized(to newSize: CGSize) {
        guard newSize != size else { return }
        let wasInside = pointerIsInside
        size = newSize
        layOut(animated: true)
        if wasInside, !pointerIsInside, model.mode != .slim {
            shrankFromPointer = true
            collapse(after: Self.shrinkDelay)
        }
    }

    @objc private func screensChanged() { layOut(animated: false) }

    /// The right edge stays still, and the widget stays centred vertically.
    private var targetFrame: CGRect? {
        guard let area = WidgetDisplay.screen?.visibleFrame else { return nil }
        return CGRect(
            x: area.maxX - Self.edgeGap - size.width,
            y: (area.midY - size.height / 2).rounded(),
            width: size.width, height: size.height)
    }

    private func layOut(animated: Bool) {
        guard let frame = targetFrame else { return }
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.18
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().setFrame(frame, display: true)
        } completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.panel.invalidateShadow() }
        }
    }
}

/// Reports hover while another app is active, and accepts the first click without activating.
private final class WidgetHostingView: NSHostingView<WidgetView> {
    var onHover: ((Bool) -> Void)?
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        guard hoverArea == nil else { return }
        let area = NSTrackingArea(
            rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        if event.trackingArea === hoverArea { onHover?(true) }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if event.trackingArea === hoverArea { onHover?(false) }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
