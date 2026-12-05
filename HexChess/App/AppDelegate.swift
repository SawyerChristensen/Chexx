//
//  AppDelegate.swift
//  HexChess
//
//  Created by Sawyer Christensen on 6/24/24.
//

import SwiftUI
import FirebaseCore
import FirebaseMessaging
import GoogleSignIn
import UserNotifications

#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

#if canImport(UIKit)
@MainActor
class AppDelegate: NSObject, UIApplicationDelegate, MessagingDelegate, UNUserNotificationCenterDelegate {
    /// Built by whichever comes first, this delegate's launch or the first window.
    lazy var composition = AppComposition()

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        _ = composition
        // Offline mode: no Firebase Messaging (it isn't configured) and no push registration,
        // which would otherwise raise a permission prompt the tests would have to dismiss.
        if AppEnvironment.isOffline {
            return true
        }

        Messaging.messaging().delegate = self
        // Set before launch finishes, so a reminder tapped to launch the app reaches it.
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

    // A daily puzzle reminder tapped: open on the Puzzles tab. The system does not promise the
    // main thread, so this is nonisolated and hops there itself.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.identifier.hasPrefix(PuzzleReminders.identifierPrefix) else { return }
        await MainActor.run { composition.quickActions.pendingAction = .dailyPuzzle }
    }

    // handle Google Sign-In callback
    func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey : Any] = [:]) -> Bool {
        return GIDSignIn.sharedInstance.handle(url)
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        composition.account.setDeviceToken(token)
        Messaging.messaging().apnsToken = deviceToken
    }

    // called whenever FCM (re)generates the registration token used to target this device
    // from a Cloud Function via the Firebase Admin SDK. Firebase does not promise the main thread,
    // so this is nonisolated and hops there itself.
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        Task { @MainActor in
            composition.account.setMessagingToken(fcmToken)
        }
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
// handling above doesn't carry over; everything else (Firebase, push registration,
// Google Sign-In URL callback) has a direct AppKit/NSApplicationDelegate equivalent.
@MainActor
class AppDelegate: NSObject, NSApplicationDelegate, MessagingDelegate, UNUserNotificationCenterDelegate {
    /// Built by whichever comes first, this delegate's launch or the first window.
    lazy var composition = AppComposition()

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = composition
        // Offline mode, as on iOS: Messaging isn't configured and push registration would
        // raise a prompt.
        if AppEnvironment.isOffline { return }

        Messaging.messaging().delegate = self
        UNUserNotificationCenter.current().delegate = self

        // if the user already granted notification permission in a previous session,
        // re-register for a device token (APNs tokens can change, e.g. after reinstall)
        NotificationManager.authorizationStatus { status in
            if status == .authorized {
                NSApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    // A daily puzzle reminder tapped: open on the Puzzles tab. The system does not promise the
    // main thread, so this is nonisolated and hops there itself.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard response.notification.request.identifier.hasPrefix(PuzzleReminders.identifierPrefix) else { return }
        await MainActor.run { composition.quickActions.pendingAction = .dailyPuzzle }
    }

    // handle Google Sign-In callback
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            _ = GIDSignIn.sharedInstance.handle(url)
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        composition.account.setDeviceToken(token)
        Messaging.messaging().apnsToken = deviceToken
    }

    // called whenever FCM (re)generates the registration token used to target this device
    // from a Cloud Function via the Firebase Admin SDK. Firebase does not promise the main thread,
    // so this is nonisolated and hops there itself.
    nonisolated func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        Task { @MainActor in
            composition.account.setMessagingToken(fcmToken)
        }
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("Failed to register for remote notifications: \(error.localizedDescription)")
    }
}
#endif
