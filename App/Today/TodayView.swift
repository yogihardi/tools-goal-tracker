import FocusCore
import SwiftUI

struct TodayView: View {
    @Bindable var model: DayModel
    let focus: FocusModel
    let onAddGoal: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header
            if model.sheet == nil, let error = model.errorText {
                Text(error).font(.barlow(16, .medium))
            }
            if let summary = model.summary {
                HStack(alignment: .top, spacing: 28) {
                    DayTimeline(summary: summary) { model.sheet = .edit($0) }
                        // A new day starts at its own scroll position.
                        .id(summary.day)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            if focus.snapshot != nil { ActiveSession(focus: focus) }
                            HabitList(summary: summary, model: model)
                            note
                        }
                    }
                    .frame(width: 290)
                }
            }
        }
        .padding([.horizontal, .top], 32)
        .onAppear { model.refresh() }
        .onDisappear { model.saveNoteNow() }
        // A running session changes the totals and the Actual column.
        .onChange(of: focus.now) { model.refresh() }
        .task {
            // Moves the line for the current time when no session is running.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60)))
                model.refresh()
            }
        }
        .sheet(item: $model.sheet) { BlockEditor(model: model, focus: focus, sheet: $0) }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.barlow(32, .bold)).accessibilityAddTraits(.isHeader)
                if let summary = model.summary {
                    Text(
                        "\(TimeText.duration(summary.doneSeconds)) done of "
                            + "\(TimeText.duration(Int64(summary.plannedMinutes) * 60)) planned"
                    )
                    .font(.barlow(17)).foregroundStyle(Palette.quietInk)
                }
            }
            Spacer(minLength: 0)
            if !model.isToday { MainButton("Today", isQuiet: true, action: model.showToday) }
            arrow("chevron.left", "Previous day", -1)
            arrow("chevron.right", "Next day", 1)
            if model.summary?.position != .past {
                if model.goals.isEmpty {
                    MainButton("Add your first goal", action: onAddGoal)
                } else {
                    MainButton("Plan a session", action: model.planBlock)
                }
            }
        }
    }

    private var title: String {
        LocalDay.date(from: model.day, in: .current)?
            .formatted(.dateTime.weekday(.wide).day().month(.wide)) ?? model.day
    }

    private func arrow(_ icon: String, _ label: String, _ days: Int) -> some View {
        Button { model.move(by: days) } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var note: some View {
        let day = model.day
        return VStack(alignment: .leading, spacing: 8) {
            Text(model.isToday ? "Note for today" : "Note").font(.barlow(19, .semibold))
                .accessibilityAddTraits(.isHeader)
            TextEditor(text: Binding(get: { model.noteText }, set: { model.noteChanged($0, on: day) }))
                .font(.barlow(16))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(height: 170)
                .background(.white, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.line))
                .id(day)
                .accessibilityLabel("Note for \(title)")
        }
        .padding(.bottom, 32)
    }
}

private struct ActiveSession: View {
    let focus: FocusModel

    var body: some View {
        if let session = focus.snapshot?.session, let goal = focus.goal {
            VStack(alignment: .leading, spacing: 10) {
                Text(session.title).font(.barlow(20, .semibold))
                if session.title != goal.name { Text(goal.name).font(.barlow(15)) }
                if session.status == .checkin {
                    Text("Time to check in. Answer in the widget.").font(.barlow(16, .medium))
                } else {
                    Text(TimeText.clock(focus.remaining)).font(.timer(44))
                        .accessibilityLabel("\(TimeText.duration(focus.remaining)) left")
                    GeometryReader { proxy in
                        goal.color.bar.frame(width: proxy.size.width * focus.fractionLeft)
                    }
                    .frame(height: 12)
                    .background(goal.color.track)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .accessibilityHidden(true)
                    Text(focus.isPaused ? "Paused" : "left").font(.barlow(15)).foregroundStyle(Palette.quietInk)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(goal.color.card, in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

// MARK: - Habits

private struct HabitList: View {
    let summary: DaySummary
    let model: DayModel
    @State private var newTitle = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Daily habits").font(.barlow(19, .semibold)).accessibilityAddTraits(.isHeader)
            ForEach(summary.habits) { habit in
                HabitRow(
                    habit: habit, canTick: summary.position != .future, isFirst: habit == summary.habits.first,
                    isLast: habit == summary.habits.last, model: model)
            }
            HStack(spacing: 8) {
                InputField("Add a habit", text: $newTitle).onSubmit(add)
                MainButton("Add", isQuiet: true, action: add)
                    .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 4)
        }
    }

    private func add() {
        guard !newTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if model.addHabit(newTitle) { newTitle = "" }
    }
}

private struct HabitRow: View {
    let habit: DayHabit
    let canTick: Bool
    let isFirst: Bool
    let isLast: Bool
    let model: DayModel
    /// The new name while renaming.
    @State private var draft: String?

    var body: some View {
        if let draft {
            VStack(alignment: .leading, spacing: 8) {
                InputField("Habit", text: Binding(get: { draft }, set: { self.draft = $0 })).onSubmit(rename)
                HStack(spacing: 8) {
                    MainButton("Save", action: rename)
                    MainButton("Cancel", isQuiet: true) { self.draft = nil }
                }
            }
            .padding(.vertical, 4)
        } else {
            HStack(spacing: 4) {
                Button { model.set(habit, ticked: !habit.isTicked) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: habit.isTicked ? "checkmark.square.fill" : "square")
                            .font(.system(size: 20))
                        Text(habit.habit.title).font(.barlow(17))
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!canTick)
                .opacity(canTick ? 1 : 0.6)
                .accessibilityLabel(habit.habit.title)
                .accessibilityValue(habit.isTicked ? "Done" : "Not done")
                // One that is already archived only shows on past days.
                if habit.habit.archivedAt == nil {
                    MoreMenu("Rename, move or archive \(habit.habit.title)") {
                        Button("Rename") { draft = habit.habit.title }
                        Button("Move up") { model.move(habit, by: -1) }.disabled(isFirst)
                        Button("Move down") { model.move(habit, by: 1) }.disabled(isLast)
                        Divider()
                        Button("Archive (keeps past ticks)") { model.archive(habit) }
                    }
                }
            }
        }
    }

    private func rename() {
        if let draft, model.rename(habit, to: draft) { self.draft = nil }
    }
}
