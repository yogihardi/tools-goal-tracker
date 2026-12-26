import Foundation

/// A session with its segments, as last saved. Time is always worked out from the timestamps.
public struct SessionSnapshot: Equatable, Sendable, Identifiable {
    public internal(set) var session: Session
    /// Oldest first. Only the last can be open.
    public internal(set) var segments: [Segment]

    public var id: Int64 { session.id! }

    /// Planned time plus any added time, in seconds.
    public var allowedSeconds: Int64 { session.plannedSeconds + session.addedSeconds }

    /// Seconds spent. An open segment never counts past the moment time runs out.
    public func spent(at date: Date) -> Int64 {
        guard let open = openSegment else { return closedSeconds }
        return min(closedSeconds + max(0, date.unixSeconds - open.startedAt), max(allowedSeconds, closedSeconds))
    }

    public func remaining(at date: Date) -> Int64 {
        max(0, allowedSeconds - spent(at: date))
    }

    var openSegment: Segment? { segments.last { $0.endedAt == nil } }

    /// When the open segment uses up the time that was left.
    var runsOutAt: Int64? {
        openSegment.map { $0.startedAt + max(0, allowedSeconds - closedSeconds) }
    }

    private var closedSeconds: Int64 {
        segments.reduce(0) { total, segment in
            total + (segment.endedAt.map { $0 - segment.startedAt } ?? 0)
        }
    }
}

extension Date {
    var unixSeconds: Int64 { Int64(timeIntervalSince1970.rounded(.down)) }
}
