import HexChessFormats
import HexChessUI
import SwiftUI

/// The Profile tab: the player's profile and achievements, a guest's as well as a signed-in
/// player's. The profile stays in place and the achievements scroll on their own: under it where
/// the space stands upright, no wider than reads well on an iPad or a Mac; beside it where the
/// space is wide, and either side of the fold on a partly folded iPhone Duo, in the same
/// arrangements as the Play tab's (`MenuArrangement`, `ProfileView`). The player's past games take
/// the achievements' place there and give it back (`ProfileListSwitch`). The leaderboard opens
/// from the main menu (`MenuCornerButton`). No title in the top bar, as on the other tabs: the tab
/// bar names it, and the player's name heads the page. At its top left, where the Play tab has its
/// trophy, a Game Center player has Game Center (`ProfileCornerButton`).
///
/// A past game (`GameReviewPage`) is shown in the profile's place, as the Play tab shows its games:
/// the tab bar and the gear stay, and the button at the top left is the way back. The profile stays
/// under it, unseen, so that going back finds the list scrolled as it was.
struct ProfileTab: View {
    @EnvironmentObject private var account: Account
    @Environment(\.topCorner) private var topCorner

    /// The whole screen, bars and all, in global coordinates: what a folded half is measured
    /// against, as on the Play tab.
    @State private var screen = CGRect.zero
    /// The past game being looked at.
    @State private var review: GameReview?

    /// How long a page takes to give way to the next, as on the Play tab.
    private static let turn = Animation.snappy(duration: 0.3)

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                profile
                    .isShown(review == nil)
                if let review {
                    GameReviewPage(review: review)
                        .transition(.opacity)
                }
            }
        }
        .readsScreen($screen)
        // On a guest's profile, or a 1.x player's without Game Center, nothing is drawn at the top
        // left either.
        .onChange(of: hasCornerButton, initial: true) { _, hasButton in
            topCorner?.leavesEmpty(.profile, !hasButton)
        }
    }

    private var profile: some View {
        GeometryReader { space in
            let frame = space.frame(in: .global)
            // The page fills the space from its corner, so a fold it is given lines up with
            // the screen's.
            ProfileView(
                arrangement: MenuArrangement(size: space.size, fold: MenuFold.band(in: space)),
                size: space.size,
                beyond: (above: Self.length(frame.minY - screen.minY), below: Self.length(screen.maxY - frame.maxY)),
                openGame: open)
        }
    }

    private func open(_ game: GameRecord) {
        guard review == nil, let opened = GameReview(game) else { return }
        withAnimation(Self.turn) { review = opened }
    }

    /// From a past game to the profile; nil on the profile itself.
    private var back: (() -> Void)? {
        guard review != nil else { return nil }
        return { withAnimation(Self.turn) { review = nil } }
    }

    // MARK: - Top bar

    /// A button stands at the top left: the way back, or a Game Center player's Game Center. On the
    /// Mac the way back alone: its Game Center is under the achievements.
    private var hasCornerButton: Bool {
        #if os(macOS)
        back != nil
        #else
        back != nil || account.isGameCenterAccount
        #endif
    }

    @ViewBuilder
    private var topBar: some View {
        if hasCornerButton {
            HomeTopBar(leadingButtons: { ProfileCornerButton(back: back) })
        } else {
            HomeTopBar()
        }
    }

    /// A distance between two frames: none where either is not yet laid out, and so at infinity.
    private static func length(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(value, 0) : 0
    }
}

extension View {
    /// Kept as it is, scrolled where it was, but neither seen, pressed nor read out while a past
    /// game is in its place.
    fileprivate func isShown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}

/// The Profile tab's button at the top left, where the Play tab has its trophy and the Learn tab
/// its contents, which changing tabs turns it into (`TopCorner`). One button that changes, as the
/// Play tab's does (`MenuCornerButton`).
///
/// On the profile, for a Game Center player, it opens Game Center over the app, as its access point
/// does. Along the top, Game Center's bubbles (`GameCenterBubbles`); in glass on an iPhone Duo, down
/// the side or beside the tab bar, a game controller, a symbol in the accent colour as the other
/// tabs' buttons there are. Only for a Game Center player; a guest's profile asks them to sign in.
///
/// In one of the player's past games it is the way back, everyone's, and in the Mac window's toolbar
/// too.
private struct ProfileCornerButton: View {
    /// To the profile; nil on the profile itself.
    let back: (() -> Void)?

    @EnvironmentObject private var gameCenter: GameCenterManager
    @Environment(\.topBarIsInGlass) private var isInGlass

    static let inGlassSymbol = "gamecontroller.fill"

    var body: some View {
        Button(action: back ?? gameCenter.showGameCenter) {
            if back != nil || isInGlass {
                TopCornerIcon(
                    tab: .profile, systemName: back != nil ? MenuCornerButton.backSymbol : Self.inGlassSymbol)
            } else {
                TopCornerItem(tab: .profile, symbol: GameCenterBubbles.symbol) { isClear in
                    BarBubbles(isClear: isClear)
                }
            }
        }
        .crossPlatformHoverEffect()
        .keyboardShortcut(back != nil ? .cancelAction : nil)
        .accessibilityLabel(back != nil ? Text("Back") : Text("Game Center"))
        .accessibilityIdentifier(back != nil ? A11y.Profile.back : A11y.Profile.gameCenter)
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
