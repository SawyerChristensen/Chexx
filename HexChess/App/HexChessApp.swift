import SwiftUI
import HexChessUI

@main
struct HexChessApp: App {
    #if canImport(UIKit)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #elseif os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #endif

    /// The new SwiftUI board on its own, when launched with `-boardTrial` to try it (phase 5 of the
    /// 2.0 plan). `nil` for a normal launch.
    private let boardTrial = BoardPlayground.requested()

    var body: some Scene {
        WindowGroup {
            if let boardTrial {
                boardTrial
            } else {
                // First, so that Firebase is configured before any view is built.
                let app = delegate.composition
                HomeView()
                    .composed(by: app)
                    .themed()
                    .customLabelButtonStyle()
                    #if os(macOS)
                    .modifier(MacWindowMinimum())
                    #else
                    // The launch screen played out into the menu. The Mac has no launch screen.
                    .launchCurtain()
                    #endif
                    // Taken here, on the window from its first frame, and handed to the home screen.
                    .onOpenURL { app.quickActions.pendingLink = $0 }
            }
        }
        #if os(macOS)
        // Wider than tall, so the logo stands beside the menu's buttons (`MenuArrangement`), as on
        // an iPad on its side. The window's whole height, its toolbar included (Sawyer, December
        // 2026: a little shorter than the 800 it used to open at).
        .defaultSize(MacWindowMinimum.defaultSize)
        .windowResizability(.contentMinSize)
        #endif

        #if os(macOS)
        // HexChess > Settings… (⌘,): the Mac's way to the settings. Its top bar has no gear.
        Settings {
            SettingsView()
                .composed(by: delegate.composition)
                .themed()
                .frame(width: 420)
                .fixedSize(horizontal: false, vertical: true)
                .scrollDisabled(true)
        }
        #endif
    }
}

#if os(macOS)
/// The smallest window the home screen is laid out for; it covers the game too, which shares the
/// window. 420 is the menu's width with room either side. The height is what the tallest Play page,
/// the single-player submenu with a game to resume, needs (`PlayTab` scrolls a page in anything
/// shorter). Narrow, the logo is over the buttons, as on a phone, and that adds up to about 670
/// points with the toolbar that holds the tabs. Wide enough for the logo to stand beside the
/// buttons (`MenuArrangement.sideBySideWidth`), the page is about 450 points tall, and the window
/// goes down to that and the top bar, with a little room.
///
/// The two minimums hold each other back: a window too short to be narrow is no narrower than the
/// logo needs to stand beside the buttons, and one narrower than that no shorter than it needs to
/// be narrow. A short window dragged narrower than that once had a page taller than itself at
/// once, cut off at the top and the bottom, its board grown, until the window caught up (Sawyer,
/// December 2026); now it stops there, as a window does at its smallest. To be narrower, it is
/// made taller first.
///
/// Until the window has been measured it is taken to be as wide as it opens and as tall as can be,
/// which asks nothing of it: measured as no width at all, the window opened as tall as a narrow
/// window must be, whatever its default height.
private struct MacWindowMinimum: ViewModifier {
    static let defaultSize = CGSize(width: 1100, height: 730)
    /// The least height of a window too narrow for the logo to stand beside the buttons, and of
    /// one wide enough.
    private static let narrowHeight: CGFloat = 750
    private static let wideHeight: CGFloat = 540
    /// The least width of a window tall enough for the logo to stand over the buttons.
    private static let tallWidth: CGFloat = 420

    @State private var size = CGSize(width: Self.defaultSize.width, height: .infinity)

    func body(content: Content) -> some View {
        let isTall = size.height >= Self.narrowHeight
        let isWide = size.width >= MenuArrangement.sideBySideWidth
        content
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .frame(
                minWidth: isTall ? Self.tallWidth : MenuArrangement.sideBySideWidth,
                minHeight: isWide ? Self.wideHeight : Self.narrowHeight)
    }
}
#endif
