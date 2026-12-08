import FirebaseAuth
import Foundation

/// The 1.x sign-in still on this device, handed to the server once so that it can bring the 1.x
/// account over (`docs/CLOUDFLARE_PLAN.md` §6.2).
@MainActor
protocol LegacySession: AnyObject {
    /// A Firebase ID token for the 1.x player signed in here; nil for a 1.x guest, or no one.
    func idToken() async -> String?
    /// The server has what it needs, or there was nothing to bring.
    func finish()
}

/// No 1.x sign-in: a server on the Mac, which knows no Firebase.
@MainActor
final class NoLegacySession: LegacySession {
    func idToken() async -> String? { nil }
    func finish() {}
}

/// The 1.x sign-in as one server is given it. Only production's word ends it. A phone that tried
/// 2.0 on staging (from TestFlight or Xcode) moves to production later and claims its account
/// there too, so staging leaves the sign-in on the phone, and is only remembered, so that it is
/// not sent it again.
@MainActor
final class ServerLegacySession: LegacySession {
    private let session: any LegacySession
    private let server: URL
    private let defaults: UserDefaults

    init(_ session: any LegacySession, server: URL, defaults: UserDefaults) {
        self.session = session
        self.server = server
        self.defaults = defaults
    }

    private var isProduction: Bool { server.host() == AppEnvironment.productionServerURL.host() }

    func idToken() async -> String? {
        guard defaults.string(for: .legacyClaimedServer) != server.host() else { return nil }
        return await session.idToken()
    }

    func finish() {
        if isProduction {
            session.finish()
        } else {
            defaults.set(server.host(), for: .legacyClaimedServer)
        }
    }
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

    func finish() {
        do { try Auth.auth().signOut() } catch {
            print("Signing out of 1.x's Firebase failed: \(error.localizedDescription)")
        }
    }
}
