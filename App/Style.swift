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
