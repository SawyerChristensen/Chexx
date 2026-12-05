import SwiftUI

/// The player's page, the Profile tab: their profile and achievements, a guest's too, with what
/// signing in to Game Center brings.
///
/// Two parts, on every screen: the profile, the player's picture, name, rating and flag (a guest's
/// figure and the card that asks them to sign in); and the achievements, their heading and bar
/// over the list, then the account's buttons. Only the list and what follows it scroll, under the
/// bar: however far down it goes, the profile and the heading stay where they are. The page is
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

    @EnvironmentObject private var account: Account
    @EnvironmentObject private var gameCenter: GameCenterManager

    @State private var gameCenterImage: PlatformImage?

    /// From the achievements' bar to where the list is cut off as it scrolls under it.
    private static let underBar: CGFloat = 4
    /// From there to the top of the list, while it is not scrolled.
    private static let listInset: CGFloat = 12
    /// Side by side, the room between the halves, besides the columns' own margins.
    private static let middleGap: CGFloat = 16

    var body: some View {
        Group {
            if let parting {
                halves(either: parting.band, isVertical: parting.isVertical)
            } else {
                VStack(spacing: 0) {
                    column(profile)
                        .padding(.vertical)
                    achievements
                        .padding(.top, 8) // 24 in all from the profile
                }
            }
        }
        // Folding, unfolding, turning and widening: from one arrangement to the next.
        .animation(.smooth, value: arrangement)
        .onAppear {
            gameCenter.loadGameCenterProfileImage { image in
                self.gameCenterImage = image

                // Share it to Firestore so opponents without a Google photo of their own
                // can still show something in the multiplayer game view's opponent row.
                if account.profileImageURL == nil,
                   let image = image,
                   let jpegData = image.platformJPEGData(compressionQuality: 0.5) {
                    account.setGameCenterPhoto(base64: jpegData.base64EncodedString())
                }
            }
        }
        .wideScreenTextBump()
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

    /// The profile before `band` and the achievements after it, the band clear between them. One
    /// layout for a band down the page and one across it, so that widening a Mac window, turning an
    /// iPad, folding a flat iPhone Duo or turning a partly open one from a book to a laptop keeps
    /// each half, and how far it is scrolled.
    private func halves(either band: CGRect, isVertical: Bool) -> some View {
        let layout = isVertical ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
        return layout {
            ScrollView {
                // Side by side, or held like a book, the profile's half runs from the top of the
                // screen to the bottom; held like a laptop, from the top to the fold.
                OpticalMiddle(
                    height: isVertical ? size.height : band.minY,
                    above: beyond.above,
                    below: isVertical ? beyond.below : 0
                ) {
                    column(profile)
                        .padding(.vertical)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(width: isVertical ? band.minX : nil, height: isVertical ? nil : band.minY)

            Color.clear
                .frame(width: isVertical ? band.width : nil, height: isVertical ? nil : band.height)

            achievements
                .padding(.top)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The top of the profile, a guest's or a signed-in player's: what stays in place.
    @ViewBuilder
    private var profile: some View {
        if account.isLoggedIn {
            ProfileDetails(gameCenterImage: gameCenterImage)
        } else {
            GuestProfile()
        }
    }

    /// The achievements' heading and bar, which stay; under them the achievements, then the
    /// account's buttons or a guest's way back to a 1.x account, which scroll.
    private var achievements: some View {
        VStack(spacing: 0) {
            column(AchievementHeading())
                .padding(.bottom, Self.underBar)
            ScrollView {
                column(VStack(spacing: 24) {
                    AchievementList()
                    if account.isLoggedIn {
                        ProfileAccountButtons()
                    } else {
                        ReturningSignIn()
                    }
                })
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
/// as the Play tab places its logo in its half (`MenuLayout`): 45% of the spare height above it and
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
