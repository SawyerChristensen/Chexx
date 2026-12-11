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
/// the tabs; there the streak stands over the puzzle's heading (`PuzzlesTab`).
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

    /// How one symbol at the top left turns into the next: Replace, a little quicker than the
    /// system's own, as is everything else there (Sawyer, December 2026).
    static let replace = ContentTransition.symbolEffect(.replace, options: .speed(1.25))

    /// The icon to draw: the shown tab's, nil for none.
    private(set) var icon: Icon?
    /// Where the icon stands, or last stood, for one fading out into a tab without one.
    private(set) var center: CGPoint?
    /// The last SF Symbol drawn, which goes as Game Center's bubbles come and comes back after them.
    private(set) var lastSymbol = LeaderboardView.symbol
    /// The icon over the tabs has been drawn. Until then the shown tab's item draws itself in its
    /// bar (`TopCornerItem`), as the gear does: the corner hears where it is only once the bar has
    /// laid it out, after the first frame, and at launch the trophy came after everything else,
    /// fading in (Sawyer, December 2026). It takes the item's place at once, in the same update.
    private(set) var isDrawn = false

    @ObservationIgnored private var selected = HomeTab.play
    @ObservationIgnored private var icons: [HomeTab: Icon] = [:]
    /// The tab left keeps its icon up a moment for a tab shown the first time, whose own may not be
    /// drawn yet (Learn's, or the streak while the day's puzzle loads), to turn into rather than fade.
    @ObservationIgnored private var held: Icon?
    @ObservationIgnored private var visited: Set<HomeTab> = [.play]
    @ObservationIgnored private var holding: Task<Void, Never>?
    /// What the tabs have told since their icons were last taken (`report`).
    @ObservationIgnored private var reports: [HomeTab: Icon?] = [:]
    @ObservationIgnored private var isTakingReports = false

    /// Tabs that have nothing at the top left, whatever their bar reports (`leavesEmpty`).
    @ObservationIgnored private var empty: Set<HomeTab> = []

    /// A tab's icon, or none: told by the bar's item each time the bar lays it out with another
    /// (`TopCornerItem`), and by a tab whose item has left its bar. Taken once the update it is told
    /// in is done, since the item is laid out in the middle of one, where what the views are drawn
    /// from must not change; of all told meanwhile, the last for each tab, however many changes a
    /// frame brings.
    func report(_ icon: Icon?, on tab: HomeTab) {
        reports.updateValue(icon, forKey: tab)
        guard !isTakingReports else { return }
        isTakingReports = true
        Task { takeReports() }
    }

    /// Says that `tab` has nothing at the top left, or has again what its bar reports. Unlike a
    /// report of none, it stands until it is taken back: the Puzzles tab, opened before it had heard
    /// it was on an iPhone Duo, laid its streak out in a top bar, the bar reported it after the
    /// tab's report of none, and the streak stood at the top left as well as over the heading
    /// (December 2026).
    func leavesEmpty(_ tab: HomeTab, _ isEmpty: Bool) {
        guard isEmpty != empty.contains(tab) else { return }
        if isEmpty { empty.insert(tab) } else { empty.remove(tab) }
        update()
    }

    /// The player has gone to `tab`: told as the tab view's selection changes.
    func show(_ tab: HomeTab) {
        guard tab != selected else { return }
        let left = icon
        selected = tab
        holding?.cancel()
        held = nil
        if !visited.contains(tab), icons[tab] == nil, let left {
            held = left
            holding = Task {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                held = nil
                update()
            }
        }
        visited.insert(tab)
        update()
    }

    private func takeReports() {
        isTakingReports = false
        for (tab, icon) in reports where icons[tab] != icon {
            icons[tab] = icon
            if tab == selected, icon != nil { held = nil }
        }
        reports = [:]
        update()
    }

    /// What the overlay draws, after anything it is drawn from has changed.
    private func update() {
        let next = empty.contains(selected) ? nil : icons[selected] ?? held
        guard next != icon else { return }
        guard let next, !isDrawn else { return draw(next) }
        // The first, in the bar's item's place, which goes clear as it comes: at once, not faded in.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            isDrawn = true
            draw(next)
        }
    }

    private func draw(_ next: Icon?) {
        icon = next
        guard let next else { return }
        center = next.center
        if next.symbol != GameCenterBubbles.symbol { lastSymbol = next.symbol }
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

    @Environment(\.appTheme) private var theme

    /// Every icon of a button at the top left, on any tab. One added there goes here too.
    static let symbols = [MenuCornerButton.backSymbol, LeaderboardView.symbol, LearnTab.contentsSymbol]

    var body: some View {
        TopCornerItem(tab: tab, symbol: systemName) { isClear in
            TopBarIcon(systemName: systemName, sizedFor: Self.symbols)
                .foregroundStyle(style(isClear: isClear))
                .contentTransition(isClear ? .identity : TopCorner.replace)
        }
    }

    /// Clear where the icon over the tabs stands in its place. On iPhone and iPad otherwise the
    /// accent, as that icon is: in glass on an iPhone Duo, and along the top until that icon is
    /// first drawn (`TopCorner.isDrawn`), where `.foreground` was black. In the Mac window's
    /// toolbar, the toolbar's own colour.
    private func style(isClear: Bool) -> AnyShapeStyle {
        if isClear { return AnyShapeStyle(Color.clear) }
        #if os(macOS)
        return AnyShapeStyle(.foreground)
        #else
        return AnyShapeStyle(theme.accent)
        #endif
    }
}

