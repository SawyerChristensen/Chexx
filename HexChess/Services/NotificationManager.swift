import UserNotifications

#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

// Local notification permission/authorization handling, plus remote (push)
// notification registration. The resulting APNs device token goes to the Hex Chess server
// (`Account.setDeviceToken`), which sends it the opponent's-move alerts.
struct NotificationManager {
    /// The sounds the app's own notifications play, at the top of the app
    /// (`Resources/NotificationSounds`), where iOS and macOS look for a notification's sound. A
    /// notification naming a file the app lacks plays the device's own sound, and nothing fails.
    /// iOS plays uncompressed or IMA4 audio up to 30 seconds, so the win is the game's MP3
    /// converted and turned down 10 dB, about as loud as iOS's own tone
    /// (`ffmpeg -i game_win.mp3 -af volume=-10dB win.wav`, then
    /// `afconvert -f caff -d ima4 win.wav notification_win.caf`).
    nonisolated enum Sound: String, CaseIterable {
        /// A move online, the piece put down, which the server names in its push
        /// (`Backend/cloudflare/src/push/push.ts`).
        case move = "notification_move.caf"
        /// The opponent resigned, which the server names too, and the day's puzzle is ready
        /// (`PuzzleReminders`): the game's win.
        case win = "notification_win.caf"
    }

    /// `completion` runs on the main actor, whichever thread the system answers on. Offline there is
    /// no push: no server would hear of the token.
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
