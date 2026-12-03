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
                    .customLabelButtonStyle()
                    #if os(macOS)
                    // The smallest window the home screen is laid out for. Its tallest page, the
                    // single-player submenu with a game to resume, adds up to about 670 points with
                    // the tab bar and the title bar, and scrolls in anything shorter (see `PlayTab`).
                    // 420 is the menu's 320-point width with room either side. It covers the game
                    // too, which shares the window.
                    .frame(minWidth: 420, minHeight: 750)
                    #endif
            }
        }
        #if os(macOS)
        .defaultSize(width: 550, height: 770)
        .windowResizability(.contentMinSize)
        #endif
    }
}
