/// Everything the Today screen shows for one day.
public struct DaySummary: Equatable, Sendable {
    public enum Position: Sendable { case past, today, future }

    public let day: String
    public let position: Position
    /// Earliest first.
    public let blocks: [DayBlock]
    public let segments: [DaySegment]
    /// Time spent on all goals, including a running session.
    public let doneSeconds: Int64
    public let habits: [DayHabit]
    public let note: String
    /// Minutes since midnight on the clock, only for today.
    public let nowMinute: Int?

    public var plannedMinutes: Int { blocks.reduce(0) { $0 + $1.block.minutes } }

    /// The hours the timeline shows: 6 to 18, and more if something falls outside them.
    public var hours: Range<Int> {
        let starts = blocks.map(\.block.startMinute) + segments.map(\.minutes.lowerBound) + [nowMinute ?? 360]
        let ends =
            blocks.map { $0.block.startMinute + $0.block.minutes } + segments.map(\.minutes.upperBound)
            + [nowMinute.map { $0 + 1 } ?? 1080]
        return min(6, starts.min()! / 60)..<max(18, (ends.max()! + 59) / 60)
    }
}

public struct DayBlock: Equatable, Sendable, Identifiable {
    /// Whether the block can be started now, and if not, why.
    public enum Start: Equatable, Sendable {
        case ready, notToday, alreadyStarted, goalArchived
        case sessionActive(String)
    }

    public let block: PlannedBlock
    public let goal: Goal
    public let start: Start
    public var id: Int64 { block.id! }
}

/// The part of a segment that falls on the day.
public struct DaySegment: Equatable, Sendable, Identifiable {
    public let id: Int64
    public let title: String
    public let goal: Goal
    /// Minutes since midnight on the clock.
    public let minutes: Range<Int>
    public let seconds: Int64
}

public struct DayHabit: Equatable, Sendable, Identifiable {
    public let habit: Habit
    public let isTicked: Bool
    public var id: Int64 { habit.id! }
}
