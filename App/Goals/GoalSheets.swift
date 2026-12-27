import FocusCore
import SwiftUI

/// New goal, or editing one.
struct GoalEditor: View {
    let model: GoalsModel
    let goal: Goal?
    /// The plan being edited.
    private let currentPlan: WeekPlan?
    @State private var name: String
    @State private var outcome: String
    @State private var hasDueDate: Bool
    @State private var due: Date
    @State private var color: GoalColor
    @State private var hours: String
    @State private var days: Weekdays
    @Environment(\.dismiss) private var dismiss

    init(model: GoalsModel, summary: GoalSummary?) {
        self.model = model
        goal = summary?.goal
        currentPlan = summary?.weekPlan
        let dueDate = summary?.goal.dueDay.flatMap { LocalDay.date(from: $0, in: .current) }
        _name = State(initialValue: summary?.goal.name ?? "")
        _outcome = State(initialValue: summary?.goal.outcome ?? "")
        _hasDueDate = State(initialValue: dueDate != nil)
        _due = State(initialValue: dueDate ?? Date())
        _color = State(initialValue: summary?.goal.color ?? .orange)
        _hours = State(initialValue: summary.map { DailyHours.text($0.weekPlan) } ?? "")
        _days = State(initialValue: summary?.weekPlan.days ?? .all)
    }

    var body: some View {
        SheetLayout(
            title: goal == nil ? "New goal" : "Edit goal", action: goal == nil ? "Add goal" : "Save",
            canSave: draft != nil, save: save
        ) {
            LabeledField("Name") { InputField("What do you want to finish?", label: "Name", text: $name) }
            LabeledField("Outcome") {
                InputField("How will you know it's done? (optional)", label: "Outcome", text: $outcome)
             }
            HStack(alignment: .top, spacing: 24) {
                LabeledField("Hours per day") {
                    InputField("For example 1.5", label: "Hours per day", text: $hours).frame(width: 170)
                }
                LabeledField("Due date") {
                    HStack(spacing: 12) {
                        Toggle("Has a due date", isOn: $hasDueDate).font(.barlow(16))
                        if hasDueDate {
                            DatePicker("Due date", selection: $due, displayedComponents: .date)
                                .labelsHidden().datePickerStyle(.field)
                        }
                    }
                    .frame(height: 44)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 16) {
                    ForEach(Array(Weekdays.each.enumerated()), id: \.offset) { index, day in
                        Toggle(Self.dayNames[index], isOn: isPlanned(day))
                            .toggleStyle(.checkbox)
                            .font(.barlow(16))
                            .frame(minHeight: 44)
                    }
                }
                Text(planText).font(.barlow(14)).foregroundStyle(Palette.quietInk)
            }
            LabeledField("Colour") {
                HStack(spacing: 8) { ForEach(GoalColor.allCases, id: \.self, content: swatch) }
            }
            if goal != nil {
                Text("A change to the hours or days applies from this week on. Earlier weeks keep their plan.")
                    .font(.barlow(14)).foregroundStyle(Palette.quietInk)
            }
            if let error = model.errorText { Text(error).font(.barlow(15, .medium)) }
        }
    }

    private func swatch(_ option: GoalColor) -> some View {
        Button { color = option } label: {
            HStack(spacing: 8) {
                Circle().fill(option.bar).frame(width: 16, height: 16)
                Text(option.name).font(.barlow(16, .medium))
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(option.card, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(option == color ? Palette.ink : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(option == color ? .isSelected : [])
    }

    private var plan: WeekPlan? { DailyHours.plan(from: hours, days: days, current: currentPlan) }

    /// "Mon" to "Sun", in the Mac's language.
    private static let dayNames: [String] = {
        let fromSunday = Calendar.current.shortStandaloneWeekdaySymbols
        return Array(fromSunday[1...]) + [fromSunday[0]]
    }()

    private func isPlanned(_ day: Weekdays) -> Binding<Bool> {
        Binding(
            get: { days.contains(day) },
            set: { if $0 { days.insert(day) } else { days.remove(day) } })
    }

    private var planText: String {
        if days.isEmpty { return "Choose at least one day." }
        let count = days.count == 1 ? "1 day" : "\(days.count) days"
        guard let plan else { return "\(count) a week" }
        return "\(TimeText.duration(Int64(plan.minutes) * 60)) a week over \(count)"
    }

    /// Nil until there is a name, a valid number of hours and at least one day.
    private var draft: GoalDraft? {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let plan
        else { return nil }
        return GoalDraft(
            name: name, outcome: outcome,
            dueDay: hasDueDate ? LocalDay.string(for: due, in: .current) : nil,
            color: color, plan: plan)
    }

    private func save() {
        if let draft, model.save(draft, to: goal) { dismiss() }
    }
}

struct StartSession: View {
    let focus: FocusModel
    let goal: Goal
    @State private var title = ""
    @State private var minutes = 60
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetLayout(title: "Start a session", action: "Start", canSave: focus.snapshot == nil, save: start) {
            LabeledField("Title") { InputField(goal.name, label: "Title", text: $title) }
            LabeledField("Length") {
                LengthPicker(minutes: $minutes)
            }
            if let error = focus.errorText { Text(error).font(.barlow(15, .medium)) }
        }
    }

    private func start() {
        focus.start(goal, title: title, minutes: Int64(minutes))
        if focus.errorText == nil { dismiss() }
    }
}
