import Observation
import HexChessUI
import SwiftUI

/// What stands at the top left of the tabs, which changing tabs turns from one into the next where
/// it stands: the leaderboard's trophy (or a submenu's way back), the puzzle streak, the table of
/// contents and a Game Center player's Game Center bubbles. One symbol replaces the other (Magic
/// Replace, where the two share a part); into the streak, the trophy or the contents turns into its
/// flame, and the badge grows around the flame with the count beside it, and back out of it they
/// shrink into the button's icon. Into Game Center's bubbles, which are no symbol, the icon shrinks
/// away into a blur as the bubbles come in from the back (`GameCenterBubbles`), and back out of them
/// it grows again once they have gone.
///
/// Each tab has a navigation bar of its own, and the system redraws a tab's bar only once the tab
/// is on screen again, so anything in either bar would come up as it was left before it could turn.
/// It is drawn instead over the tabs, one view for all of them (`TopCornerOverlay`), where the
/// tab's own is; that stays in its bar, drawn clear, to press and for VoiceOver (`TopCornerItem`).
/// Into a tab without one (a guest's Profile) the icon fades out, and in again coming back.
///
/// Only along the top (iPhone, iPad). In glass, down the side of an iPhone Duo or beside its tab
/// bar, and in the Mac window's toolbar, the system draws each button's icon, and they change with
/// the tabs; there the streak stands over the puzzle's heading, or fades in at the top on its own.
///
/// `HomeView` keeps one, hands it down (`topCorner`), draws the icon and says which tab is shown.
@Observable
final class TopCorner {
    /// A tab's icon at the top left.
    struct Icon: Equatable {
        var symbol: String
        /// Its middle, in global coordinates.
        var center: CGPoint
        /// A button's icon's size where the bar sets one (`topBarIconSize`).
        var size: CGFloat?
        /// The puzzle streak, drawn as its badge around the flame (`symbol`): nil for a button's
        /// bare icon.
        var streak: Streak?
    }

    /// The puzzle streak as `StreakBadge` shows it.
    struct Streak: Equatable {
        /// Days in a row.
        var count: Int
        /// Today's puzzle is solved.
        var isLit: Bool
    }

    private(set) var selected = HomeTab.play
    private var icons: [HomeTab: Icon] = [:]
    /// The tab left keeps its icon up a moment for a tab shown the first time, whose own may not be
    /// drawn yet (Learn's, or the streak while the day's puzzle loads), to turn into rather than fade.
    private var held: Icon?
    @ObservationIgnored private var visited: Set<HomeTab> = [.play]
    @ObservationIgnored private var holding: Task<Void, Never>?

    /// The icon to draw: the tab's shown, nil for none.
    var icon: Icon? {
        icons[selected] ?? held
    }

    func record(_ icon: Icon?, on tab: HomeTab) {
        guard icons[tab] != icon else { return }
        icons[tab] = icon
        if tab == selected, icon != nil { held = nil }
    }

    /// The player has gone to `tab`: told as the tab view's selection changes.
    func show(_ tab: HomeTab) {
        guard tab != selected else { return }
        let left = icon
        selected = tab
        holding?.cancel()
        held = nil
        guard !visited.contains(tab), icons[tab] == nil, let left else {
            visited.insert(tab)
            return
        }
        visited.insert(tab)
        held = left
        holding = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            held = nil
        }
    }
}

extension EnvironmentValues {
    /// The icon at the top left of the tabs (`TopCorner`); nil outside `HomeView`.
    @Entry var topCorner: TopCorner? = nil
}

/// The icon of a tab's button at the top left (`TopBarIcon`). Along the top it is clear, and the
/// icon is drawn over the tabs in its place (`TopCorner`); in glass, as the system draws it, in the
/// accent colour on an iPhone Duo, as the settings' gear beside it and the tab bar's chosen tab are.
///
/// Every such button is as wide and as tall as the largest of their icons (`symbols`), so that
/// each icon has the same middle: one turns into the next where it stands, the trophy into the way
/// back and changing tabs alike. The bar holds an item by its outer edge, and an icon a few points
/// wider than the last would stand half that to the side. Profile's Game Center bubbles, which are
/// no symbol, take the same room (`BarBubbles`).
///
/// Along the top the clear icon changes at once, without a Replace of its own: the icon over the
/// tabs is the one seen turning. Its own Replace held the Play tab's page turn open until it ended
/// (`withAnimation`'s completion waits for it), and as the way back turned into the trophy a phone
/// showed it, for one frame as it ended, half the bar's edge padding to the right of the one over
/// the tabs (an iPhone 17, December 2026; never the simulator).
struct TopCornerIcon: View {
    let tab: HomeTab
    let systemName: String