/// Whatever a tab has in its bar at the top left (`TopCornerIcon`, the puzzle streak's
/// `TopCornerStreak`): along the top, `content` says where it is, and is drawn clear once the icon
/// over the tabs is drawn there in its place (`TopCorner`); in glass, it is drawn as it is.
///
/// The item tells the corner its icon each time the bar lays it out with another, from the layout
/// itself (`TopCornerReport`), and the corner takes the last it was told once the update is done.
/// Not from `onChange(of: symbol)` or `onGeometryChange`: SwiftUI runs their actions at most once a
/// frame and drops any later change in that frame. Going back just as a page turn ended, the Play
/// tab's corner went from the way back to the trophy, back, and to the trophy again within one
/// frame; the last was dropped, and the main menu kept the chevron (and Single Player the trophy)
/// while the clear button under it was right (December 2026).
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

    var body: some View {
        content(isDrawnOver)
            .offset(x: offsetUntilDrawnOver)
            .background { report }
    }

    /// Along the top, until the icon over the tabs is first drawn, a button's label is drawn where
    /// that icon will stand (`drawnCenter`), so nothing moves as it takes over: the bar draws it as
    /// laid out, half `edgePadding` further in (iPhone and iPad simulators, December 2026, and once
    /// a phone, `TopCornerIcon`). Towards the leading side, which `offset` turns with the language.
    private var offsetUntilDrawnOver: CGFloat {
        guard let corner, !isInGlass, !corner.isDrawn, isButtonLabel else { return 0 }
        return -edgePadding / 2
    }

    @ViewBuilder
    private var report: some View {
        if let corner {
            if isInGlass {
                // The system draws the icon: nothing over the tabs.
                TopCornerReport(corner: corner, tab: tab, icon: nil)
            } else {
                GeometryReader { space in
                    let frame = space.frame(in: .global)
                    // The bar also lays its items out away from the screen, to size them, and,
                    // while the device is busy, at no size at the screen's corner after it has
                    // placed them: told last, that put the way back at the top left of the
                    // screen, a sliver of it showing (in Hebrew, December 2026).
                    if frame.minX >= 0, frame.minY >= 0, !frame.isEmpty {
                        TopCornerReport(corner: corner, tab: tab, icon: icon(at: frame))
                    }
                }
            }
        }
    }

    /// Clear once the icon over the tabs is drawn; until then, the first frames at launch, the item
    /// draws itself (`TopCorner.isDrawn`), where that icon will stand (`offsetUntilDrawnOver`).
    private var isDrawnOver: Bool {
        guard let corner, !isInGlass else { return false }
        return corner.isDrawn
    }

    private func icon(at frame: CGRect) -> TopCorner.Icon {
        TopCorner.Icon(symbol: symbol, center: drawnCenter(of: frame), size: iconSize, streak: streak)
    }

    /// Where the bar draws the item: a button's label in the middle of its whole item
    /// (`isButtonLabel`).
    private func drawnCenter(of frame: CGRect) -> CGPoint {
        guard isButtonLabel else { return CGPoint(x: frame.midX, y: frame.midY) }
        let towardsLeading = layoutDirection == .rightToLeft ? 1.0 : -1.0
        return CGPoint(x: frame.midX + towardsLeading * edgePadding / 2, y: frame.midY)
    }
}

