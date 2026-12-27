import AppKit
import FocusCore
import SwiftUI

@MainActor
final class SettingsWindowController {
    private let settings: AppSettings
    private lazy var window = makeWindow()

    init(settings: AppSettings) { self.settings = settings }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(settings: settings)))
        window.styleMask = [.titled, .closable]
        window.title = "Focus Settings"
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .aqua)
        window.center()
        return window
    }
}

struct SettingsView: View {
    @Bindable var settings: AppSettings
    @State private var opensAtLogin = LoginItem.isOn
    @State private var needsApproval = LoginItem.needsApproval
    @State private var loginError: String?
    @State private var displays = Display.connected

    private struct Display: Identifiable {
        let id: String
        let name: String

        @MainActor static var connected: [Display] {
            let screens = NSScreen.screens
            return screens.enumerated().compactMap { index, screen in
                guard let id = screen.uuid else { return nil }
                let isRepeated = screens.count { $0.localizedName == screen.localizedName } > 1
                return Display(id: id, name: screen.localizedName + (isRepeated ? " (\(index + 1))" : ""))
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Toggle(
                    "Open Focus when you log in", isOn: Binding(get: { opensAtLogin }, set: setOpensAtLogin)
                )
                .frame(minHeight: 44)
                if needsApproval {
                    quiet("macOS needs you to allow this in System Settings, under Login Items.")
                    MainButton("Open System Settings", isQuiet: true, action: LoginItem.openSystemSettings)
                }
                if let loginError { Text(loginError).font(.barlow(15, .medium)) }
            }
            Palette.line.frame(height: 1)
            VStack(alignment: .leading, spacing: 6) {
                label("Show the widget on")
                Picker(
                    "Show the widget on",
                    selection: Binding(get: { settings.displayId }, set: { settings.choose(displayId: $0) })
                ) {
                    Text("Main display").tag(String?.none)
                    ForEach(displays) { Text($0.name).tag(Optional($0.id)) }
                    if let missing { Text("\(missing.name) (not connected)").tag(Optional(missing.id)) }
                }
                .labelsHidden()
                .frame(minHeight: 32)
                if missing != nil { quiet("It is on the main display until that one is connected again.") }
            }
            VStack(alignment: .leading, spacing: 6) {
                label("Position on screen")
                Picker("Position on screen", selection: $settings.edge) {
                    Text("Top").tag(WidgetEdge.top)
                    Text("Bottom").tag(WidgetEdge.bottom)
                    Text("Left").tag(WidgetEdge.left)
                    Text("Right").tag(WidgetEdge.right)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(minHeight: 32)
                quiet("The widget sits in the middle of that edge.")
            }
            Toggle("Show the widget over full-screen apps", isOn: $settings.showsOverFullScreen)
                .frame(minHeight: 44)
            if let version = Bundle.main.object(forInfoDictionaryKey: "FocusVersion") as? String {
                Palette.line.frame(height: 1)
                // Selectable, so it can be copied.
                quiet("Version \(version)").textSelection(.enabled)
            }
        }
        .font(.barlow(16))
        .padding(28)
        .frame(width: 460, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background(.white)
        .foregroundStyle(Palette.ink)
        .environment(\.colorScheme, .light)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
            displays = Display.connected
        }
        // It may have been changed in System Settings.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            readLoginItem()
        }
    }

    /// The chosen display when it isn't connected.
    private var missing: Display? {
        guard let id = settings.displayId, !displays.contains(where: { $0.id == id }) else { return nil }
        return Display(id: id, name: settings.displayName ?? "Another display")
    }

    private func setOpensAtLogin(_ on: Bool) {
        do {
            try LoginItem.set(on)
            loginError = nil
        } catch {
            loginError = "That couldn't be changed. \(error.localizedDescription)"
        }
        readLoginItem()
    }

    private func readLoginItem() {
        opensAtLogin = LoginItem.isOn
        needsApproval = LoginItem.needsApproval
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.barlow(15, .semibold)).accessibilityHidden(true)
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(.barlow(14)).foregroundStyle(Palette.quietInk).fixedSize(horizontal: false, vertical: true)
    }
}
