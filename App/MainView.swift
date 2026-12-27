import SwiftUI

@MainActor
@Observable
final class Navigation {
    enum Screen: String, CaseIterable {
        case today = "Today", goals = "Goals"

        var icon: String {
            switch self {
            case .today: "calendar.day.timeline.left"
            case .goals: "target"
            }
        }
    }

    var screen = Screen.today
}

/// The sidebar and the chosen screen. Reports joins the sidebar when it is built.
struct MainView: View {
    let navigation: Navigation
    let today: DayModel
    let goals: GoalsModel
    let focus: FocusModel

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Navigation.Screen.allCases, id: \.self, content: item)
                Spacer()
            }
            .padding(12)
            .frame(width: 180)
            .background(Palette.sidebar)
            Group {
                switch navigation.screen {
                case .today:
                    TodayView(model: today, focus: focus) {
                        navigation.screen = .goals
                        goals.sheet = .new
                    }
                case .goals: GoalsView(model: goals, focus: focus)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.white)
        .foregroundStyle(Palette.ink)
        .environment(\.colorScheme, .light)
    }

    private func item(_ screen: Navigation.Screen) -> some View {
        let isChosen = navigation.screen == screen
        return Button { navigation.screen = screen } label: {
            Label { Text(screen.rawValue) } icon: { Image(systemName: screen.icon).frame(width: 22) }
                .font(.barlow(17, .semibold))
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(isChosen ? .white : .clear, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
