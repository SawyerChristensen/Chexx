import HexChessUI
import SwiftUI

/// The bar across the top of each tab: at the left what the tab shows there (`leading`, the puzzle
/// streak) or its buttons (`leadingButtons`, the trophy or the way back, Learn's contents); at the
/// right its own buttons (`trailingButtons`) and, on iPhone and iPad, the settings button, which
/// every tab has there.
///
/// On the Mac the bar is the way back alone, a button at the left of the window's toolbar, where a
/// Mac app has its back button (Finder's, the App Store's), drawn as the system draws a toolbar's
/// buttons. The rest is iPhone and iPad's: the Mac's settings are in the app menu, HexChess >
/// Settings… (⌘,), where Mac users look for them, and a tab's other buttons have a place of their
/// own there or none. The bar takes no room in the tab.
///
/// On iPhone and iPad they are the navigation bar's items, so the system places them for the
/// screen, as Apple asks of an app on an iPhone Duo: closed, or open like a book, where the
/// system's bars run down the side, the buttons go into the column beside the tab rail, clear of
/// the screen's corners; elsewhere they sit at the top. In the column the settings button comes
/// first, at the top, on every tab, and the rest under it. Along the top the buttons are drawn
/// bare, large and in the accent colour, as on the Mac's row; in the column each is in its own
/// Liquid Glass, like the tab rail beside it (`TopBarItem`), the icon in the accent colour too, as
/// the rail's chosen tab is (`TopCornerIcon`, `BesideTabBar`). A name, or anything shown for
/// information, is drawn as it is. The view itself takes no room, and each tab is the root of a
/// `NavigationStack` (`HomeView`).
///
/// An iPhone Duo held upright, open or partly open like a laptop, has its tab bar along the bottom
/// with room either side of it, and its top bar level with the clock at the top of a tall screen,
/// out of a thumb's reach. There the buttons go down either side of the tab bar, each in its own
/// glass (`BesideTabBar`): at its left the leading buttons (the Play tab's trophy, Learn's
/// contents), or on a page without them its trailing buttons, and at its right the settings. A name, and anything shown for
/// information, stays at the top (the Puzzles tab puts its streak over its heading there instead). So in a game too, which the Play tab shows
/// over the tab bar as a puzzle is. A page hears when the leading buttons are anywhere but the top
/// left, down the side or beside the tab bar (`leadingButtonsMoved`).
///
/// `middle`, shown for information (the main menu's rating), is on a phone alone: in the middle of
/// the bar on an iPhone and on an iPhone Duo held upright, and where the bars run down the side of
/// a Duo, closed or open like a book, at the head of the page instead, over it and taking none of
/// its room (`middleOverPage`); partly open like a book, at the head of the half after the fold.
/// Never on an iPad, whose tabs are the middle of its bar, nor on the Mac.
struct HomeTopBar<Leading: View, LeadingButtons: View, TrailingButtons: View, Middle: View>: View {
    /// Set true while the system has the leading buttons somewhere other than the top left: down
    /// the side of an iPhone Duo, or beside its tab bar. Never on the Mac.
    @Binding var leadingButtonsMoved: Bool
    @ViewBuilder let leading: Leading
    @ViewBuilder let leadingButtons: LeadingButtons
    @ViewBuilder let trailingButtons: TrailingButtons
    @ViewBuilder let middle: Middle

    #if !os(macOS)
    @EnvironmentObject private var account: Account
    @State private var isShowingSettings = false
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false
    /// The tab bar's buttons, where they float along the bottom with room beside them
    /// (`readsTabBarSides(_:)`), in global coordinates.
    @State private var measuredPill: CGRect?
    /// Where this bar is, in global coordinates, which the buttons beside the tab bar hang from.
    @State private var origin = CGPoint.zero
    #endif

    init(
        leadingButtonsMoved: Binding<Bool> = .constant(false),
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder leadingButtons: () -> LeadingButtons = { EmptyView() },
        @ViewBuilder trailingButtons: () -> TrailingButtons = { EmptyView() },
        @ViewBuilder middle: () -> Middle = { EmptyView() }
    ) {
        _leadingButtonsMoved = leadingButtonsMoved
        self.leading = leading()
        self.leadingButtons = leadingButtons()
        self.trailingButtons = trailingButtons()
        self.middle = middle()
    }

