import CoreText
import FocusCore
import SwiftUI

enum Palette {
    static let widgetBackground = Color(hex: 0x0F1318)
    static let widgetBorder = Color(hex: 0x4A5563)
    static let widgetButton = Color(hex: 0x2F3843)
    static let widgetTrack = Color(hex: 0x2A323C)
    static let widgetQuietText = Color(hex: 0xB4BFCB)
    /// Text on a goal-coloured button.
    static let onAccent = Color(hex: 0x14100C)

    static let sidebar = Color(hex: 0xE6EBF0)
    /// Text in the main window, and the background of its main buttons.
    static let ink = Color(hex: 0x1D2630)
    static let quietInk = Color(hex: 0x4C5967)
    static let line = Color(hex: 0xDCE2E8)
}

extension GoalColor {
    /// The shade used on the dark widget.
    var onDark: Color {
        switch self {
        case .orange: Color(hex: 0xFF8A3D)
        case .purple: Color(hex: 0xA996F0)
        case .blue: Color(hex: 0x6DB8FF)
        }
    }

    /// Bars in the main window.
    var bar: Color {
        switch self {
        case .orange: Color(hex: 0xC24E00)
        case .purple: Color(hex: 0x56439C)
        case .blue: Color(hex: 0x1F5F9E)
        }
    }

    var card: Color {
        switch self {
        case .orange: Color(hex: 0xFFE9DA)
        case .purple: Color(hex: 0xECE9F6)
        case .blue: Color(hex: 0xE2EDF8)
        }
    }

    var track: Color {
        switch self {
        case .orange: Color(hex: 0xF4C9AC)
        case .purple: Color(hex: 0xCFC8E8)
        case .blue: Color(hex: 0xBBD3EA)
        }
    }

    var name: String { rawValue.capitalized }
}

extension Font {
    enum BarlowWeight: String {
        case regular = "Regular", medium = "Medium", semibold = "SemiBold", bold = "Bold"
    }

    static func barlow(_ size: CGFloat, _ weight: BarlowWeight = .regular) -> Font {
        .custom("Barlow-\(weight.rawValue)", fixedSize: size)
    }

    /// For large times. Digits keep one width, so they don't shift as the timer runs.
    static func timer(_ size: CGFloat) -> Font {
        .custom("BarlowCondensed-SemiBold", fixedSize: size).monospacedDigit()
    }
}

enum BundledFonts {
    static func register() {
        for url in Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}
