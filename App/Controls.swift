import FocusCore
import SwiftUI

// Controls shared by the main window's screens.

struct MainButton: View {
    let title: String
    var isQuiet = false
    let action: () -> Void

    init(_ title: String, isQuiet: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isQuiet = isQuiet
        self.action = action
    }

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.barlow(16, .semibold))
                .foregroundStyle(isQuiet ? Palette.ink : .white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(isQuiet ? .white : Palette.ink, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(isQuiet ? Palette.line : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.6)
    }
}

struct InputField: View {
    private let prompt: String
    /// What VoiceOver calls the field, when the prompt is only an example.
    private let label: String
    @Binding private var text: String

    init(_ prompt: String, label: String? = nil, text: Binding<String>) {
        self.prompt = prompt
        self.label = label ?? prompt
        _text = text
    }

    var body: some View {
        TextField(label, text: $text, prompt: Text(prompt).foregroundStyle(Palette.quietInk))
            .accessibilityLabel(label)
            .textFieldStyle(.plain)
            .font(.barlow(16))
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(.white, in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.line))
    }
}

struct SheetLayout<Content: View>: View {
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

struct LabeledField<Content: View>: View {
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

/// One of a few choices in a row.
struct ChoiceButton: View {
    let title: String
    let isChosen: Bool
    let action: () -> Void

    init(_ title: String, isChosen: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isChosen = isChosen
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.barlow(15, .medium))
                .fixedSize()
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .foregroundStyle(isChosen ? .white : Palette.ink)
                .background(isChosen ? Palette.ink : Palette.sidebar, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

struct LengthPicker: View {
    @Binding var minutes: Int

    /// A length set some other way is offered too, so editing never changes it by surprise.
    private var options: [Int] { Set([15, 25, 45, 60, 90, 120, 180, minutes]).sorted() }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { option in
                ChoiceButton(TimeText.duration(Int64(option) * 60), isChosen: option == minutes) { minutes = option }
            }
        }
    }
}

/// The "..." menu beside something that can be changed.
struct MoreMenu<Items: View>: View {
    let label: String
    @ViewBuilder let items: Items

    init(_ label: String, @ViewBuilder items: () -> Items) {
        self.label = label
        self.items = items()
    }

    var body: some View {
        Menu { items } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(label)
    }
}

struct ArrowButton: View {
    let icon: String
    let label: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.line))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(label)
    }
}

extension TimeText {
    /// "6 h 10 min of 8 h 35 min", or that nothing was planned.
    static func against(_ seconds: Int64, planned minutes: Int) -> String {
        let spent = duration(seconds)
        return minutes > 0 ? "\(spent) of \(duration(Int64(minutes) * 60))" : "\(spent), no plan"
    }
}
