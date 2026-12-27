import FocusCore
import SwiftUI

/// New goal, or editing one.
struct GoalEditor: View {
    let model: GoalsModel
    let goal: Goal?
    @State private var name: String
    @State private var outcome: String
    @State private var hasDueDate: Bool
    @State private var due: Date
    @State private var color: GoalColor
    @State private var hours: String
    @Environment(\.dismiss) private var dismiss

    init(model: GoalsModel, summary: GoalSummary?) {
        self.model = model
        goal = summary?.goal
        let dueDate = summary?.goal.dueDay.flatMap { LocalDay.date(from: $0, in: .current) }
        _name = State(initialValue: summary?.goal.name ?? "")
        _outcome = State(initialValue: summary?.goal.outcome ?? "")
        _hasDueDate = State(initialValue: dueDate != nil)
        _due = State(initialValue: dueDate ?? Date())
        _color = State(initialValue: summary?.goal.color ?? .orange)
        _hours = State(initialValue: summary.map { WeeklyHours.text($0.weekPlanMinutes) } ?? "")
    }

    var body: some View {
        SheetLayout(
            title: goal == nil ? "New goal" : "Edit goal", action: goal == nil ? "Add goal" : "Save",
            canSave: draft != nil, save: save
        ) {
            LabeledField("Name") { InputField("What do you want to finish?", text: $name) }
            LabeledField("Outcome") { InputField("How will you know it's done? (optional)", text: $outcome) }
            HStack(alignment: .top, spacing: 24) {
                LabeledField("Hours per week") { InputField("For example 7.5", text: $hours).frame(width: 170) }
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
            LabeledField("Colour") {
                HStack(spacing: 8) { ForEach(GoalColor.allCases, id: \.self, content: swatch) }
            }
            if goal != nil {
                Text("A change to the hours applies from this week on. Earlier weeks keep their plan.")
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

    /// Nil until there is a name and a valid number of hours.
    private var draft: GoalDraft? {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            let minutes = WeeklyHours.minutes(from: hours)
        else { return nil }
        return GoalDraft(
            name: name, outcome: outcome,
            dueDay: hasDueDate ? LocalDay.string(for: due, in: .current) : nil,
            color: color, weeklyMinutes: minutes)
    }

    private func save() {
        if let draft, model.save(draft, to: goal) { dismiss() }
    }
}

struct StartSession: View {
    let focus: FocusModel
    let goal: Goal
    @State private var title = ""
    @State private var minutes: Int64 = 60
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetLayout(title: "Start a session", action: "Start", canSave: focus.snapshot == nil, save: start) {
            LabeledField("Title") { InputField(goal.name, text: $title) }
            LabeledField("Length") {
                HStack(spacing: 6) {
                    ForEach([15, 25, 45, 60, 90, 120, 180] as [Int64], id: \.self) { option in
                        Button { minutes = option } label: {
                            Text(TimeText.duration(option * 60))
                                .font(.barlow(15, .medium))
                                .fixedSize()
                                .padding(.horizontal, 10)
                                .frame(minHeight: 44)
                                .foregroundStyle(option == minutes ? .white : Palette.ink)
                                .background(
                                    option == minutes ? Palette.ink : Palette.sidebar,
                                    in: RoundedRectangle(cornerRadius: 10))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(option == minutes ? .isSelected : [])
                    }
                }
            }
            if let error = focus.errorText { Text(error).font(.barlow(15, .medium)) }
        }
    }

    private func start() {
        focus.start(goal, title: title, minutes: minutes)
        if focus.errorText == nil { dismiss() }
    }
}

private struct SheetLayout<Content: View>: View {
    let title: String
    let action: String
    let canSave: Bool
    let save: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(title).font(.barlow(26, .semibold)).accessibilityAddTraits(.isHeader)
            content
            HStack(spacing: 10) {
                Spacer()
                MainButton("Cancel", isQuiet: true) { dismiss() }.keyboardShortcut(.cancelAction)
                MainButton(action, action: save).keyboardShortcut(.defaultAction).disabled(!canSave)
            }
        }
        .padding(28)
        .frame(width: 580)
        .background(.white)
        .foregroundStyle(Palette.ink)
        .environment(\.colorScheme, .light)
    }
}

private struct LabeledField<Content: View>: View {
    let label: String
    @ViewBuilder let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.barlow(15, .semibold)).accessibilityHidden(true)
            content
        }
    }
}
