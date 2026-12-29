import HexChessFormats
import SwiftUI

/// The player's page, the Profile tab: their profile and achievements, a guest's too, with what
/// signing in to Game Center brings.
///
/// Two parts, on every screen: the profile, the player's picture, name, rating and flag (a guest's
/// figure and the card that asks them to sign in); and the achievements, their heading and bar over
/// the list, then the account's buttons. A switch at the foot of the profile puts the player's past
/// games in the achievements' place, and them back in the games' (`ProfileListSwitch`). Only the
/// list and what follows it scroll, under the bar: however far down it goes, the profile and the
/// heading stay where they are. The page is
/// arranged as the Play tab is (`MenuArrangement`): where the space stands upright the profile is
/// over the achievements; where it is wide (an iPad on its side, a wide Mac window) the two are
/// side by side, either side of the middle; and on a partly folded iPhone Duo either side of the
/// fold. Parted, the profile is in the half before, the left or (held like a laptop) the top, at
/// the half's optical middle as the Play tab's logo is (`OpticalMiddle`), and the achievements in
/// the half after it. There the profile's half scrolls too, should it not fit.
struct ProfileView: View {
    /// Over, beside or either side of a fold, for the page's space and where its screen folds.
    let arrangement: MenuArrangement
    /// The page's space, which it fills from its top leading corner.
    let size: CGSize
    /// How far the screen goes on above and below the space: the bars, and the status bar where it
    /// is on top.
    let beyond: (above: CGFloat, below: CGFloat)
    /// Opens one of the player's past games, over the page (`ProfileTab`).
    let openGame: (GameRecord) -> Void

    @EnvironmentObject private var account: Account
    @EnvironmentObject private var gameCenter: GameCenterManager

    @State private var gameCenterImage: PlatformImage?
    /// The achievements each time the app is opened (Sawyer, December 2026): kept nowhere.
    @State private var list = ProfileList.achievements

    /// From the achievements' bar to where the list is cut off as it scrolls under it.
    private static let underBar: CGFloat = 4
    /// From there to the top of the list, while it is not scrolled.
    private static let listInset: CGFloat = 12
    /// Side by side, the room between the halves, besides the columns' own margins.
    private static let middleGap: CGFloat = 16

    var body: some View {
        halves
        // Folding, unfolding, turning and widening: from one arrangement to the next.
        .animation(.smooth, value: arrangement)
        .onAppear {
            // Shown here only: the server has it from `AppComposition`, which puts it up at launch.
            gameCenter.loadGameCenterProfileImage { image in
                self.gameCenterImage = image
            }
        }
        .wideScreenTextBump()
        // For either sign-in button: a guest's card, and the one under the achievements.
        .alert("Sign In to Game Center", isPresented: $gameCenter.showsSignInHelp) {
            Button("OK", role: .cancel) {}
        } message: {
            #if os(macOS)
            Text("Open System Settings, click Game Center, and sign in with your Apple Account.")
            #else
            Text("Open Settings, tap Game Center, and sign in with your Apple Account.")
            #endif
        }
    }

    /// Where the page parts in two, if it does: the band to keep clear between the halves, in the
    /// page's space, and whether it runs down the page. Wide, a narrow band down the middle; folded,
    /// the fold's band. Nil where the space stands upright.
    private var parting: (band: CGRect, isVertical: Bool)? {
        switch arrangement {
        case .stacked:
            nil
        case .sideBySide:
            (CGRect(x: (size.width - Self.middleGap) / 2, y: 0, width: Self.middleGap, height: size.height),
             true)
        case .folded(let fold):
            (fold.band, fold.isVertical)
        }
    }

