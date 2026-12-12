import HexChessUI
import SwiftUI

/// The home screen's tabs, in the order the tab bar shows them.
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

    /// The outline: the tab bar fills it in where that is the platform's look.
    var symbol: String {
        switch self {
        case .play: "crown"
        case .puzzles: "puzzlepiece"
        case .learn: "text.book.closed"
        case .profile: "person.crop.circle"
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
