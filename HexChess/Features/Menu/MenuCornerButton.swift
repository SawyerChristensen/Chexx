import HexChessUI
import SwiftUI

/// The Play tab's button at the top left, or at the top of the column beside the tab rail on an
/// iPhone Duo: on the main menu the leaderboard's trophy; on a submenu the way back. The player's
/// rating is the top bar's middle (`MenuRating`).
///
/// One button that changes, not two that take turns: opening a submenu, the trophy turns into the
/// back chevron where it stands, in the same glass, rather than one button going and another
/// appearing, and the settings button beside it stays as it is. `PlayTab` presents the
/// leaderboard.
///
/// At the top left, as on an iPhone, an iPad and a Mac, it is a submenu's only way back, one page
/// back. Where the system moves it, on an iPhone Duo, it goes to the main menu, and the page has a
/// Back of its own as well (`MenuBackButton`). In a game, which the Play tab shows in the menu's
/// place, it is the way out of the game, back to the page it was started from (`leavesGame`).
struct MenuCornerButton: View {
    /// The button leads back, rather than to the leaderboard.
    let isBack: Bool
    /// The page has no Back of its own: this one goes one page back, and Escape presses it on a
    /// Mac or an iPad with a keyboard.
    let isOnlyBack: Bool
    /// The button leaves a game. Escape does not press it: a game is left only on purpose.
    var leavesGame = false
    let action: () -> Void

    @EnvironmentObject private var account: Account

    /// The way back's icon.
    static let backSymbol = "chevron.backward"

    var body: some View {
        Button(action: action) {
            // Changing to the Learn tab, it turns into the table of contents there (`TopCorner`).
            TopCornerIcon(tab: .play, systemName: isBack || leavesGame ? Self.backSymbol : LeaderboardView.symbol)
        }
        .crossPlatformHoverEffect()
        .keyboardShortcut(isBack && isOnlyBack && !leavesGame ? .cancelAction : nil)
        .accessibilityLabel(label)
        .accessibilityValue(!isBack && !leavesGame && account.isLoggedIn ? String(account.elo) : "")
        .accessibilityIdentifier(identifier)
    }

    private var label: Text {
        if leavesGame { return Text("Back") }
        guard isBack else { return Text("Leaderboard") }
        return isOnlyBack ? Text("Back") : Text("Main Menu")
    }

    private var identifier: String {
        if leavesGame { A11y.Game.back } else if isBack { A11y.Menu.back } else { A11y.Menu.leaderboard }
    }
}
