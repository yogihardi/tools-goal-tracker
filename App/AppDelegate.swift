import AppKit
import FocusCore

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem?
    private var model: FocusModel?
    private var widget: WidgetController?
    private var mainWindow: MainWindowController?
    private let settings = AppSettings()
    private lazy var settingsWindow = SettingsWindowController(settings: settings)

    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        // NSApplication holds its delegate weakly; keep it alive while the app runs.
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        BundledFonts.register()
        guard let database = openDatabase() else { return NSApp.terminate(nil) }

        let model = FocusModel(database: database)
        let widget = WidgetController(model: model, settings: settings)
        widget.show()
        let mainWindow = MainWindowController(
            today: DayModel(database: database, focus: model), goals: GoalsModel(database: database, focus: model),
            reports: ReportModel(database: database), focus: model)
        model.onAddGoal = { [weak mainWindow] in mainWindow?.showNewGoal() }
        model.onOpenToday = { [weak mainWindow] in mainWindow?.showToday() }
        self.model = model
        self.widget = widget
        self.mainWindow = mainWindow
        NSApp.mainMenu = MainMenu.make(settings: #selector(openSettings))

        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Focus")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item

        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        mainWindow?.saveNote()
        model?.pauseForInterruption()
    }

    @objc private func willSleep() { model?.pauseForInterruption() }

    // MARK: - Database

    private func openDatabase() -> FocusDatabase? {
        #if DEBUG
        let url = FocusDatabase.fileURL(isDebug: true)
        #else
        let url = FocusDatabase.fileURL(isDebug: false)
        #endif
        do {
            return try FocusDatabase.open(at: url)
        } catch {
            let reason = (error as? DatabaseOpenError)?.underlying ?? error
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "Focus can't open its database"
            alert.informativeText = """
                The file has not been changed. It is at:
                \(url.path(percentEncoded: false))

                \(reason is FocusDatabase.NewerVersion
                    ? "It was made by a newer version of Focus." : reason.localizedDescription)
                """
            alert.addButton(withTitle: "Quit")
            alert.addButton(withTitle: "Show in Finder")
            NSApp.activate()
            if alert.runModal() == .alertSecondButtonReturn {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            return nil
        }
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        add("Open Focus", #selector(openMainWindow), to: menu)
        menu.addItem(.separator())
        if let status = model?.snapshot?.session.status, status != .checkin {
            add("\(status == .paused ? "Resume" : "Pause")", #selector(togglePause), to: menu)
            menu.addItem(.separator())
        }
        add("Settings\u{2026}", #selector(openSettings), to: menu)
        menu.addItem(.separator())
        #if DEBUG
        add("Test: Add Sample Goals and Blocks", #selector(addSampleData), to: menu)
        add("Test: Move Widget to Next Display", #selector(moveToNextDisplay), to: menu)
        menu.addItem(.separator())
        #endif
        if let version = Bundle.main.object(forInfoDictionaryKey: "FocusVersion") as? String {
            // No action, so it shows as plain grey text.
            menu.addItem(withTitle: "Version: \(version)", action: nil, keyEquivalent: "")
        }
        menu.addItem(
            withTitle: "Quit Focus", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu) {
        menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
    }

    @objc private func openSettings() { settingsWindow.show() }
    @objc private func openMainWindow() { mainWindow?.show() }
    @objc private func togglePause() { model?.togglePause() }

    #if DEBUG
    @objc private func addSampleData() {
        model?.addSampleData()
        mainWindow?.refresh()
    }
    @objc private func moveToNextDisplay() { widget?.moveToNextDisplay() }
    #endif
}
