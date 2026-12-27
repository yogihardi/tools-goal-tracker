import FocusCore
import SwiftUI

/// Plans a block, or edits, deletes or starts one.
struct BlockEditor: View {
    let model: DayModel
    let focus: FocusModel
    private let block: DayBlock?
    @State private var goalId: Int64?
    @State private var title: String
    @State private var day: Date
    @State private var start: Date
    @State private var minutes: Int
    @Environment(\.dismiss) private var dismiss

    init(model: DayModel, focus: FocusModel, sheet: BlockSheet) {
        self.model = model
        self.focus = focus
        let dayText: String, startMinute: Int
        switch sheet {
        case .new(let day, let suggested):
            block = nil
            (dayText, startMinute) = (day, suggested)
        case .edit(let existing):
            block = existing
            (dayText, startMinute) = (existing.block.day, existing.block.startMinute)
        }
        _goalId = State(initialValue: block?.goal.id ?? model.goals.first?.id)
        _title = State(initialValue: block?.block.title ?? "")
        _day = State(initialValue: LocalDay.date(from: dayText, in: .current) ?? Date())
        _start = State(initialValue: ClockText.date(startMinute))
        _minutes = State(initialValue: block?.block.minutes ?? 60)
    }

    var body: some View {
        SheetLayout(
            title: block == nil ? "Plan a session" : "Edit block", action: block == nil ? "Add to plan" : "Save",
            canSave: goalId != nil, save: save
        ) {
            if let block { startRow(block) }
            LabeledField("Goal") {
                Picker("Goal", selection: $goalId) {
                    ForEach(choices) { Text($0.name).tag($0.id) }
                }
                .labelsHidden()
                .frame(height: 44)
            }
            LabeledField("Title") {
                InputField(choices.first { $0.id == goalId }?.name ?? "Title", label: "Title", text: $title)
            }
            HStack(spacing: 32) {
                LabeledField("Day") {
                    DatePicker(
                        "Day", selection: $day, in: Calendar.current.startOfDay(for: Date())...,
                        displayedComponents: .date
                    )
                    .labelsHidden().frame(height: 44)
                }
                LabeledField("Start time") {
                    DatePicker("Start time", selection: $start, displayedComponents: .hourAndMinute)
                        .labelsHidden().frame(height: 44)
                }
            }
            LabeledField("Length") { LengthPicker(minutes: $minutes) }
            if let error = model.errorText ?? focus.errorText { Text(error).font(.barlow(15, .medium)) }
            if let block {
                Button("Delete block", role: .destructive) { if model.delete(block) { dismiss() } }
                    .buttonStyle(.plain)
                    .font(.barlow(16, .medium))
                    .underline()
                    .frame(minHeight: 44)
            }
        }
    }

    private func startRow(_ block: DayBlock) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            MainButton("Start now") {
                focus.start(blockId: block.id)
                if focus.errorText == nil { dismiss() }
            }
            .disabled(block.start != .ready || focus.snapshot != nil)
            if let reason = reason(block.start) {
                Text(reason).font(.barlow(14)).foregroundStyle(Palette.quietInk)
            }
        }
    }

    private func reason(_ start: DayBlock.Start) -> String? {
        switch start {
        case .ready: nil
        case .notToday: "You can start it on its day."
        case .alreadyStarted: "This block already has a session."
        case .goalArchived: "Its goal is archived."
        case .sessionActive(let title): "Finish \u{201C}\(title)\u{201D} before starting another."
        }
    }

    /// An archived goal stays available on a block that already has it.
    private var choices: [Goal] {
        guard let goal = block?.goal, !model.goals.contains(where: { $0.id == goal.id }) else { return model.goals }
        return model.goals + [goal]
    }

    private func save() {
        guard let goalId else { return }
        let draft = BlockDraft(
            goalId: goalId, title: title, day: LocalDay.string(for: day, in: .current),
            startMinute: ClockText.minute(of: start), minutes: minutes)
        if model.save(draft, to: block) { dismiss() }
    }
}
