import HexChessUI
import SwiftUI

/// The bar across the top of each tab: at the left the tab's name (`leading`) or the way back
/// (`leadingButtons`); at the right anything the tab shows there (`trailing`, such as the puzzle
/// streak), its own buttons (`trailingButtons`, such as the leaderboard's) and, on iPhone and
/// iPad, the settings button, which every tab has there.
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
/// Liquid Glass, like the tab rail beside it (`TopBarItem`). A name, or anything shown for
/// information, is drawn as it is. The view itself takes no room, and each tab is the root of a
/// `NavigationStack` (`HomeView`).
struct HomeTopBar<Leading: View, Trailing: View, LeadingButtons: View, TrailingButtons: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let leadingButtons: LeadingButtons
    @ViewBuilder let trailingButtons: TrailingButtons

    #if !os(macOS)
    @EnvironmentObject private var account: Account
    @State private var isShowingSettings = false
    /// The system's bars run down the side of the screen (`readsVerticalBar(_:)`).
    @State private var hasVerticalBar = false
    #endif

    init(
        @ViewBuilder leading: () -> Leading = { EmptyView() },
        @ViewBuilder trailing: () -> Trailing = { EmptyView() },
        @ViewBuilder leadingButtons: () -> LeadingButtons = { EmptyView() },
        @ViewBuilder trailingButtons: () -> TrailingButtons = { EmptyView() }
    ) {
        self.leading = leading()
        self.trailing = trailing()
        self.leadingButtons = leadingButtons()
        self.trailingButtons = trailingButtons()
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
    /// go with the trailing ones, under them, each in its own glass.
    @ToolbarContentBuilder
    private var items: some ToolbarContent {
        if hasVerticalBar {
            TopBarItem(placement: .topBarLeading, isInGlass: true) { settingsButton }
        }
        if LeadingButtons.self != EmptyView.self {
            if hasVerticalBar {
                TopBarItem(placement: .topBarTrailing, isInGlass: true) { leadingButtons }
            } else {
                TopBarItem(placement: .topBarLeading) { leadingButtons.topBarEdge(.leading) }
            }
        }
        if Leading.self != EmptyView.self {
            TopBarItem(placement: .topBarLeading) {
                // The outermost only where there are no leading buttons before it.
                leading.topBarEdge(.leading, if: LeadingButtons.self == EmptyView.self)
            }
        }
        if Trailing.self != EmptyView.self {
            TopBarItem(placement: .topBarTrailing) { trailing }
        }
        if TrailingButtons.self != EmptyView.self {
            TopBarItem(placement: .topBarTrailing, isInGlass: hasVerticalBar) { trailingButtons }
        }
        if !hasVerticalBar {
            TopBarItem(placement: .topBarTrailing) { settingsButton.topBarEdge(.trailing) }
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
#else
/// An item of the top bar on iPhone and iPad. Bare, as on the Mac's row, in the accent colour and
/// without the glass iOS 26 puts behind a toolbar's buttons: every item along the top, and a name
/// or a badge, which is not a button, anywhere. `isInGlass`, a button in that glass, as the system
/// draws it: down the side of an iPhone Duo, beside the tab rail, whose glass it matches.
struct TopBarItem<Content: View>: ToolbarContent {
    let placement: ToolbarItemPlacement
    var isInGlass = false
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
                    .foregroundStyle(Color.accentColor)
                    .modifier(LowerUnderStatusBar())
            }
        }
    }
}

/// Where the top bar's bare items sit on iPhone and iPad, against where the system puts a
/// toolbar's items, which is close to the screen's corners for a bare icon as large as these.
nonisolated enum TopBarInset {
    /// How much further in from the screen's sides the outermost items are (`topBarEdge`).
    static let side: CGFloat = 8
    /// How much lower the items are where the tab bar is at the bottom (`LowerUnderStatusBar`).
    static let drop: CGFloat = 8
}

/// A bare item a little lower, clear of the status bar, where the tab bar is at the bottom and the
/// top bar is all there is across the top: an iPhone, or an iPad's narrow window. Where the tabs
/// are along the top, between the items, the items stay level with them.
private struct LowerUnderStatusBar: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        content.offset(y: horizontalSizeClass == .compact ? TopBarInset.drop : 0)
    }
}

extension View {
    /// The top bar's outermost item along the top, at the leading or the trailing `edge`: a little
    /// further in from the screen's side than the system puts it, as the Mac's row keeps its
    /// buttons in from the window's sides. Not where `isOutermost` is false.
    func topBarEdge(_ edge: HorizontalEdge, if isOutermost: Bool = true) -> some View {
        padding(edge == .leading ? .leading : .trailing, isOutermost ? TopBarInset.side : 0)
    }
}
#endif

extension EnvironmentValues {
    /// The top bar's buttons here are in the system's own bar, which draws them and sizes their
    /// icons: each in Liquid Glass down the side of an iPhone Duo (`TopBarItem`), and the toolbar's
    /// own button in the Mac window's toolbar (`HomeTopBar`).
    @Entry var topBarIsInGlass = false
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

    @Environment(\.topBarIsInGlass) private var isInGlass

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
                .font(.system(size: Self.size))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
    }

    /// A Mac toolbar's button is the toolbar's size; an iPhone's glass is 44 points across.
    @ViewBuilder
    private var inSystemBar: some View {
        #if os(macOS)
        Image(systemName: systemName)
        #else
        Image(systemName: systemName)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        #endif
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
