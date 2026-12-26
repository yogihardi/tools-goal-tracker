public enum WidgetMode: Equatable, Sendable {
    case slim, open, checkIn, whatsNext
}

/// Decides which state the widget is in (spec 4.2).
public struct WidgetPresentation: Equatable, Sendable {
    /// The active session's status, or nil when there is none.
    public private(set) var status: SessionStatus?
    private var isExpanded = false

    public init(status: SessionStatus?) { self.status = status }

    public var mode: WidgetMode {
        if status == .checkin { return .checkIn }
        guard isExpanded else { return .slim }
        return status == nil ? .whatsNext : .open
    }

    public mutating func expand() { isExpanded = true }

    /// Has no effect on the check-in, which only leaves when it is answered.
    public mutating func collapse() { isExpanded = false }

    public mutating func sessionChanged(to newStatus: SessionStatus?) {
        // After an answer, show what comes next instead of snapping shut under the pointer.
        if status == .checkin, newStatus != .checkin { isExpanded = true }
        status = newStatus
    }
}
