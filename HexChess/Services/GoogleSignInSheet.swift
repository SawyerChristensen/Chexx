import Foundation
import GoogleSignIn
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Google's own sign-in sheet, for a 1.x player coming back with Google and for Link Google
/// Account. It hands back the ID token that the server checks (`docs/CLOUDFLARE_PLAN.md` §3.1);
/// the app keeps nothing of Google's.
enum GoogleSignInSheet {
    /// Shows the sheet over the window in front, and waits for the player.
    static func idToken() async throws -> String {
        guard let clientID = Bundle.main.object(forInfoDictionaryKey: "GIDClientID") as? String else {
            throw AccountError.other("No Google client ID in Info.plist.")
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        #if canImport(UIKit)
        guard let surface = UIApplication.shared.activeRootViewController else {
            throw AccountError.other("There is no window to show Google's sign-in over.")
        }
        #elseif os(macOS)
        guard let surface = NSApplication.shared.activeWindow else {
            throw AccountError.other("There is no window to show Google's sign-in over.")
        }
        #endif
        let user = try await GIDSignIn.sharedInstance.signIn(withPresenting: surface).user
        // The token is all the server needs; Google's sign-in is not kept on this device.
        defer { GIDSignIn.sharedInstance.signOut() }
        guard let token = user.idToken?.tokenString else { throw AccountError.other("Google gave no ID token.") }
        return token
    }

    /// Google's answer coming back to the app, on a device where the sheet went out to Safari.
    static func handle(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }
}