    @Environment(\.topBarIsInGlass) private var isInGlass
    @Environment(\.appTheme) private var theme

    /// Every icon of a button at the top left, on any tab. One added there goes here too.
    static let symbols = [MenuCornerButton.backSymbol, LeaderboardView.symbol, LearnTab.contentsSymbol]

    var body: some View {
        TopCornerItem(tab: tab, symbol: systemName) { isClear in
            TopBarIcon(systemName: systemName, sizedFor: Self.symbols)
                .foregroundStyle(style(isClear: isClear))
                .contentTransition(isClear ? .identity : .symbolEffect(.replace))
        }
    }

    /// Clear where the icon over the tabs stands in its place. In glass on an iPhone Duo, the
    /// accent; elsewhere the colour around it: the accent along the top, and in the Mac window's
    /// toolbar the toolbar's own.
    private func style(isClear: Bool) -> AnyShapeStyle {
        if isClear { return AnyShapeStyle(Color.clear) }
        #if os(macOS)
        return AnyShapeStyle(.foreground)
        #else
        return isInGlass ? AnyShapeStyle(theme.accent) : AnyShapeStyle(.foreground)
        #endif
    }
}

/// Whatever a tab has in its bar at the top left (`TopCornerIcon`, the puzzle streak's
/// `TopCornerStreak`): along the top, `content` is drawn clear and says where it is, and the icon
/// over the tabs is drawn there in its place (`TopCorner`); in glass, it is drawn as it is.
struct TopCornerItem<Content: View>: View {
    let tab: HomeTab
    let symbol: String
    var streak: TopCorner.Streak?
    /// `content` is a button's label, which the bar draws in the middle of the button's whole item,
    /// the padding `topBarEdge` puts beside it included, rather than where it is laid out. Anything
    /// else it draws as laid out.
    var isButtonLabel = true
    /// The view in the bar, told whether to draw itself clear.
    @ViewBuilder let content: (_ isClear: Bool) -> Content

    @Environment(\.topCorner) private var corner
    @Environment(\.topBarIsInGlass) private var isInGlass
    @Environment(\.topBarIconSize) private var iconSize
    @Environment(\.topBarEdgePadding) private var edgePadding
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var frame: CGRect?

    var body: some View {
        content(isDrawnOver)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { newFrame in
                // The bar also lays its items out away from the screen, to size them.
                guard newFrame.minX >= 0, newFrame.minY >= 0 else { return }
                frame = newFrame
                record()
            }
            .onChange(of: symbol, initial: true) { record() }
            .onChange(of: streak) { record() }
            .onChange(of: isInGlass) { record() }
            .onChange(of: iconSize) { record() }
    }

    private var isDrawnOver: Bool {
        corner != nil && !isInGlass
    }

    private func record() {
        guard let corner else { return }
        guard isDrawnOver, let frame else {
            corner.record(nil, on: tab)
            return
        }
        corner.record(
            TopCorner.Icon(symbol: symbol, center: drawnCenter(of: frame), size: iconSize, streak: streak), on: tab)
    }

    /// Where the bar draws the item: a button's label in the middle of its whole item
    /// (`isButtonLabel`).
    private func drawnCenter(of frame: CGRect) -> CGPoint {
        guard isButtonLabel else { return CGPoint(x: frame.midX, y: frame.midY) }
        let towardsLeading = layoutDirection == .rightToLeft ? 1.0 : -1.0
        return CGPoint(x: frame.midX + towardsLeading * edgePadding / 2, y: frame.midY)
    }
}