/// Tells the corner a bar's item's icon (`TopCornerItem`), each time the item is laid out with
/// another. From its body, which runs for every change, with the item as it is laid out: an
/// action (`onChange`, `onGeometryChange`) may be dropped. The corner takes it once the update is
/// done (`TopCorner.report`), so nothing that is drawn changes in the middle of one.
private struct TopCornerReport: View {
    let corner: TopCorner
    let tab: HomeTab
    let icon: TopCorner.Icon?

    var body: some View {
        let _ = corner.report(icon, on: tab)
        Color.clear
    }
}

/// The icon at the top left of the tab shown (`TopCorner`), drawn over the tabs, where the tab's
/// own is. Takes no presses: the button under it does.
struct TopCornerOverlay: View {
    let corner: TopCorner

    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        GeometryReader { space in
            let origin = space.frame(in: .global).origin
            if let center = corner.center {
                ZStack {
                    if let icon = corner.icon {
                        TopCornerSymbol(icon: icon, lastSymbol: corner.lastSymbol)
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
        .animation(.smooth(duration: 0.28), value: corner.icon)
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
    /// The last SF Symbol shown, which goes as Game Center's bubbles come (`TopCorner.lastSymbol`).
    let lastSymbol: String

    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool
    @Environment(\.appTheme) private var theme
    /// Counts the days the streak has grown while it was shown, for its flame to bounce.
    @State private var bounces = 0

    var body: some View {
        ZStack {
            symbolOrStreak
                // Away as the bubbles come in, as a replaced symbol goes; back once they have gone.
                .scaleEffect(isBubbles && !lowMotionEnabled ? 0.4 : 1)
                .blur(radius: isBubbles && !lowMotionEnabled ? 6 : 0)
                .opacity(isBubbles ? 0 : 1)
                .animation(
                    isBubbles ? .easeIn(duration: 0.12) : .spring(duration: 0.32, bounce: 0.3).delay(0.16),
                    value: isBubbles)
            GameCenterBubbles(pointSize: icon.size ?? TopBarIcon.size, isShown: isBubbles)
        }
    }

    private var symbolOrStreak: some View {
        HStack(spacing: streak == nil ? 0 : StreakBadge.spacing) {
            Image(systemName: isBubbles ? lastSymbol : icon.symbol)
                .font(streak == nil ? .system(size: icon.size ?? TopBarIcon.size) : StreakBadge.font)
                // As a toolbar draws its items' symbols, the streak's flame too.
                .imageScale(.large)
                .foregroundStyle(streak == nil ? theme.accent : StreakBadge.flameColor)
                .contentTransition(TopCorner.replace)
                .symbolEffect(.bounce, value: bounces)
            if let streak {
                StreakBadge.number(streak.count)
                    .foregroundStyle(Color.primary)
                    // Out quickly, before the badge has shrunk onto it, as the icon coming in is
                    // wider than the flame.
                    .transition(.asymmetric(
                        insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.08))))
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
