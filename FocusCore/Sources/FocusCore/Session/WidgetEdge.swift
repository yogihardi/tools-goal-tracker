import Foundation

/// The screen edge the widget sits on, always in the middle of it.
public enum WidgetEdge: String, CaseIterable, Sendable {
    case top, bottom, left, right

    static let gap: CGFloat = 12

    /// Along the top and bottom the slim bar lies on its side, so it doesn't reach into the screen.
    public var isHorizontal: Bool { self == .top || self == .bottom }

    public var slimSize: CGSize {
        isHorizontal ? CGSize(width: 320, height: 60) : CGSize(width: 60, height: 400)
    }

    /// The widget's frame inside the usable part of a screen. The side at the edge never moves with the size.
    public func frame(for size: CGSize, in area: CGRect) -> CGRect {
        var origin = CGPoint(
            x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded())
        switch self {
        case .top: origin.y = area.maxY - Self.gap - size.height
        case .bottom: origin.y = area.minY + Self.gap
        case .left: origin.x = area.minX + Self.gap
        case .right: origin.x = area.maxX - Self.gap - size.width
        }
        return CGRect(origin: origin, size: size)
    }
}
