import SwiftUI
import HexChessKit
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
                MainMenuView()
                    .composed(by: app)
                    .customLabelButtonStyle()
                    #if os(macOS)
                    // The smallest window the menu is laid out for. Its tallest screen, the online
                    // submenu with a game to resume, fits from 680 points with the logo at full
                    // size (see `MainMenuView.menuLogo`); the old 550 × 550 default ran it off the
                    // bottom. It covers the game too, which shares the window.
                    .frame(minWidth: 420, minHeight: 680)
                    #endif
            }
        }
        #if os(macOS)
        .defaultSize(width: 550, height: 700)
        .windowResizability(.contentMinSize)
        #endif

        // The rules are a window of their own on macOS, not a sheet. A sheet is modal there —
        // it cannot be clicked away from — and this one is a long scrolling document, so a
        // close button at the end of it is not an escape route. A window gets the standard
        // close button in its title bar, can be left open beside the board, and can be
        // clicked away from, which is what anyone tries first.
        #if os(macOS)
        Window("How to Play", id: RulesWindow.id) {
            TutorialSheet()
                .customLabelButtonStyle()
        }
        .defaultSize(width: 580, height: 720)
        #endif
    }
}
