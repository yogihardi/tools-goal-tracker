import Foundation

/// Where the widget sits on the right edge of the screen.
public enum WidgetHeight: String, CaseIterable, Sendable {
    case top, middle, bottom

    static let gap: CGFloat = 12

    /// The widget's frame inside the usable part of a screen. The right edge never moves with the size.
    public func frame(for size: CGSize, in area: CGRect) -> CGRect {
        let y =
            switch self {
            case .top: area.maxY - Self.gap - size.height
            case .middle: (area.midY - size.height / 2).rounded()
            case .bottom: area.minY + Self.gap
            }
        return CGRect(x: area.maxX - Self.gap - size.width, y: y, width: size.width, height: size.height)
    }
}