/// The icon at the top left of the tab shown (`TopCorner`), drawn over the tabs, where the tab's
/// own is. Takes no presses: the button under it does.
struct TopCornerOverlay: View {
    let corner: TopCorner

    /// Where the last icon stood, for one fading out into a tab without one.
    @State private var lastCenter: CGPoint?
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { space in
            let origin = space.frame(in: .global).origin
            if let center = corner.icon?.center ?? lastCenter {
                ZStack {
                    if let icon = corner.icon {
                        TopCornerSymbol(icon: icon)
                            .transition(.opacity)
                    }
                }
                // The icon itself goes the language's way: the way back points right in Arabic.
                .environment(\.layoutDirection, layoutDirection)
                .position(x: center.x - origin.x, y: center.y - origin.y)
            }
        }
        // `center` is on the screen, measured from its left in every language. Placed right to
        // left, it was mirrored: the way back stood on the settings' gear.
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
        .animation(.smooth(duration: 0.35), value: corner.icon)
        .onChange(of: corner.icon?.center) { _, center in
            if let center { lastCenter = center }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A top-left icon as the bar draws it: a button's bare icon (`TopBarItem`, `TopBarIcon`), its
/// size, in the accent colour; the streak's badge (`StreakBadge`), the flame in the icon's place; or
/// Game Center's bubbles. One view for all, so that the one turns into the other: the symbol is
/// replaced, the badge's capsule and count grow out of the icon or back into it, and the symbol goes
/// for the bubbles and comes back after them.
private struct TopCornerSymbol: View {
    let icon: TopCorner.Icon

    @AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false
    @Environment(\.appTheme) private var theme
    /// Counts the days the streak has grown while it was shown, for its flame to bounce.
    @State private var bounces = 0
    /// The last SF Symbol shown, which goes as Game Center's bubbles come.
    @State private var lastSymbol = LeaderboardView.symbol

    var body: some View {
        ZStack {
            symbolOrStreak
                // Away as the bubbles come in, as a replaced symbol goes; back once they have gone.
                .scaleEffect(isBubbles && !lowMotionEnabled ? 0.4 : 1)
                .blur(radius: isBubbles && !lowMotionEnabled ? 6 : 0)
                .opacity(isBubbles ? 0 : 1)
                .animation(
                    isBubbles ? .easeIn(duration: 0.15) : .spring(duration: 0.4, bounce: 0.3).delay(0.2),
                    value: isBubbles)
            GameCenterBubbles(pointSize: icon.size ?? TopBarIcon.size, isShown: isBubbles)
        }
        .onChange(of: icon.symbol, initial: true) {
            if !isBubbles { lastSymbol = icon.symbol }
        }
    }

    private var symbolOrStreak: some View {
        HStack(spacing: streak == nil ? 0 : StreakBadge.spacing) {
            Image(systemName: isBubbles ? lastSymbol : icon.symbol)
                .font(streak == nil ? .system(size: icon.size ?? TopBarIcon.size) : StreakBadge.font)
                // As a toolbar draws its items' symbols, the streak's flame too.
                .imageScale(.large)
                .foregroundStyle(streak == nil ? theme.accent : StreakBadge.flameColor)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: bounces)
            if let streak {
                StreakBadge.number(streak.count)
                    .foregroundStyle(Color.primary)
                    // Out quickly, before the badge has shrunk onto it, as the icon coming in is
                    // wider than the flame.
                    .transition(.asymmetric(
                        insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.1))))
            }
        }
        .padding(.horizontal, streak == nil ? 0 : StreakBadge.sidePadding)
        .frame(height: streak == nil ? nil : StreakBadge.height)
        .background(streak.map { StreakBadge.tint(isLit: $0.isLit) } ?? .clear, in: Capsule())
        .onChange(of: streak) { old, new in
            // A day more, on the Puzzles tab; not the streak coming in from another tab's icon.
            if let old, let new, new.count != old.count, !lowMotionEnabled { bounces += 1 }
        }
    }

    private var streak: TopCorner.Streak? {
        icon.streak
    }

    private var isBubbles: Bool {
        icon.symbol == GameCenterBubbles.symbol
    }
}
