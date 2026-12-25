import HexChessUI
import SwiftUI

/// The player's rating, "Elo: 1500", at the top of the Play tab's main menu and its Online pages
/// (`HomeTopBar`'s `middle`): between the trophy and the settings on an iPhone, at the head of the
/// page on an iPhone Duo; never on an iPad or a Mac. Not for a guest, who has no rating. On the
/// other pages it fades as the page turns, as whatever has no counterpart does
/// (`fadesAsPageLeaves()`). Elo is a name (Arpad Elo's), not an acronym. It is the theme's accent,
/// as the trophy and the gear either side of it are (Sawyer, December 2026), not the accent's
/// darker words. A tap on it opens the leaderboard, as the trophy does: an extra, not a button
/// (Sawyer, December 2026), so nothing marks it as one or says so, not to VoiceOver or Voice
/// Control either: the trophy is there for that.
struct MenuRating: View {
    /// The page shows the rating (`isShown(on:)`).
    let isShown: Bool
    let showLeaderboard: () -> Void

    /// The main menu and the Online pages (Online, Host and Join); not Single Player's or Pass &
    /// Play's.
    static func isShown(on page: PlayTab.Page) -> Bool {
        switch page {
        case .main, .online, .host, .join: true
        case .singlePlayer, .passAndPlay, .sharePlay: false
        }
    }

    @EnvironmentObject private var account: Account
    @Environment(\.appTheme) private var theme

    var body: some View {
        if account.isLoggedIn {
            // The number verbatim, as the leaderboard and the profile write it.
            Text("Elo: \(Text(verbatim: "\(account.elo)"))")
                .font(.system(size: 21, weight: .semibold, design: .serif))
                .foregroundStyle(theme.accent)
                .lineLimit(1)
                // As tall to press as a button is.
                .padding(.vertical, 9)
                .contentShape(.rect)
                .onTapGesture(perform: showLeaderboard)
                .allowsHitTesting(isShown)
                .accessibilityRespondsToUserInteraction(false)
                .accessibilityIdentifier(A11y.Menu.rating)
                .animation(isShown ? .menuFadeIn : .menuFadeOut) { $0.opacity(isShown ? 1 : 0) }
                .accessibilityHidden(!isShown)
        }
    }
}