    var body: some View {
        #if os(macOS)
        Color.clear
            .frame(height: 0)
            .toolbar {
                if LeadingButtons.self != EmptyView.self {
                    ToolbarItem(placement: .navigation) {
                        leadingButtons
                            // The toolbar's own button, not the app's bare one (`customLabelButtonStyle`).
                            .buttonStyle(.automatic)
                            .environment(\.topBarIsInGlass, true)
                    }
                }
            }
        #else
        Color.clear
            .frame(height: 0)
            .toolbar { items }
            .navigationBarTitleDisplayMode(.inline)
            .readsVerticalBar($hasVerticalBar)
            .readsTabBarSides($measuredPill)
            .onChange(of: hasVerticalBar || tabBarPill != nil, initial: true) { _, moved in
                leadingButtonsMoved = moved
            }
            .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { origin = $0 }
            .overlay(alignment: .topLeading) { besideTabBar }
            .overlay(alignment: .top) { middleOverPage }
            // Over the page under the bar, which runs on down under the tab bar, so that the
            // buttons hung down beside the tab bar are the ones a press there reaches. Only then:
            // the toolbar takes its items in this order too, and Learn's contents would go under
            // the arrows the page puts in the column beside the tab rail. And where the middle is
            // over the page, so that a tap on it reaches it; Learn has no middle.
            .zIndex(tabBarPill != nil || (hasVerticalBar && Middle.self != EmptyView.self) ? 1 : 0)
            // Here, not on the gear: the system builds a toolbar's buttons anew as it moves them
            // between the top and the side of an iPhone Duo, which would close the settings.
            .fullScreenCover(isPresented: $isShowingSettings) {
                // Handed on explicitly: a full-screen cover is its own presentation.
                SettingsPopup(isPresented: $isShowingSettings)
                    .environmentObject(account)
                    .presentationBackground(.clear)
            }
        #endif
    }

    #if !os(macOS)
    /// Along the top, the leading items at the left and the settings at the far right, the
    /// outermost of each a little further in from the side (`topBarEdge`). Down the side, where
    /// the leading items come first, the settings are the first of them, and the leading buttons
    /// go with the trailing ones, under them, each in its own glass. Where the buttons are beside
    /// the tab bar instead, the rest stays along the top, the outermost of it in from the side.
    @ToolbarContentBuilder
    private var items: some ToolbarContent {
        if hasVerticalBar {
            TopBarItem(placement: .topBarLeading, isInGlass: true) { settingsButton }
        }
        if LeadingButtons.self != EmptyView.self && tabBarPill == nil {
            if hasVerticalBar {
                TopBarItem(placement: .topBarTrailing, isInGlass: true) { leadingButtons }
            } else {
                TopBarItem(placement: .topBarLeading) { leadingButtons.topBarEdge(.leading) }
            }
        }
        if Middle.self != EmptyView.self && isPhone && !hasVerticalBar {
            TopBarItem(placement: .principal) { middle }
        }
        if Leading.self != EmptyView.self {
            TopBarItem(placement: .topBarLeading) {
                // The outermost only where there are no leading buttons before it.
                leading.topBarEdge(.leading, if: LeadingButtons.self == EmptyView.self || tabBarPill != nil)
            }
        }
        if TrailingButtons.self != EmptyView.self && !trailingButtonsAreBeside {
            TopBarItem(placement: .topBarTrailing, isInGlass: hasVerticalBar) {
                trailingButtons.topBarEdge(.trailing, if: tabBarPill != nil)
            }
        }
        if !hasVerticalBar && tabBarPill == nil {
            TopBarItem(placement: .topBarTrailing) { settingsButton.topBarEdge(.trailing) }
        }
    }

    /// The tab bar's buttons, where the page's own buttons and the settings go either side of them:
    /// nil where it has no room beside it or runs down the side.
    private var tabBarPill: CGRect? {
        hasVerticalBar ? nil : measuredPill
    }

    /// A phone, an iPhone Duo included: where the middle is shown.
    private var isPhone: Bool {
        UIDevice.current.userInterfaceIdiom == .phone
    }

    /// The middle where the bars run down the side of an iPhone Duo and there is no bar across the
    /// top: at the head of the page, as tall as a top bar's row, over the page rather than in it, so
    /// that nothing under it moves.
    @ViewBuilder
    private var middleOverPage: some View {
        if Middle.self != EmptyView.self && isPhone && hasVerticalBar {
            GeometryReader { space in
                let x = middleX(in: space)
                middle
                    .fixedSize()
                    .position(x: x, y: space.size.height / 2)
                    // Folding and unfolding, with the menu (`PlayTab`).
                    .animation(.smooth, value: x)
            }
            .frame(height: 44)
        }
    }

    /// Across the page, where the middle goes: in the middle of it, or, on an iPhone Duo partly
    /// open like a book, in the middle of the half after the fold, over the menu's buttons
    /// (`MenuLayout`), never on the fold. The page's space below starts at the same left edge.
    private func middleX(in space: GeometryProxy) -> CGFloat {
        guard let band = MenuFold.band(in: space), let fold = MenuFold(band: band, in: space.size),
            fold.isVertical
        else { return space.size.width / 2 }
        return fold.halves(in: space.size).after.midX
    }

    /// The trailing buttons are at the tab bar's left, on a page that has no leading buttons to go
    /// there.
    private var trailingButtonsAreBeside: Bool {
        tabBarPill != nil && LeadingButtons.self == EmptyView.self
    }

