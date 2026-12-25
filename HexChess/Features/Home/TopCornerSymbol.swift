import HexChessUI
import SwiftUI

/// A top-left icon as the bar draws it: a button's bare icon (`TopBarItem`, `TopBarIcon`), its
/// size, in the accent colour; the streak's badge (`StreakBadge`), the flame in the icon's place; or
/// Game Center's bubbles. One view for all, so that the one turns into the other: one symbol
/// shrinks away and the next grows in its place, the badge's capsule and count grow out of the icon
/// or back into it, and the symbol goes for the bubbles and comes back after them.
struct TopCornerSymbol: View {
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
            symbolRoom
                .hidden()
                .overlay { symbol }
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

    /// The room the symbol takes at the size it is shown at, unseen: the icon's, or the flame's in
    /// its badge. The symbol itself is drawn over the middle of it.
    private var symbolRoom: some View {
        Image(systemName: symbolName)
            .font(streak == nil ? .system(size: iconSize) : StreakBadge.font)
            // As a toolbar draws its items' symbols, the streak's flame too.
            .imageScale(.large)
    }

    /// The symbol, set at the icon's size and, in the badge, scaled down to the flame's. As the tabs
    /// change, one shrinks away and the next grows in its place, as the system's Replace does it, but
    /// each a view of its own, about its own middle. Replace holds the symbol going out by the top
    /// left of the one coming in, whose size is another, so that it slid up to eleven points aside
    /// and seven up or down as it shrank (December 2026).
    private var symbol: some View {
        ZStack {
            Image(systemName: symbolName)
                .font(.system(size: iconSize, weight: streak == nil ? .regular : .bold))
                .imageScale(.large)
                .symbolEffect(.bounce, value: bounces)
                .fixedSize()
                .id(symbolName)
                .transition(turn)
        }
        // One size for every symbol: a view going out stays where it was from its container's
        // corner, not its middle, and slid as the container took the next symbol's size.
        .frame(width: iconSize * 2, height: iconSize * 2)
        // On both, the one going out too, which no longer hears of a change itself.
        .foregroundStyle(streak == nil ? theme.accent : StreakBadge.flameColor)
        .scaleEffect(streak == nil ? 1 : StreakBadge.fontSize / iconSize)
    }

    /// One symbol out, then the next in. Only a fade with less motion, as Game Center's bubbles.
    private var turn: AnyTransition {
        let change = lowMotionEnabled ? AnyTransition.opacity : .scale(scale: 0.3).combined(with: .opacity)
        return .asymmetric(
            insertion: change.animation(.smooth(duration: 0.28).delay(0.12)),
            removal: change.animation(.easeIn(duration: 0.14)))
    }

    private var symbolName: String {
        isBubbles ? lastSymbol : icon.symbol
    }

    private var iconSize: CGFloat {
        icon.size ?? TopBarIcon.size
    }

    private var streak: TopCorner.Streak? {
        icon.streak
    }

    private var isBubbles: Bool {
        icon.symbol == GameCenterBubbles.symbol
    }
}
