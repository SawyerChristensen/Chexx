import HexChessUI
import SwiftUI

/// The Play tab's button at the top left, or at the top of the column beside the tab rail on an
/// iPhone Duo: on the main menu the leaderboard's trophy and, once signed in, the player's rating
/// beside it; on a submenu the way back to the main menu.
///
/// One button that changes, not two that take turns: opening a submenu, the trophy turns into the
/// back chevron where it stands, in the same glass, rather than one button going and another
/// appearing, and the settings button beside it stays as it is. `PlayTab` presents the
/// leaderboard.
struct MenuCornerButton: View {
    /// The button leads back to the main menu, rather than to the leaderboard.
    let isBack: Bool
    let action: () -> Void

    @EnvironmentObject private var account: Account
    @Environment(\.colorScheme) private var colorScheme
    #if canImport(UIKit)
    /// In the narrow column of an iPhone Duo's bars the rating does not fit beside the trophy.
    @State private var hasVerticalBar = false
    #else
    private let hasVerticalBar = false
    #endif

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                TopBarIcon(systemName: isBack ? "chevron.backward" : LeaderboardView.symbol)
                    .contentTransition(.symbolEffect(.replace))
                if !isBack && account.isLoggedIn && !hasVerticalBar {
                    rating
                }
            }
        }
        .crossPlatformHoverEffect()
        .accessibilityLabel(isBack ? Text("Main Menu") : Text("Leaderboard"))
        .accessibilityValue(!isBack && account.isLoggedIn ? String(account.elo) : "")
        .accessibilityIdentifier(isBack ? A11y.Menu.back : A11y.Menu.leaderboard)
        #if canImport(UIKit)
        .readsVerticalBar($hasVerticalBar)
        #endif
    }

    private var rating: some View {
        Text(verbatim: "\(account.elo)")
            .font(.system(size: 17, weight: .semibold, design: .serif))
            .foregroundStyle(MenuButtonLabel.outlinedText(colorScheme))
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
            .transition(.opacity.combined(with: .scale(scale: 0.5, anchor: .leading)))
    }
}