    /// The buttons beside the tab bar, where they go there: at its left the leading buttons, or
    /// failing them the trailing ones, and at its right the settings.
    @ViewBuilder
    private var besideTabBar: some View {
        if let pill = tabBarPill {
            BesideTabBar(
                pill: pill, origin: origin,
                hasLeading: LeadingButtons.self != EmptyView.self || TrailingButtons.self != EmptyView.self
            ) {
                if LeadingButtons.self != EmptyView.self {
                    leadingButtons
                } else {
                    trailingButtons
                }
            } trailing: {
                settingsButton
            }
        }
    }

    private var settingsButton: some View {
        SettingsButton(isShowingSettings: $isShowingSettings)
    }
    #endif
}

#if os(macOS)
/// A row of buttons at the top of a page on the Mac, such as the leaderboard's.
enum TopBarRow {
    /// From the window's sides to the row's first and last buttons.
    static let sideMargin: CGFloat = 28
}
#endif

extension EnvironmentValues {
    /// The top bar's buttons here are in the system's own bar, which draws them and sizes their
    /// icons: each in Liquid Glass down the side of an iPhone Duo (`TopBarItem`), and the toolbar's
    /// own button in the Mac window's toolbar (`HomeTopBar`).
    @Entry var topBarIsInGlass = false
    /// How wide and tall a top-bar button in glass is, all of it to press: 44, an iPhone's glass;
    /// beside an iPhone Duo's tab bar, as tall as the tab bar (`BesideTabBar`).
    @Entry var topBarGlassSize: CGFloat = 44
    /// A bare top-bar icon's size, where the bar sets one: larger along an iPad's top
    /// (`TopBarInset.iconOnIPad`). Nil elsewhere, `TopBarIcon.size`.
    @Entry var topBarIconSize: CGFloat? = nil
    /// The padding `topBarEdge` puts beside an outermost item: positive at its leading side,
    /// negative at its trailing side, zero for none. The bar draws a bare item's icon in the middle
    /// of the whole item, this padding included (`TopCornerIcon`).
    @Entry var topBarEdgePadding: CGFloat = 0
}

/// The name of the tab or page at the left of the top bar, the same size on every tab.
struct TopBarTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 26, weight: .semibold, design: .serif))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// A plain icon button for the top bar: large where it is bare, as along the top on iPhone and
/// iPad and on a Mac page's row; in the system's own bar, the size it gives it (`topBarIsInGlass`).
struct TopBarIcon: View {
    let systemName: String
    /// Symbols that take this one's place where it stands: the Play tab's trophy and its way back,
    /// and the other tabs' icons at the top left (`TopCornerIcon`). Bare, the icon is as wide and
    /// as tall as the largest of them, so that each stands where the last stood. Otherwise the bar,
    /// which holds an item by its outer edge, moves the middle by half the difference, and the icon
    /// drawn over the tabs (`TopCorner`) moves with it. In glass, the glass is larger than any.
    var sizedFor: [String] = []

    @Environment(\.topBarIsInGlass) private var isInGlass
    @Environment(\.topBarGlassSize) private var glassSize
    @Environment(\.topBarIconSize) private var barIconSize

    /// The icon's size, bare. A little smaller on a phone's narrower screen.
    static var size: CGFloat {
        #if os(macOS)
        44
        #else
        34
        #endif
    }

    var body: some View {
        if isInGlass {
            inSystemBar
        } else {
            Image(systemName: systemName)
                .sizedLike(sizedFor)
                .font(.system(size: barIconSize ?? Self.size))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }

    /// A Mac toolbar's button is the toolbar's size; an iPhone's glass is 44 points across, or as
    /// tall as the tab bar beside it (`topBarGlassSize`).
    @ViewBuilder
    private var inSystemBar: some View {
        #if os(macOS)
        Image(systemName: systemName)
        #else
        Image(systemName: systemName)
            .frame(minWidth: glassSize, minHeight: glassSize)
            .contentShape(Rectangle())
        #endif
    }
}

extension View {
    /// The view over unseen copies of `symbols`, in the font around it: as wide and as tall as the
    /// largest of them, or as itself where it is larger (`TopBarIcon.sizedFor`).
    func sizedLike(_ symbols: [String]) -> some View {
        ZStack {
            ForEach(symbols, id: \.self) { symbol in
                Image(systemName: symbol).hidden()
            }
            self
        }
    }
}

#if !os(macOS)
/// The gear, which opens the settings: a pop-up over whatever is showing, which the top bar
/// presents.
private struct SettingsButton: View {
    @Binding var isShowingSettings: Bool

    var body: some View {
        Button(action: showSettings) {
            TopBarIcon(systemName: "gearshape.fill")
        }
        .crossPlatformHoverEffect()
        .accessibilityLabel("Settings")
        .accessibilityIdentifier(A11y.Menu.settings)
    }

    private func showSettings() {
        // Without the cover's slide up from the bottom: the pop-up fades in by itself.
        var instantly = Transaction()
        instantly.disablesAnimations = true
        withTransaction(instantly) { isShowingSettings = true }
    }
}
#endif
