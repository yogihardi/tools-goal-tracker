import AppKit
import FocusCore
import ServiceManagement

/// Widget settings, kept in UserDefaults.
@MainActor
@Observable
final class AppSettings {
    var height: WidgetHeight {
        didSet { save(height.rawValue, "widgetHeight") }
    }
    var showsOverFullScreen: Bool {
        didSet { save(showsOverFullScreen, "showOverFullScreen") }
    }
    /// The display the widget is on, kept even while that display is unplugged. Nil means the main one.
    private(set) var displayId: String?
    /// The name of that display, to show while it is unplugged.
    private(set) var displayName: String?

    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        height = defaults.string(forKey: "widgetHeight").flatMap(WidgetHeight.init) ?? .middle
        showsOverFullScreen = defaults.object(forKey: "showOverFullScreen") as? Bool ?? true
        displayId = defaults.string(forKey: "widgetDisplay")
        displayName = defaults.string(forKey: "widgetDisplayName")
    }

    /// The chosen display, or the main one if none was chosen or it isn't connected.
    var screen: NSScreen? {
        NSScreen.screens.first { displayId != nil && $0.uuid == displayId } ?? NSScreen.screens.first
    }

    func choose(displayId: String?) {
        guard displayId != self.displayId else { return }
        self.displayId = displayId
        displayName = NSScreen.screens.first { displayId != nil && $0.uuid == displayId }?.localizedName
        defaults.set(displayName, forKey: "widgetDisplayName")
        save(displayId, "widgetDisplay")
    }

    private func save(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: key)
        onChange?()
    }
}

extension NSScreen {
    /// Display numbers can change when a display is plugged back in; this doesn't.
    var uuid: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
            let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}

/// macOS keeps this setting, and the user can also change it in System Settings, so it is always read from there.
@MainActor
enum LoginItem {
    static var isOn: Bool { [.enabled, .requiresApproval].contains(SMAppService.mainApp.status) }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }

    static func set(_ on: Bool) throws {
        if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
    }

    static func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}
