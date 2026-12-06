#if canImport(UIKit)
import HexChessUI
import SwiftUI

/// The top bar's buttons on an iPhone Duo held upright, where the tab bar floats along the bottom
/// of a screen wide enough for a button on either side of it (`readsTabBarSides(_:)`): a page's
/// own button at its left (the leaderboard's trophy or the way back, Learn's contents), and the
/// settings at its right, each in a circle of Liquid Glass as tall as the tab bar, as the system
/// sets one tab apart from the others (Search's). Along the top of so tall a screen, level with
/// the clock, they were out of a thumb's reach; down here they are beside the tabs, as they are in
/// the column beside the tab rail where the bars run down the side.
///
/// The top bar draws them, hanging them down to the tab bar from where it is itself: `origin` is
/// the top bar's place and `pill` the tab bar's buttons, both in global coordinates.
struct BesideTabBar<Leading: View, Trailing: View>: View {
    let pill: CGRect
    let origin: CGPoint
    let hasLeading: Bool
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    @Environment(\.appTheme) private var theme

    var body: some View {
        let size = pill.height
        let top = pill.minY - origin.y
        ZStack(alignment: .topLeading) {
            if hasLeading {
                circle(leading, size: size)
                    .offset(x: pill.minX - TabBarSide.gap - size - origin.x, y: top)
            }
            circle(trailing, size: size)
                .offset(x: pill.maxX + TabBarSide.gap - origin.x, y: top)
        }
    }

    /// A button in its circle, the glyph in the accent colour, as the tab bar's chosen tab is, and
    /// about the tab bar's size, the whole circle its to press (`topBarGlassSize`).
    private func circle(_ content: some View, size: CGFloat) -> some View {
        content
            .environment(\.topBarIsInGlass, true)
            .environment(\.topBarGlassSize, size)
            .buttonStyle(.plain)
            .font(.system(size: 22, weight: .medium))
            .foregroundStyle(theme.accent)
            .frame(width: size, height: size)
            .modifier(GlassCircle())
    }
}

/// Where the top bar's buttons go beside the tab bar (`BesideTabBar`).
nonisolated enum TabBarSide {
    /// Between the tab bar's buttons and a button beside them.
    static let gap: CGFloat = 12
    /// At least this much between a button beside the tab bar and the side of the screen.
    static let margin: CGFloat = 8
}

/// Liquid Glass in a circle, as the system draws a button of its own bars; a material before it.
private struct GlassCircle: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.interactive(), in: Circle())
        } else {
            content.background(.regularMaterial, in: Circle())
        }
    }
}
#endif
