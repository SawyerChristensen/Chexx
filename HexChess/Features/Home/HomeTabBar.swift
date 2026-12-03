import HexChessUI
import SwiftUI

/// The home screen's tabs.
enum HomeTab: CaseIterable, Identifiable {
    case play, puzzles, learn, profile

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .play: "Play"
        case .puzzles: "Puzzles"
        case .learn: "Learn"
        case .profile: "Profile"
        }
    }

    func symbol(selected: Bool) -> String {
        switch self {
        case .play: selected ? "crown.fill" : "crown"
        case .puzzles: selected ? "puzzlepiece.fill" : "puzzlepiece"
        case .learn: selected ? "book.closed.fill" : "book.closed"
        case .profile: selected ? "person.crop.circle.fill" : "person.crop.circle"
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .play: A11y.Tab.play
        case .puzzles: A11y.Tab.puzzles
        case .learn: A11y.Tab.learn
        case .profile: A11y.Tab.profile
        }
    }
}

/// The bar along the bottom of the home screen.
///
/// Drawn here rather than by `TabView`, so that a game, pushed onto the `NavigationStack` that
/// holds the whole home screen, covers it; and so that it is the same bar on the Mac, where
/// `TabView` is a row of tabs at the top of the window.
struct HomeTabBar: View {
    @Binding var selection: HomeTab

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(HomeTab.allCases) { tab in
                button(for: tab)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 2)
        .frame(maxWidth: 500)
        .frame(maxWidth: .infinity)
        .background {
            MenuBackground.color(colorScheme)
                .overlay(alignment: .top) { Divider() }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func button(for tab: HomeTab) -> some View {
        let isSelected = tab == selection
        return Button {
            selection = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.symbol(selected: isSelected))
                    .font(.system(size: 22))
                    .frame(height: 26)
                Text(tab.title)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(tab.accessibilityIdentifier)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
