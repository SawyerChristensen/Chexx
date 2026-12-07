import HexChessUI
import SwiftUI

#if !os(macOS)
/// An item of the top bar on iPhone and iPad. Bare, as on the Mac's row, in the accent colour and
/// without the glass iOS 26 puts behind a toolbar's buttons: every item along the top, and a name
/// or a badge, which is not a button, anywhere. `isInGlass`, a button in that glass, as the system
/// draws it: down the side of an iPhone Duo, beside the tab rail, whose glass it matches.
struct TopBarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    var isInGlass = false
    /// False for a bare item that stays level with the system's own buttons in glass.
    var isLowered = true
    @ViewBuilder let content: Content

    var body: some ToolbarContent {
        if #available(iOS 26, *) {
            item.sharedBackgroundVisibility(isInGlass ? .automatic : .hidden)
        } else {
            item
        }
    }

    private var item: some ToolbarContent {
        ToolbarItem(placement: placement) {
            if isInGlass {
                content
                    .environment(\.topBarIsInGlass, true)
            } else {
                content
                    .font(.system(size: 32))
                    .modifier(InTheAccent())
                    .modifier(LowerUnderStatusBar(isOn: isLowered))
                    .modifier(IPadTopBarIcon())
            }
        }
    }
}

/// Where the top bar's bare items sit on iPhone and iPad, against where the system puts a
/// toolbar's items, which is close to the screen's corners for a bare icon as large as these.
nonisolated enum TopBarInset {
    /// How much further in from the screen's sides the outermost items are (`topBarEdge`).
    static let side: CGFloat = 8
    /// The same on an iPad's full width, where the system puts them close to the screen's rounded
    /// corners, level with the tabs along the top (`isIPadTopBar`).
    static let sideOnIPad: CGFloat = 48
    /// The bare icons' size there, larger than a phone's on the larger screen.
    static let iconOnIPad: CGFloat = 40
    /// How much lower the items are where the tab bar is at the bottom (`LowerUnderStatusBar`).
    static let drop: CGFloat = 8
}

/// A bare item's colour: the theme's accent.
private struct InTheAccent: ViewModifier {
    @Environment(\.appTheme) private var theme

    func body(content: Content) -> some View {
        content.foregroundStyle(theme.accent)
    }
}

/// A bare item a little lower, clear of the status bar, where the tab bar is at the bottom and the
/// top bar is all there is across the top: an iPhone, or an iPad's narrow window. Where the tabs
/// are along the top, between the items, the items stay level with them.
private struct LowerUnderStatusBar: ViewModifier {
    let isOn: Bool
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content.offset(y: isOn && horizontalSizeClass == .compact ? TopBarInset.drop : 0)
    }
}

/// A bare item's icon its own size along an iPad's top (`TopBarInset.iconOnIPad`).
private struct IPadTopBarIcon: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content.environment(\.topBarIconSize, isIPadTopBar(horizontalSizeClass) ? TopBarInset.iconOnIPad : nil)
    }
}

/// The top bar is along an iPad's top at its full width, where the tabs run between its items and
/// the system puts them close to the screen's corners. Only an iPad: a phone's bar, an iPhone
/// Duo's included, stays as it is wherever the system moves it.
private func isIPadTopBar(_ horizontalSizeClass: UserInterfaceSizeClass?) -> Bool {
    UIDevice.current.userInterfaceIdiom == .pad && horizontalSizeClass == .regular
}

extension View {
    /// The top bar's outermost item along the top, at the leading or the trailing `edge`: a little
    /// further in from the screen's side than the system puts it, as the Mac's row keeps its
    /// buttons in from the window's sides. Not where `isOutermost` is false.
    func topBarEdge(_ edge: HorizontalEdge, if isOutermost: Bool = true) -> some View {
        modifier(TopBarEdge(edge: edge, isOutermost: isOutermost))
    }
}

private struct TopBarEdge: ViewModifier {
    let edge: HorizontalEdge
    let isOutermost: Bool

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content
            .environment(\.topBarEdgePadding, isOutermost ? (edge == .leading ? inset : -inset) : 0)
            .padding(edge == .leading ? .leading : .trailing, isOutermost ? inset : 0)
    }

    /// Further in along an iPad's top (`isIPadTopBar`).
    private var inset: CGFloat {
        isIPadTopBar(horizontalSizeClass) ? TopBarInset.sideOnIPad : TopBarInset.side
    }
}
#endif
