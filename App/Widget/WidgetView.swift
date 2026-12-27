import FocusCore
import SwiftUI

struct WidgetView: View {
    let model: FocusModel
    let settings: AppSettings
    let onResize: (CGSize) -> Void

    var body: some View {
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                // Resize the window after this layout pass, not during it.
                Task { onResize(size) }
            }
            // The window grows away from its screen edge, so the content holds on to that side.
            .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: alignment)
            .background(Palette.widgetBackground)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Palette.widgetBorder))
            .foregroundStyle(.white)
            .environment(\.colorScheme, .dark)
            .ignoresSafeArea()
    }

    private var alignment: Alignment {
        switch settings.edge {
        case .top: .top
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        }
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18) }

    @ViewBuilder private var content: some View {
        if model.mode == .slim {
            SlimBar(model: model, isHorizontal: settings.edge.isHorizontal)
                .frame(width: settings.edge.slimSize.width, height: settings.edge.slimSize.height)
        } else {
            VStack(alignment: .leading, spacing: 14) {
                switch model.mode {
                case .open: OpenSession(model: model, edge: settings.edge)
                case .checkIn: CheckIn(model: model)
                case .whatsNext, .slim: WhatsNext(model: model)
                }
                if let error = model.errorText {
                    Text(error).font(.barlow(14)).foregroundStyle(Palette.widgetQuietText).lineLimit(4)
                }
            }
            .padding(22)
            .frame(width: 320, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Slim

private struct SlimBar: View {
    let model: FocusModel
    /// Lying along the top or bottom of the screen.
    let isHorizontal: Bool

    var body: some View {
        Button(action: model.expand) {
            Group { if isHorizontal { horizontal } else { vertical } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }

    @ViewBuilder private var time: some View {
        if model.snapshot != nil {
            Text(TimeText.slim(model.remaining)).font(.timer(26)).fixedSize().frame(height: 28)
        }
    }

    private var title: some View { Text(label).font(.barlow(16, .semibold)).lineLimit(1) }

    private var horizontal: some View {
        HStack(spacing: 12) {
            time
            GeometryReader { proxy in accent.frame(width: proxy.size.width * model.fractionLeft) }
                .frame(minWidth: 70)
                .frame(height: 28)
                .background(Palette.widgetTrack)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            title.frame(maxWidth: 130).fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 16)
    }

    private var vertical: some View {
        VStack(spacing: 12) {
            time
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    accent.frame(height: proxy.size.height * model.fractionLeft)
                }
            }
            .frame(width: 28)
            .background(Palette.widgetTrack)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            SidewaysLayout(maxLength: 150) {
                title.rotationEffect(.degrees(-90))
            }
        }
        .padding(.vertical, 16)
    }

    private var accent: Color { model.goal?.color.onDark ?? Palette.widgetTrack }

    private var label: String {
        guard let session = model.snapshot?.session else { return "Pick a focus" }
        return model.isPaused ? "Paused" : session.title
    }

    private var accessibilityLabel: String {
        guard let session = model.snapshot?.session else { return "Pick a focus" }
        return "\(session.title), \(TimeText.duration(model.remaining)) left\(model.isPaused ? ", paused" : "")"
    }
}

/// Gives a view turned by 90 degrees the space it really takes up.
private struct SidewaysLayout: Layout {
    let maxLength: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(textProposal) ?? .zero
        return CGSize(width: size.height, height: size.width)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: textProposal)
    }

    private var textProposal: ProposedViewSize { ProposedViewSize(width: maxLength, height: nil) }
}

// MARK: - Open

private struct OpenSession: View {
    let model: FocusModel
    let edge: WidgetEdge

    var body: some View {
        if let session = model.snapshot?.session, let goal = model.goal {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title).font(.barlow(22, .semibold)).lineLimit(2)
                    if session.title != goal.name {
                        Text(goal.name).font(.barlow(15)).foregroundStyle(Palette.widgetQuietText).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Button(action: model.collapse) {
                    Image(systemName: collapseIcon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Palette.widgetQuietText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Collapse to slim bar")
                .padding(.top, -8)
                .padding(.trailing, -10)
            }
            Text(TimeText.clock(model.remaining))
                .font(.timer(76))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(height: 72)
                .accessibilityLabel("\(TimeText.duration(model.remaining)) left")
            VStack(alignment: .leading, spacing: 8) {
                GeometryReader { proxy in
                    goal.color.onDark.frame(width: proxy.size.width * model.fractionLeft)
                }
                .frame(height: 14)
                .background(Palette.widgetTrack)
                .clipShape(RoundedRectangle(cornerRadius: 7))
                .accessibilityHidden(true)
                Text(status).font(.barlow(15)).foregroundStyle(Palette.widgetQuietText)
            }
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    WidgetButton(model.isPaused ? "Resume" : "Pause", action: model.togglePause)
                    WidgetButton("Add 15 min", action: model.addTime)
                }
                WidgetButton("Finish session", fill: goal.color.onDark, action: model.finish)
                Button { model.onOpenToday?() } label: {
                    Text("Open Today")
                        .font(.barlow(15, .medium))
                        .foregroundStyle(Palette.widgetQuietText)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// Points to the screen edge the widget shrinks towards.
    private var collapseIcon: String {
        switch edge {
        case .top: "chevron.up"
        case .bottom: "chevron.down"
        case .left: "chevron.left"
        case .right: "chevron.right"
        }
    }

    private var status: String {
        let spent = TimeText.duration(model.spent)
        if model.isPaused { return "Paused after \(spent)" }
        return "\(TimeText.duration(model.snapshot?.allowedSeconds ?? 0)) session, \(spent) spent"
    }
}

// MARK: - Check-in

private struct CheckIn: View {
    let model: FocusModel

    var body: some View {
        if let session = model.snapshot?.session, let goal = model.goal {
            Text("How did it go?").font(.barlow(24, .semibold))
            Text(summary(session, goal)).font(.barlow(16)).foregroundStyle(Palette.widgetQuietText).lineLimit(2)
            // Saved as it is typed, so a half-written note survives quitting.
            TextField(
                "Add a note", text: Binding(get: { session.note }, set: { model.saveNote($0) }),
                prompt: Text("Add a note").foregroundStyle(Palette.widgetQuietText)
            )
            .textFieldStyle(.plain)
            .font(.barlow(16))
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(Palette.widgetTrack, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.widgetBorder))
            VStack(spacing: 8) {
                WidgetButton("Done as planned", fill: goal.color.onDark) { model.answer(.done) }
                WidgetButton("Need 15 more minutes") { model.answer(.needMoreTime) }
                WidgetButton("Got distracted") { model.answer(.distracted) }
            }
        }
    }

    private func summary(_ session: Session, _ goal: Goal) -> String {
        let spent = TimeText.duration(model.spent)
        return session.title == goal.name
            ? "\(spent) on \(goal.name)" : "\(spent) of \(session.title) on \(goal.name)"
    }
}

// MARK: - What's next

private struct WhatsNext: View {
    let model: FocusModel
    @State private var pickedGoalId: Int64?

    var body: some View {
        if let logged = model.justLogged {
            Text(logged).font(.barlow(15)).foregroundStyle(Palette.widgetQuietText)
        }
        Text("What's next?").font(.barlow(24, .semibold))
        if !model.upcoming.isEmpty {
            rows(model.upcoming) { next in
                WidgetRow(
                    title: next.block.title, detail: next.goal.name,
                    trailing: TimeText.duration(Int64(next.block.minutes) * 60)
                ) { model.start(blockId: next.id) }
            }
        } else if let picked = pickedGoal {
            rows(model.goals) { goal in
                WidgetRow(title: goal.name, mark: goal.id == picked.id ? goal.color.onDark : nil) {
                    pickedGoalId = goal.id
                }
                .accessibilityAddTraits(goal.id == picked.id ? .isSelected : [])
            }
            HStack(spacing: 8) {
                WidgetButton("25 min") { model.start(picked, minutes: 25) }
                WidgetButton("1 h") { model.start(picked, minutes: 60) }
                WidgetButton("2 h") { model.start(picked, minutes: 120) }
            }
        } else {
            WidgetButton("Add your first goal") { model.onAddGoal?() }
        }
    }

    private var pickedGoal: Goal? { model.goals.first { $0.id == pickedGoalId } ?? model.goals.first }

    /// A long list scrolls instead of growing past the screen.
    @ViewBuilder private func rows<Item: Identifiable, Row: View>(
        _ items: [Item], @ViewBuilder row: @escaping (Item) -> Row
    ) -> some View {
        let list = VStack(spacing: 8) { ForEach(items) { row($0) } }
        if items.count > 5 { ScrollView { list }.frame(height: 330) } else { list }
    }
}

// MARK: - Controls

private struct WidgetButton: View {
    let title: String
    let fill: Color?
    let action: () -> Void

    init(_ title: String, fill: Color? = nil, action: @escaping () -> Void) {
        self.title = title
        self.fill = fill
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.barlow(16, fill == nil ? .semibold : .bold))
                .foregroundStyle(fill == nil ? .white : Palette.onAccent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(fill ?? Palette.widgetButton, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct WidgetRow: View {
    let title: String
    var detail: String?
    var trailing: String?
    /// Shows a tick in this colour when set.
    var mark: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.barlow(17, .semibold)).lineLimit(1)
                    if let detail {
                        Text(detail).font(.barlow(14)).foregroundStyle(Palette.widgetQuietText).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if let trailing { Text(trailing).font(.barlow(16, .semibold)).fixedSize() }
                if let mark {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(mark)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: detail == nil ? 44 : 60)
            .background(Palette.widgetButton, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