    /// The profile before the parting's band and the achievements after it, the band clear between
    /// them; upright, with no parting, the profile over the achievements, as tall as it is. The
    /// same views in every arrangement, in a stack down the page or across it, so that widening a
    /// Mac window, turning an iPad, folding a flat iPhone Duo or turning a partly open one from a
    /// book to a laptop glides each half to its new place and keeps how far it is scrolled.
    private var halves: some View {
        let band = parting?.band
        let isVertical = parting?.isVertical ?? false
        let layout = isVertical ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        return layout {
            ScrollView {
                // Side by side, or held like a book, the profile's half runs from the top of the
                // screen to the bottom; held like a laptop, from the top to the fold. Upright it
                // is the profile's own height, from the top.
                OpticalMiddle(
                    height: isVertical ? size.height : band?.minY ?? 0,
                    above: band == nil ? 0 : beyond.above,
                    below: isVertical ? beyond.below : 0
                ) {
                    column(profile)
                        .padding(.top)
                        .padding(.bottom, band == nil ? 4 : 16)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .softTopEdge()
            #if os(macOS)
            // No scroll bar on the Mac, whose window is always tall enough for the profile: the
            // half is exactly as tall as what it holds, and as the window is resized or the halves
            // glide, the two differ for a moment, which flashed a mouse's scroll bar in and out.
            .scrollIndicators(.never)
            #endif
            // Upright, as tall as the profile, which has no need to scroll.
            .fixedSize(horizontal: false, vertical: band == nil)
            .frame(width: isVertical ? band?.minX : nil, height: isVertical ? nil : band?.minY)

            Color.clear
                .frame(width: isVertical ? band?.width : nil, height: isVertical ? nil : band?.height ?? 0)

            ZStack {
                switch list {
                case .achievements: achievements.transition(.opacity)
                case .games: pastGames.transition(.opacity)
                }
            }
            .padding(.top, band == nil ? 8 : 16) // upright, 12 in all from the profile
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The top of the profile, a guest's or a signed-in player's: what stays in place.
    @ViewBuilder
    private var profile: some View {
        if account.isLoggedIn {
            ProfileDetails(gameCenterImage: gameCenterImage, list: $list)
        } else {
            GuestProfile(list: $list)
        }
    }

    /// The achievements' heading and bar, which stay; under them the achievements, then the
    /// account's buttons or a guest's way back to a 1.x account, which scroll.
    private var achievements: some View {
        scrolling(under: AchievementHeading()) {
            VStack(spacing: account.isLoggedIn ? AchievementList.buttonSpacing : 24) {
                AchievementList()
                if account.isLoggedIn {
                    ProfileAccountButtons()
                } else {
                    ReturningSignIn()
                }
            }
        }
    }

    private var pastGames: some View {
        scrolling(under: GameHistoryHeading()) {
            GameHistoryList(open: openGame)
        }
    }

    /// A heading that stays, and under it what scrolls.
    private func scrolling(under heading: some View, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) {
            column(heading)
                .padding(.bottom, Self.underBar)
            ScrollView {
                column(content())
                    .padding(.top, Self.listInset)
                    .padding(.bottom)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    /// A column of the page: no wider than reads well, in the middle of the width it is given.
    private func column(_ content: some View) -> some View {
        content
            .padding(.horizontal)
            .frame(maxWidth: 600)
            .frame(maxWidth: .infinity)
    }
}

/// The profile in its half of a wide or partly folded screen, at the half's optical middle, placed
/// much as the Play tab places its logo in its half (`MenuLayout`): 45% of the spare height above it and
/// 55% below, with the half running on to the screen's edge where it runs to a bar, though nothing
/// goes under the bar; but at least a third of the spare height either side, so as not to be
/// pressed against a bar. From the top, for the half to scroll, where the profile does not fit.
/// Side by side and held like a book too, where the logo is at half: Sawyer chose 45% for the
/// profile there.
private nonisolated struct OpticalMiddle: Layout {
    /// The half's height, under the bars.
    let height: CGFloat
    /// How far the screen goes on above the half and below it: the bars, where the half runs to
    /// them; none at the fold.
    let above: CGFloat
    let below: CGFloat

    /// How much of the spare height goes above the profile, the rest below.
    private static let spareAbove: CGFloat = 0.45

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let part = subviews.first?.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) ?? .zero
        return CGSize(width: proposal.width ?? part.width, height: max(height, part.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let profile = subviews.first else { return }
        let part = profile.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
        let spare = max(bounds.height - part.height, 0)
        let middle = (above + bounds.height + below - part.height) * Self.spareAbove - above
        let gap = min(max(middle, spare / 3), spare * 2 / 3)
        profile.place(
            at: CGPoint(x: bounds.midX, y: bounds.minY + gap), anchor: .top,
            proposal: ProposedViewSize(width: bounds.width, height: part.height))
    }
}

/// The text fields on the profile page.
enum ProfileField: Hashable {
    case displayName
}
