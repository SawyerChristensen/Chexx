import SwiftUI
import HexChessKit
import FirebaseCore

@main
struct HexChessApp: App {
    #if canImport(UIKit)
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #elseif os(macOS)
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    #endif

    init() {
        // Configured here, rather than in AppDelegate's launch callback, since SwiftUI can
        // reach AuthViewModel.shared — whose init touches Firestore/Auth — while building
        // MainMenuView, before that callback fires. App.init() is guaranteed to run first on
        // every platform. (MainMenuView used to create a second AuthViewModel of its own as a
        // @StateObject; Phase 4 collapsed that onto the shared one, but the ordering problem
        // this solves is unchanged.)
        //
        // Under UI test the app runs offline and Firebase is never configured, so
        // nothing downstream may call Firestore/Auth either; the managers all check
        // AppEnvironment.isUITesting for exactly that reason.
        if AppEnvironment.isUITesting {
            AppEnvironment.prepareForUITestingIfNeeded()
        } else {
            FirebaseApp.configure()
        }
    }

    var body: some Scene {
        WindowGroup {
            MainMenuView()
                .customLabelButtonStyle()
        }
        #if os(macOS)
        .defaultSize(width: 550, height: 550)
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
