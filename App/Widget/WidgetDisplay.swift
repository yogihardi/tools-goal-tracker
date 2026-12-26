import AppKit

/// Remembers which display the widget is on, even while that display is unplugged.
@MainActor
enum WidgetDisplay {
    private static let key = "widgetDisplay"

    /// The chosen display, or the primary one if none was chosen or it isn't connected.
    static var screen: NSScreen? {
        let chosen = UserDefaults.standard.string(forKey: key)
        return NSScreen.screens.first { chosen != nil && $0.uuid == chosen } ?? NSScreen.screens.first
    }

    static func choose(_ screen: NSScreen) {
        UserDefaults.standard.set(screen.uuid, forKey: key)
    }
}

extension NSScreen {
    /// Display numbers can change when a display is plugged back in; this doesn't.
    fileprivate var uuid: String? {
        guard let number = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
            let uuid = CGDisplayCreateUUIDFromDisplayID(number)?.takeRetainedValue()
        else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
