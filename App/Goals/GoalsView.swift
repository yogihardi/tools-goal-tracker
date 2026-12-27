import FocusCore
import SwiftUI

struct GoalsView: View {
    @Bindable var model: GoalsModel
    let focus: FocusModel
    @State private var archiving: GoalSummary?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text("Goals").font(.barlow(32, .bold)).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !model.summaries.isEmpty { MainButton("New goal") { model.sheet = .new } }
                }
                if model.sheet == nil, let error = model.errorText {
                    Text(error).font(.barlow(16, .medium))
                }
                if let first = model.summaries.first {
                    card(first, isLarge: true)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 310), spacing: 20, alignment: .top)],
                        alignment: .leading, spacing: 20
                    ) {
                        ForEach(model.summaries.dropFirst()) { card($0, isLarge: false) }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("A goal is something you want to finish, with the hours a week you'll give it.")
                            .font(.barlow(17)).foregroundStyle(Palette.quietInk)
                        MainButton("Add your first goal") { model.sheet = .new }
                    }
                }
            }
            .padding(32)
            .frame(maxWidth: 1040, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // A running session adds to this week's time.
        .onChange(of: focus.now) { model.refresh() }
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .new: GoalEditor(model: model, summary: nil)
            case .edit(let summary): GoalEditor(model: model, summary: summary)
            case .start(let summary): StartSession(focus: focus, goal: summary.goal)
            }
        }
        .confirmationDialog(
            "Archive \u{201C}\(archiving?.goal.name ?? "")\u{201D}?",
            isPresented: Binding(get: { archiving != nil }, set: { if !$0 { archiving = nil } }),
            presenting: archiving
        ) { summary in
            Button("Archive goal") { model.archive(summary) }
        } message: { _ in
            Text("It leaves Goals and the widget. Its history is kept, but there is no way to bring it back yet.")
        }
    }

    private func card(_ summary: GoalSummary, isLarge: Bool) -> some View {
        GoalCard(
            summary: summary, isLarge: isLarge, model: model,
            activeTitle: focus.snapshot?.session.title, onArchive: { archiving = summary })
    }
}

private struct GoalCard: View {
    let summary: GoalSummary
    let isLarge: Bool
    let model: GoalsModel
    /// The session in progress, on any goal.
    let activeTitle: String?
    let onArchive: () -> Void
    @State private var isOpen = false

