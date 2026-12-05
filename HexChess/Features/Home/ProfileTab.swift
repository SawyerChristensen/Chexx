import HexChessUI
import SwiftUI

/// The Profile tab: the player's profile and achievements, a guest's as well as a signed-in
/// player's. The profile stays in place and the achievements scroll on their own: under it where
/// the space stands upright, no wider than reads well on an iPad or a Mac; beside it where the
/// space is wide, and either side of the fold on a partly folded iPhone Duo, in the same
/// arrangements as the Play tab's (`MenuArrangement`, `ProfileView`). The leaderboard opens
/// from the main menu (`MenuCornerButton`). No title in the top bar, as on the other tabs: the tab
/// bar names it, and the player's name heads the page.
struct ProfileTab: View {
    /// The whole screen, bars and all, in global coordinates: what a folded half is measured
    /// against, as on the Play tab.
    @State private var screen = CGRect.zero

    var body: some View {
        VStack(spacing: 0) {
            HomeTopBar()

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
    }

    /// A distance between two frames: none where either is not yet laid out, and so at infinity.
    private static func length(_ value: CGFloat) -> CGFloat {
        value.isFinite ? max(value, 0) : 0
    }
}
