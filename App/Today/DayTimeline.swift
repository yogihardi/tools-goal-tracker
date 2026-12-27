import FocusCore
import SwiftUI

/// Clock times the way the Mac shows them.
enum ClockText {
    static func time(_ minute: Int) -> String {
        date(minute).formatted(date: .omitted, time: .shortened)
    }

    static func range(_ start: Int, _ end: Int) -> String { "\(time(start)) \u{2013} \(time(end))" }

    /// That time on a day when the clocks don't change.
    static func date(_ minute: Int) -> Date {
        let parts = DateComponents(year: 2026, month: 1, day: 15, hour: minute / 60 % 24, minute: minute % 60)
        return Calendar.current.date(from: parts) ?? Date()
    }

    static func minute(of date: Date) -> Int { LocalDay.minute(of: date, in: .current) }
}

/// Planned and Actual side by side, with a line at the current time.
struct DayTimeline: View {
    private static let hourHeight: CGFloat = 72
    private static let labelWidth: CGFloat = 64
    private static let gap: CGFloat = 10

    let summary: DaySummary
    let onOpen: (DayBlock) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: Self.gap) {
                Color.clear.frame(width: Self.labelWidth, height: 1)
                heading("Planned")
                heading("Actual")
            }
            ScrollViewReader { scroller in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        hourLines
                        GeometryReader { proxy in
                            let width = (proxy.size.width - Self.labelWidth - 2 * Self.gap) / 2
                            let planned = Self.labelWidth + Self.gap, actual = planned + width + Self.gap
                            ForEach(summary.blocks) { place(planCard($0), $0.minutes, x: planned, width: width) }
                            ForEach(summary.segments) { place(segmentCard($0), $0.minutes, x: actual, width: width) }
                            if let now = summary.nowMinute { nowLine.offset(x: Self.labelWidth, y: y(now) - 1) }
                        }
                    }
                    .padding(.vertical, 10)
                }
                // A scroll bar would push the columns out of line with their headings.
                .scrollIndicators(.never)
                .onAppear {
                    let hour = summary.nowMinute.map { $0 / 60 - 2 } ?? summary.blocks.first.map { $0.block.startMinute / 60 }
                    if let hour {
                        // Just below the top, so the hour's own label isn't cut off.
                        scroller.scrollTo(
                            max(hour, summary.hours.lowerBound), anchor: UnitPoint(x: 0, y: 0.03))
                     }
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.barlow(16, .semibold)).frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }

    private var hourLines: some View {
        VStack(spacing: 0) {
            ForEach(summary.hours, id: \.self) { hour in
                HStack(alignment: .top, spacing: Self.gap) {
                    Text(ClockText.time(hour * 60))
                        .font(.barlow(14)).foregroundStyle(Palette.quietInk)
                        .lineLimit(1)
                        .frame(width: Self.labelWidth, alignment: .leading)
                        .offset(y: -9)
                    Palette.line.frame(height: 1)
                }
                .frame(height: Self.hourHeight, alignment: .top)
                .id(hour)
            }
        }
        .accessibilityHidden(true)
    }

    private var nowLine: some View {
        HStack(spacing: 0) {
            Circle().frame(width: 8, height: 8)
            Rectangle().frame(height: 2)
        }
        .frame(height: 2)
        .foregroundStyle(Palette.ink)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func y(_ minute: Int) -> CGFloat {
        CGFloat(minute - summary.hours.lowerBound * 60) / 60 * Self.hourHeight
    }

    private func place(_ card: some View, _ minutes: Range<Int>, x: CGFloat, width: CGFloat) -> some View {
        card
            .frame(width: width, height: max(CGFloat(minutes.count) / 60 * Self.hourHeight - 2, 4), alignment: .topLeading)
            .offset(x: x, y: y(minutes.lowerBound) + 1)
    }

    @ViewBuilder private func planCard(_ block: DayBlock) -> some View {
        let time = ClockText.range(block.minutes.lowerBound, block.minutes.upperBound)
        let card = label(block.block.title, "\(time), \(block.goal.name)", block.minutes.count)
            .background(block.goal.color.card, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(block.goal.color.track))
            .contentShape(Rectangle())
        let spoken = "Planned: \(block.block.title), \(block.goal.name), \(time)"
        if summary.position == .past {
            card.accessibilityElement().accessibilityLabel(spoken)
        } else {
            Button { onOpen(block) } label: { card }.buttonStyle(.plain)
                .help("\(block.block.title), \(time)").accessibilityLabel(spoken)
        }
    }

    private func segmentCard(_ segment: DaySegment) -> some View {
        let length = TimeText.duration(segment.seconds)
        return label(segment.title, "\(length), \(segment.goal.name)", segment.minutes.count)
            .foregroundStyle(.white)
            .background(segment.goal.color.bar, in: RoundedRectangle(cornerRadius: 8))
            .help("\(segment.title), \(length)")
            .accessibilityElement()
            .accessibilityLabel(
                "Done: \(segment.title), \(segment.goal.name), \(length), from \(ClockText.time(segment.minutes.lowerBound))")
    }

    /// Short stretches leave out the text that doesn't fit.
    private func label(_ title: String, _ detail: String, _ minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if minutes >= 15 { Text(title).font(.barlow(minutes < 25 ? 13 : 15, .semibold)).lineLimit(1) }
            if minutes >= 40 { Text(detail).font(.barlow(14)).lineLimit(1) }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, minutes < 25 ? 0 : 5)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: minutes < 25 ? .leading : .topLeading)
    }
}

extension DayBlock {
    fileprivate var minutes: Range<Int> { block.startMinute..<(block.startMinute + block.minutes) }
}
