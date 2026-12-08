import HexChessUI
import SwiftUI

/// The Profile tab: the player's profile and achievements, a guest's as well as a signed-in
/// player's. The profile stays in place and the achievements scroll on their own: under it where
/// the space stands upright, no wider than reads well on an iPad or a Mac; beside it where the
/// space is wide, and either side of the fold on a partly folded iPhone Duo, in the same
/// arrangements as the Play tab's (`MenuArrangement`, `ProfileView`). The leaderboard opens
/// from the main menu (`MenuCornerButton`). No title in the top bar, as on the other tabs: the tab
/// bar names it, and the player's name heads the page. At its top left, where the Play tab has its
/// trophy, a Game Center player has Game Center (`ProfileCornerButton`).
struct ProfileTab: View {
    @EnvironmentObject private var account: Account
    @Environment(\.topCorner) private var topCorner

    /// The whole screen, bars and all, in global coordinates: what a folded half is measured
    /// against, as on the Play tab.
    @State private var screen = CGRect.zero

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            // The Mac's toolbar has the way back alone; Game Center is under the achievements.
            HomeTopBar()
            #else
            if account.isGameCenterAccount {
                HomeTopBar(leadingButtons: { ProfileCornerButton() })
            } else {
                HomeTopBar()
            }
            #endif

            GeometryReader { space in
                let frame = space.frame(in: .global)
                // The page fills the space from its corner, so a fold it is given lines up with
                // the screen's.
                ProfileView(
                    arrangement: MenuArrangement(size: space.size, fold: MenuFold.band(in: space)),
                    size: space.size,
                    beyond: (above: Self.length(frame.minY - screen.minY), below: Self.length(screen.maxY - frame.maxY)))
            }
        }
        .readsScreen($screen)
        .onChange(of: account.isGameCenterAccount) { _, isGameCenter in
            // A guest now, or a 1.x player without Game Center: nothing drawn at the top left either.
            if !isGameCenter { topCorner?.report(nil, on: .profile) }
        }
    }

    /// A distance between two frames: none where either is not yet laid out, and so at infinity.
    private static func length(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(value, 0) : 0
    }
}

#if !os(macOS)
/// Game Center, at the Profile tab's top left, where the Play tab has its trophy and the Learn tab
/// its contents, which changing tabs turns it into (`TopCorner`): opens Game Center over the app, as
/// its access point does. Along the top, Game Center's bubbles (`GameCenterBubbles`); in glass on
/// an iPhone Duo, down the side or beside the tab bar, a game controller, a symbol in the accent
/// colour as the other tabs' buttons there are. Only for a Game Center player; a guest's profile
/// asks them to sign in.
private struct ProfileCornerButton: View {
    @EnvironmentObject private var gameCenter: GameCenterManager
    @Environment(\.topBarIsInGlass) private var isInGlass

    static let inGlassSymbol = "gamecontroller.fill"

    var body: some View {
        Button(action: gameCenter.showGameCenter) {
            if isInGlass {
                TopCornerIcon(tab: .profile, systemName: Self.inGlassSymbol)
            } else {
                TopCornerItem(tab: .profile, symbol: GameCenterBubbles.symbol) { isClear in
                    BarBubbles(isClear: isClear)
                }
            }
        }
        .crossPlatformHoverEffect()
        .accessibilityLabel(Text("Game Center"))
        .accessibilityIdentifier(A11y.Profile.gameCenter)
    }
}

/// The bubbles as the bar's button along the top: drawn clear, where the icon over the tabs stands
/// in their place (`TopCorner`), and the size of the other tabs' buttons there, so that the bubbles
/// stand where their icons stand (`TopCornerIcon`).
private struct BarBubbles: View {
    let isClear: Bool

    @Environment(\.topBarIconSize) private var barIconSize

    var body: some View {
        let pointSize = barIconSize ?? TopBarIcon.size
        GameCenterBubbles(pointSize: pointSize)
            .opacity(isClear ? 0 : 1)
            .sizedLike(TopCornerIcon.symbols)
            .font(.system(size: pointSize))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }
}
#endif
