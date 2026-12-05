import UserNotifications

#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// Local notification permission/authorization handling, plus remote (push)
// notification registration. The resulting APNs device token is stored per-user
// in Firestore so a Cloud Function can later push opponent-move alerts.
struct NotificationManager {
    /// `completion` runs on the main actor, whichever thread the system answers on. Offline there is
    /// no push: the token's handler hands it to Firebase, which is not configured then.
    static func requestAuthorization(completion: @escaping @MainActor @Sendable (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            Task { @MainActor in
                if granted && !AppEnvironment.isOffline {
                    #if canImport(UIKit)
                    UIApplication.shared.registerForRemoteNotifications()
                    #elseif os(macOS)
                    NSApplication.shared.registerForRemoteNotifications()
                    #endif
                }
                completion(granted)
            }
        }
    }

    /// `completion` runs on the main actor, whichever thread the system answers on.
    static func authorizationStatus(completion: @escaping @MainActor @Sendable (UNAuthorizationStatus) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let status = settings.authorizationStatus
            Task { @MainActor in
                completion(status)
            }
        }
    }
}
