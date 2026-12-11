//
//  AppDelegate.swift
//  HexChess
//
//  Created by Sawyer Christensen on 6/24/24.
//

import SwiftUI
import UserNotifications

#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

#if canImport(UIKit)
@MainActor
class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Built by whichever comes first, this delegate's launch or the first window.
    lazy var composition = AppComposition()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        _ = composition
        // Offline mode: no push registration, which would otherwise raise a permission prompt the
        // tests would have to dismiss.
        if AppEnvironment.isOffline {
            return true
        }

        // Set before launch finishes, so a notification tapped to launch the app reaches it.
        UNUserNotificationCenter.current().delegate = self

        // if the user already granted notification permission in a previous session,
        // re-register for a device token (APNs tokens can change, e.g. after reinstall)
        NotificationManager.authorizationStatus { status in
            if status == .authorized {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }

        // cold launch via a Home Screen quick action: stash it and tell the
        // system we've handled it ourselves rather than also calling
        // performActionFor for this same launch
        if let shortcutItem = launchOptions?[.shortcutItem] as? UIApplicationShortcutItem {
            composition.quickActions.pendingAction = QuickAction(rawValue: shortcutItem.type)
            return false
        }

        return true
    }

    // Home Screen quick action tapped while the app was already running/suspended
    func application(_ application: UIApplication, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        let action = QuickAction(rawValue: shortcutItem.type)
        composition.quickActions.pendingAction = action
        completionHandler(action != nil)
    }

    // A notification tapped: a daily puzzle reminder opens the Puzzles tab, and one about an
    // online game (a move, a resignation, a draw) that game. The system does not promise the main thread, so this is nonisolated
    // and hops there itself.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        let game = GameNotification.game(in: request.content.userInfo)
        let isPuzzle = request.identifier.hasPrefix(PuzzleReminders.identifierPrefix)
        await MainActor.run {
            if let game {
                composition.quickActions.pendingGame = game
            } else if isPuzzle {
                composition.quickActions.pendingAction = .dailyPuzzle
            }
        }
    }

    // A game's notification while the app is open, on the menu say, shows as a banner too.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        GameNotification.presentation(of: notification.request.content.userInfo)
    }

    // handle Google Sign-In callback
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        GoogleSignInSheet.handle(url)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        // The server sends online games' notifications to it (`docs/CLOUDFLARE_PLAN.md` §7.4).
        composition.account.setDeviceToken(token)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("Failed to register for remote notifications: \(error.localizedDescription)")
    }
    
    func applicationWillResignActive(_ application: UIApplication) {
        // Pause tasks, disable timers, or save application state if necessary
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        // Release shared resources or save data
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Undo background changes
    }

    func applicationDidBecomeActive(_ application: UIApplication) {
        // Restart any tasks paused (or not started) while the app was inactive
    }
}
#elseif os(macOS)
// Native macOS has no Home Screen quick actions, so the UIApplicationShortcutItem
// handling above doesn't carry over; everything else (push registration, notification taps,
// Google Sign-In URL callback) has a direct AppKit/NSApplicationDelegate equivalent.
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Built by whichever comes first, this delegate's launch or the first window.
    lazy var composition = AppComposition()

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = composition
        // Offline mode, as on iOS: push registration would raise a prompt.
        if AppEnvironment.isOffline { return }

        UNUserNotificationCenter.current().delegate = self

        // if the user already granted notification permission in a previous session,
        // re-register for a device token (APNs tokens can change, e.g. after reinstall)
        NotificationManager.authorizationStatus { status in
            if status == .authorized {
                NSApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    // A notification tapped: a daily puzzle reminder opens the Puzzles tab, and one about an
    // online game (a move, a resignation, a draw) that game. The system does not promise the main thread, so this is nonisolated
    // and hops there itself.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        let game = GameNotification.game(in: request.content.userInfo)
        let isPuzzle = request.identifier.hasPrefix(PuzzleReminders.identifierPrefix)
        await MainActor.run {
            if let game {
                composition.quickActions.pendingGame = game
            } else if isPuzzle {
                composition.quickActions.pendingAction = .dailyPuzzle
            }
        }
    }

    // A game's notification while the app is open, on the menu say, shows as a banner too.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        GameNotification.presentation(of: notification.request.content.userInfo)
    }

    // handle Google Sign-In callback
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            _ = GoogleSignInSheet.handle(url)
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        // The server sends online games' notifications to it (`docs/CLOUDFLARE_PLAN.md` §7.4).
        composition.account.setDeviceToken(token)
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("Failed to register for remote notifications: \(error.localizedDescription)")
    }
}
#endif

/// A notification from the server about an online game (`Backend/cloudflare/src/push/push.ts`):
/// the opponent moved, resigned, offered a draw or accepted this player's, with the game's code as
/// `gameId`. Its words are keys in `Localizable.xcstrings` (`loc-key`), which iOS shows in the
/// phone's language; `WireTests` checks that every one is there.
enum GameNotification {
    nonisolated static func game(in userInfo: [AnyHashable: Any]) -> String? {
        (userInfo["gameId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// How one is shown while the app is open (`willPresent`): as a banner, since the server sends
    /// one only when the player has no socket open to that game. A move's sounds as a piece put
    /// down (`NotificationManager.Sound.move`) when the app is shut or behind another, and comes
    /// without it while the app is open, which plays the piece itself (Sawyer, December 2026). The
    /// rest keep their sound: a resignation the win's, a draw the phone's. Anything else, a
    /// puzzle's reminder, is not shown.
    nonisolated static func presentation(of userInfo: [AnyHashable: Any]) -> UNNotificationPresentationOptions {
        guard game(in: userInfo) != nil else { return [] }
        let sound = (userInfo["aps"] as? [String: Any])?["sound"] as? String
        return sound == NotificationManager.Sound.move.rawValue ? [.banner, .list] : [.banner, .list, .sound]
    }
}