    private var goal: Goal { summary.goal }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(goal.name).font(.barlow(isLarge ? 28 : 21, .semibold))
                        .accessibilityAddTraits(.isHeader)
                    if !goal.outcome.isEmpty { Text(goal.outcome).font(.barlow(16)) }
                    if let due { Text("Due \(due)").font(.barlow(15)).foregroundStyle(Palette.quietInk) }
                }
                Spacer(minLength: 8)
                actions
            }
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { proxy in
                    goal.color.bar.frame(width: proxy.size.width * fraction)
                }
                .frame(height: 12)
                .background(goal.color.track)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
                Text(weekText).font(.barlow(16, .medium))
            }
            if isLarge {
                MilestoneList(summary: summary, model: model)
            } else {
                Button { isOpen.toggle() } label: {
                    HStack(spacing: 8) {
                        Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                        Text(milestoneText).font(.barlow(16, .medium))
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isOpen ? "Hides the milestones" : "Shows the milestones")
                if isOpen { MilestoneList(summary: summary, model: model) }
            }
            VStack(alignment: .leading, spacing: 6) {
                MainButton("Start a session") { model.sheet = .start(summary) }
                    .disabled(activeTitle != nil)
                if let activeTitle {
                    Text("Finish \u{201C}\(activeTitle)\u{201D} before starting another.")
                        .font(.barlow(14)).foregroundStyle(Palette.quietInk)
                }
            }
        }
        .padding(isLarge ? 28 : 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(goal.color.card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var actions: some View {
        Menu {
            Button("Edit goal") { model.sheet = .edit(summary) }
            Divider()
            Button("Move up") { model.move(summary, by: -1) }.disabled(model.summaries.first?.id == summary.id)
            Button("Move down") { model.move(summary, by: 1) }.disabled(model.summaries.last?.id == summary.id)
            Divider()
            Button("Archive goal") { onArchive() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("Edit, move or archive \(goal.name)")
    }

    private var due: String? {
        goal.dueDay.flatMap { LocalDay.date(from: $0, in: .current) }?
            .formatted(.dateTime.day().month(.wide).year())
    }

    private var fraction: Double {
        guard summary.weekPlanMinutes > 0 else { return 0 }
        return min(1, Double(summary.weekSeconds) / Double(summary.weekPlanMinutes * 60))
    }

    private var weekText: String {
        let spent = TimeText.duration(summary.weekSeconds)
        guard summary.weekPlanMinutes > 0 else { return "\(spent) this week, no weekly plan" }
        return "\(spent) of \(TimeText.duration(Int64(summary.weekPlanMinutes) * 60)) this week"
    }

    private var milestoneText: String {
        guard !summary.milestones.isEmpty else { return "Milestones" }
        let reached = summary.milestones.count { $0.completedAt != nil }
        return "\(reached) of \(summary.milestones.count) milestones reached"
    }
}

private struct MilestoneList: View {
    let summary: GoalSummary
    let model: GoalsModel
    @State private var newTitle = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(summary.milestones) {
                MilestoneRow(milestone: $0, color: summary.goal.color, model: model)
            }
            HStack(spacing: 8) {
                InputField("Add a milestone", text: $newTitle).onSubmit(add)
                MainButton("Add", isQuiet: true, action: add)
                    .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 6)
        }
    }

    private func add() {
        guard !newTitle.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if model.addMilestone(newTitle, to: summary) { newTitle = "" }
    }
}

private struct MilestoneRow: View {
    let milestone: Milestone
    let color: GoalColor
    let model: GoalsModel
    /// The new title while renaming.
    @State private var draft: String?

    private var isTicked: Bool { milestone.completedAt != nil }

    var body: some View {
        HStack(spacing: 8) {
            if let draft {
                InputField("Milestone", text: Binding(get: { draft }, set: { self.draft = $0 })).onSubmit(rename)
                MainButton("Save", action: rename)
                MainButton("Cancel", isQuiet: true) { self.draft = nil }
            } else {
                Button { model.set(milestone, ticked: !isTicked) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: isTicked ? "checkmark.square.fill" : "square")
                            .font(.system(size: 20)).foregroundStyle(color.bar)
                        Text(milestone.title).font(.barlow(17))
                        Spacer(minLength: 0)
                        if let reached {
                            Text(reached).font(.barlow(14)).foregroundStyle(Palette.quietInk)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(milestone.title)
                .accessibilityValue(isTicked ? "Reached" : "Not reached")
                Menu {
                    Button("Rename") { draft = milestone.title }
                    Button(isTicked ? "Delete (untick it first)" : "Delete") { model.delete(milestone) }
                        .disabled(isTicked)
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("Rename or delete \(milestone.title)")
            }
        }
        .padding(.vertical, draft == nil ? 0 : 4)
    }

    private var reached: String? {
        milestone.completedAt.map {
            Date(timeIntervalSince1970: TimeInterval($0)).formatted(.dateTime.day().month(.abbreviated))
        }
    }

    private func rename() {
        if let draft, model.rename(milestone, to: draft) { self.draft = nil }
    }
}

struct InputField: View {
    let title: String
    @Binding var text: String

    init(_ title: String, text: Binding<String>) {
        self.title = title
        _text = text
    }

    var body: some View {
        TextField(title, text: $text, prompt: Text(title).foregroundStyle(Palette.quietInk))
            .textFieldStyle(.plain)
            .font(.barlow(16))
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.line))
    }
}
