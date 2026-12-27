import FocusCore
import SwiftUI

/// Stored days the way the Mac writes dates.
private enum DayText {
    static func long(_ day: String) -> String { date(day).formatted(.dateTime.day().month(.wide)) }
    static func short(_ day: String) -> String { date(day).formatted(.dateTime.day().month(.abbreviated)) }
    static func month(_ month: Month) -> String { date(month.firstDay).formatted(.dateTime.month(.wide).year()) }
    static func monthName(_ day: String) -> String { date(day).formatted(.dateTime.month(.wide)) }

    static func range(_ first: String, _ last: String) -> String {
        first == last
            ? short(first)
            : (date(first)..<date(last)).formatted(.interval.day().month(.abbreviated))
    }

    private static func date(_ day: String) -> Date { LocalDay.date(from: day, in: .current) ?? Date() }
}

struct ReportsView: View {
    let model: ReportModel
    let focus: FocusModel
    let onAddGoal: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if let error = model.errorText { Text(error).font(.barlow(16, .medium)) }
                if model.goals.isEmpty {
                    Text("Each goal gets a report for every month.")
                        .font(.barlow(17)).foregroundStyle(Palette.quietInk)
                    MainButton("Add your first goal", action: onAddGoal)
                } else {
                    tabs
                    if let report = model.report { content(report) }
                }
            }
            .padding(32)
            .frame(maxWidth: 1040, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { model.refresh() }
        // A running session adds to the total.
        .onChange(of: focus.now) { model.refresh() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("Reports").font(.barlow(32, .bold)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let report = model.report {
                ArrowButton(icon: "chevron.left", label: "Previous month") { model.move(by: -1) }
                    .disabled(!report.hasPrevious)
                Text(DayText.month(report.month)).font(.barlow(18, .semibold)).frame(minWidth: 150)
                ArrowButton(icon: "chevron.right", label: "Next month") { model.move(by: 1) }
                    .disabled(!report.hasNext)
            }
        }
    }

    private var tabs: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(model.goals) { goal in
                    let isChosen = goal.id == model.goalId
                    Button { model.choose(goal) } label: {
                        HStack(spacing: 8) {
                            Circle().fill(goal.color.bar).frame(width: 12, height: 12)
                            Text(goal.archivedAt == nil ? goal.name : "\(goal.name) (archived)")
                                .font(.barlow(16, isChosen ? .semibold : .medium)).lineLimit(1)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(isChosen ? goal.color.card : .white, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(isChosen ? goal.color.bar : Palette.line))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.never)
    }

    @ViewBuilder private func content(_ report: Report) -> some View {
        TotalCard(report: report)
        if report.totalSeconds == 0 && report.outcomes.total == 0 {
            Text("No sessions this month").font(.barlow(19, .semibold))
            if !report.milestones.isEmpty { milestones(report) }
        } else {
            ReportSection("Time each day") { DailyChart(report: report).id(report.month) }
            HStack(alignment: .top, spacing: 32) {
                ReportSection("Week by week") { weeks(report) }
                ReportSection("How sessions ended") { outcomes(report) }
            }
            HStack(alignment: .top, spacing: 32) {
                milestones(report)
                notes(report)
            }
        }
    }

    private func weeks(_ report: Report) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(report.weeks) { week in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(DayText.range(week.firstDay, week.lastDay)).font(.barlow(16, .medium))
                        Spacer(minLength: 8)
                        Text(TimeText.against(week.seconds, planned: week.plannedMinutes))
                            .font(.barlow(15)).foregroundStyle(Palette.quietInk)
                    }
                    PlanBar(color: report.goal.color, seconds: week.seconds, plannedMinutes: week.plannedMinutes)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func outcomes(_ report: Report) -> some View {
        let counts = report.outcomes
        return VStack(alignment: .leading, spacing: 10) {
            if counts.total == 0 {
                quiet("No sessions have ended yet.")
            } else {
                count(counts.done, "done as planned")
                count(counts.extended, "needed more time")
                count(counts.distracted, "got distracted")
                if let part = report.partOfDay {
                    Text(sentence(part)).font(.barlow(16)).padding(.top, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func count(_ number: Int, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)").font(.timer(28)).frame(minWidth: 34, alignment: .trailing)
            Text(label).font(.barlow(16))
        }
        .accessibilityElement(children: .combine)
    }

    private func sentence(_ part: Report.PartOfDay) -> String {
        let morning = "\(part.morningDone) of \(part.morningTotal)", later = "\(part.laterDone) of \(part.laterTotal)"
        return part.morningIsBetter
            ? "Mornings went best: \(morning) done as planned, against \(later) after noon."
            : "Afternoons and evenings went best: \(later) done as planned, against \(morning) before noon."
    }

    private func milestones(_ report: Report) -> some View {
        ReportSection("Milestones reached") {
            if report.milestones.isEmpty { quiet("None this month.") }
            ForEach(report.milestones) { milestone in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(report.goal.color.bar).accessibilityHidden(true)
                    Text(milestone.title).font(.barlow(16))
                    Spacer(minLength: 8)
                    if let time = milestone.completedAt {
                        quiet(
                            Date(timeIntervalSince1970: TimeInterval(time))
                                .formatted(.dateTime.day().month(.abbreviated)))
                    }
                }
            }
        }
    }

    private func notes(_ report: Report) -> some View {
        ReportSection("Notes") {
            if report.notes.isEmpty { quiet("No session notes this month.") }
            ForEach(report.notes) { note in
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.text).font(.barlow(16)).fixedSize(horizontal: false, vertical: true)
                    quiet("\(DayText.short(note.day)), \(note.title)")
                }
            }
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(.barlow(15)).foregroundStyle(Palette.quietInk)
    }
}

private struct ReportSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.barlow(19, .semibold)).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct TotalCard: View {
    let report: Report

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(TimeText.duration(report.totalSeconds)).font(.timer(52))
                Text(planned).font(.barlow(17))
            }
            .accessibilityElement(children: .combine)
            PlanBar(
                color: report.goal.color, seconds: report.totalSeconds, plannedMinutes: report.plannedMinutes)
            HStack(spacing: 24) {
                Text(comparison)
                Text("Active on \(report.activeDays) of \(report.daysSoFar) \(report.daysSoFar == 1 ? "day" : "days")")
            }
            .font(.barlow(16, .medium))
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(report.goal.color.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var planned: String {
        guard report.plannedMinutes > 0 else { return "with no time planned" }
        let time = TimeText.duration(Int64(report.plannedMinutes) * 60)
        return report.isCurrent
            ? "of \(time) planned through \(DayText.long(report.plannedThrough))" : "of \(time) planned"
    }

    private var comparison: String {
        guard let last = report.comparison else { return "Nothing last month to compare with yet" }
        let period = report.isCurrent
            ? DayText.range(last.firstDay, last.lastDay) : DayText.monthName(last.firstDay)
        // Compare what is shown: whole minutes.
        let change = report.totalSeconds / 60 - last.seconds / 60
        if change == 0 { return "The same as \(period)" }
        return "\(TimeText.duration(abs(change) * 60)) \(change > 0 ? "more" : "less") than \(period)"
    }
}

/// Fills up to the plan and stops when full. The text beside it has the real figures.
struct PlanBar: View {
    let color: GoalColor
    let seconds: Int64
    let plannedMinutes: Int

    var body: some View {
        GeometryReader { proxy in color.bar.frame(width: proxy.size.width * fraction) }
            .frame(height: 12)
            .background(color.track)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityHidden(true)
    }

    private var fraction: Double {
        plannedMinutes > 0 ? min(1, Double(seconds) / Double(plannedMinutes * 60)) : 0
    }
}

// MARK: - Chart

private struct DailyChart: View {
    private static let height: CGFloat = 200
    private static let axisWidth: CGFloat = 44

    let report: Report
    @State private var pointedAt: Int?

    private var top: Int { report.chartHours }
    /// At most five lines, always including the top.
    private var lines: [Int] {
        let step = (top + 3) / 4
        return Array(stride(from: 0, to: top, by: step)) + [top]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    ForEach(lines, id: \.self) { hour in
                        Text("\(hour) h").font(.barlow(13)).foregroundStyle(Palette.quietInk)
                            .frame(height: 16).offset(y: y(hour) - 8)
                    }
                }
                .frame(width: Self.axisWidth, height: Self.height, alignment: .topLeading)
                VStack(spacing: 6) {
                    GeometryReader { proxy in plot(proxy.size.width) }.frame(height: Self.height)
                    HStack(spacing: 0) {
                        ForEach(Array(report.days.enumerated()), id: \.offset) { index, _ in
                            Text(index % 7 == 0 ? "\(index + 1)" : "")
                                .font(.barlow(13)).foregroundStyle(Palette.quietInk)
                                .fixedSize().frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            Text(summary).font(.barlow(15)).foregroundStyle(Palette.quietInk)
        }
        .padding(.top, 8)
        .accessibilityElement()
        .accessibilityLabel("Time each day. \(summary)")
    }

    private func plot(_ width: CGFloat) -> some View {
        let slot = width / CGFloat(report.days.count)
        return ZStack(alignment: .topLeading) {
            ForEach(lines, id: \.self) { hour in
                Palette.line.frame(width: width, height: 1).offset(y: y(hour))
            }
            ForEach(Array(report.days.enumerated()), id: \.offset) { index, day in
                if day.seconds > 0 {
                    let height = max(3, CGFloat(day.seconds) / CGFloat(top * 3600) * Self.height)
                    UnevenRoundedRectangle(topLeadingRadius: min(4, height), topTrailingRadius: min(4, height))
                        .fill(report.goal.color.bar)
                        .opacity(pointedAt == nil || pointedAt == index ? 1 : 0.45)
                        .frame(width: min(slot - 2, 22), height: height)
                        .offset(x: slot * CGFloat(index) + (slot - min(slot - 2, 22)) / 2, y: Self.height - height)
                }
            }
            if let index = pointedAt, report.days.indices.contains(index) { tip(index, slot, width) }
        }
        .frame(width: width, height: Self.height, alignment: .topLeading)
        .contentShape(Rectangle())
        // The whole column above a day counts, so short bars are easy to point at.
        .onContinuousHover { phase in
            switch phase {
            case .active(let point): pointedAt = min(max(0, Int(point.x / slot)), report.days.count - 1)
            case .ended: pointedAt = nil
            }
        }
    }

    private func tip(_ index: Int, _ slot: CGFloat, _ width: CGFloat) -> some View {
        let day = report.days[index], tipWidth: CGFloat = 130
        return VStack(alignment: .leading, spacing: 0) {
            Text(DayText.long(day.day)).font(.barlow(13))
            Text(TimeText.duration(day.seconds)).font(.barlow(16, .semibold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(width: tipWidth, alignment: .leading)
        .background(Palette.ink, in: RoundedRectangle(cornerRadius: 8))
        .offset(x: min(max(0, slot * (CGFloat(index) + 0.5) - tipWidth / 2), width - tipWidth), y: -10)
        .allowsHitTesting(false)
    }

    private func y(_ hour: Int) -> CGFloat { Self.height * (1 - CGFloat(hour) / CGFloat(top)) }

    private var summary: String {
        guard let busiest = report.days.max(by: { $0.seconds < $1.seconds }), busiest.seconds > 0 else { return "" }
        return "Busiest day: \(DayText.long(busiest.day)), \(TimeText.duration(busiest.seconds))."
    }
}
