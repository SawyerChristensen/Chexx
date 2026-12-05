import FirebaseAuth
import Foundation

/// The 1.x sign-in still on this device, handed to the server once so that it can bring the 1.x
/// account over (`docs/CLOUDFLARE_PLAN.md` §6.2).
@MainActor
protocol LegacySession: AnyObject {
    /// A Firebase ID token for the 1.x player signed in here; nil for a 1.x guest, or no one.
    func idToken() async -> String?
    /// The server has what it needs, or there was nothing to bring.
    func signOut()
}

/// No 1.x sign-in: a server on the Mac, which knows no Firebase.
@MainActor
final class NoLegacySession: LegacySession {
    func idToken() async -> String? { nil }
    func signOut() {}
}

/// The one code in the app that touches Firebase: FirebaseAuth, which kept 1.x's sign-in in the
/// keychain through the update. Built only once `AppComposition` has configured Firebase.
@MainActor
final class FirebaseLegacySession: LegacySession {
    func idToken() async -> String? {
        guard let user = Auth.auth().currentUser, !user.isAnonymous else { return nil }
        do {
            return try await user.getIDToken()
        } catch {
            print("The 1.x sign-in gave no token: \(error.localizedDescription)")
            return nil
        }
    }

    func signOut() {
        do { try Auth.auth().signOut() } catch {
            print("Signing out of 1.x's Firebase failed: \(error.localizedDescription)")
        }
    }
}
