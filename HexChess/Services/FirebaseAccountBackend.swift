import FirebaseAuth
import FirebaseCore
import FirebaseFirestore
import Foundation
import GoogleSignIn
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Firebase Auth, Google Sign-In, and the `users` collection. Built only when Firebase is
/// configured (see `AppComposition`).
@MainActor
final class FirebaseAccountBackend: AccountBackend {
    private let auth = Auth.auth()
    private let users = Firestore.firestore().collection("users")

    var user: AccountUser? { auth.currentUser.map(AccountUser.init) }

    func signInAsGuest() async throws {
        guard auth.currentUser == nil else { return }
        try await auth.signInAnonymously()
    }

    func signInWithGoogle() async throws -> AccountUser {
        let google = try await googleCredential()
        var user = try await signIn(with: google.credential)
        // The first name only, as 1.x shows it.
        let fullName = user.name ?? google.name ?? "Player"
        user.name = fullName.split(separator: " ").first.map(String.init) ?? "Player"
        user.photoURL = google.photoURL
        return user
    }

    func signInWithApple(idToken: String, nonce: String, givenName: String?) async throws -> AccountUser {
        let credential = OAuthProvider.credential(providerID: .apple, idToken: idToken, rawNonce: nonce)
        var user = try await signIn(with: credential)
        // Apple gives the name only the first time someone signs in, so it is kept on the user.
        if (user.name ?? "").isEmpty, let current = auth.currentUser {
            let change = current.createProfileChangeRequest()
            change.displayName = givenName
            do {
                try await change.commitChanges()
                user.name = auth.currentUser?.displayName
            } catch {
                print("Unable to update the user's display name: \(error.localizedDescription)")
            }
        }
        return user
    }

    func signOut() throws {
        try auth.signOut()
        GIDSignIn.sharedInstance.signOut()
    }

    func deleteUser() async throws {
        GIDSignIn.sharedInstance.signOut()
        guard let current = auth.currentUser else { return }
        try await users.document(current.uid).delete()
        try await current.delete()
    }

    // MARK: - Game Center

    func linkGameCenter() async throws -> GameCenterLink {
        guard let user else { throw Self.nobody }
        let credential = try await GameCenterAuthProvider.getCredential()
        // `auth.currentUser` afresh for each call: Firebase's `User` is not marked safe to share,
        // and each call takes it off the main actor.
        if user.providers.contains(.gameCenter) {
            // Signing in again says whether the account's Game Center player is this one.
            guard let current = auth.currentUser else { throw Self.nobody }
            do {
                try await current.reauthenticate(with: credential)
                return .linked
            } catch let error as NSError
                where [.userMismatch, .userNotFound].contains(AuthErrorCode(rawValue: error.code)) {
                return .anotherPlayer
            }
        }
        guard let current = auth.currentUser else { throw Self.nobody }
        do {
            try await current.link(with: credential)
            return .linked
        } catch let error as NSError where AuthErrorCode(rawValue: error.code) == .credentialAlreadyInUse {
            return .heldElsewhere(try await gameCenterAccount())
        }
    }

    func signInWithGameCenter(deletingThisAccount: Bool) async throws -> AccountUser {
        let previous = auth.currentUser
        var removed: [String: Any]?
        if deletingThisAccount, let previous, !previous.isAnonymous {
            // While it is still signed in, as the rules ask.
            removed = try await document(of: previous.uid)
            try await users.document(previous.uid).delete()
        }
        let result: AuthDataResult
        do {
            result = try await auth.signIn(with: GameCenterAuthProvider.getCredential())
        } catch {
            if let removed, let previous { try? await users.document(previous.uid).setData(removed) }
            throw error
        }
        if let previous, previous.uid != result.user.uid, previous.isAnonymous || deletingThisAccount {
            await deleteLeftBehind(previous)
        }
        return AccountUser(result.user)
    }

    func deleteGameCenterAccount() async throws {
        let side = try sideApp()
        let result = try await side.auth.signIn(with: GameCenterAuthProvider.getCredential())
        try await side.users.document(result.user.uid).delete()
        try await result.user.delete()
    }

    func unlink(_ provider: AccountProvider) async throws -> AccountUser {
        guard let current = auth.currentUser else { throw Self.nobody }
        return AccountUser(try await current.unlink(fromProvider: provider.rawValue))
    }

    func linkGoogle() async throws -> AccountUser {
        guard let current = auth.currentUser else { throw Self.nobody }
        let google = try await googleCredential()
        do {
            return AccountUser(try await current.link(with: google.credential).user)
        } catch let error as NSError where AuthErrorCode(rawValue: error.code) == .credentialAlreadyInUse {
            GIDSignIn.sharedInstance.signOut()
            throw AccountError.googleAccountInUse
        }
    }

    // MARK: - The player's document

    func document(of id: String) async throws -> [String: Any]? {
        let snapshot = try await users.document(id).getDocument()
        return snapshot.exists ? snapshot.data() : nil
    }

    func setDocument(_ fields: [String: Any], of id: String) async throws {
        try await users.document(id).setData(fields)
    }

    func updateDocument(_ fields: [String: Any], of id: String) async throws {
        try await users.document(id).updateData(fields)
    }

    func removeFields(_ names: [String], of id: String) async throws {
        try await users.document(id).updateData(
            Dictionary(uniqueKeysWithValues: names.map { ($0, FieldValue.delete()) }))
    }

    // MARK: - Helpers

    private static let nobody = AccountError.other("No one is signed in.")

    private var currentGuest: User? {
        auth.currentUser.flatMap { $0.isAnonymous ? $0 : nil }
    }

    /// Signs in with a provider. The guest this device was before is deleted: guests keep nothing.
    private func signIn(with credential: AuthCredential) async throws -> AccountUser {
        let guest = currentGuest
        let result = try await auth.signIn(with: credential)
        if let guest { await deleteLeftBehind(guest) }
        return AccountUser(result.user)
    }

    /// Deletes the user this device was before signing in to another. Takes the user as `sending`:
    /// Firebase's `User` is not marked safe to share, and `delete()` runs it off the main actor.
    private func deleteLeftBehind(_ user: sending User) async {
        do { try await user.delete() } catch { print("Error deleting the account left behind: \(error)") }
    }

    /// Asks Google who the player is, without signing in to Firebase.
    private func googleCredential() async throws -> (credential: AuthCredential, name: String?, photoURL: URL?) {
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            throw AccountError.other("No client ID found in Firebase configuration")
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        #if canImport(UIKit)
        guard let surface = UIApplication.shared.activeRootViewController else {
            throw AccountError.other("There is no root view controller")
        }
        #elseif os(macOS)
        guard let surface = NSApplication.shared.activeWindow else {
            throw AccountError.other("There is no active window")
        }
        #endif
        let google = try await GIDSignIn.sharedInstance.signIn(withPresenting: surface).user
        guard let idToken = google.idToken else { throw AccountError.other("ID token missing") }
        let credential = GoogleAuthProvider.credential(
            withIDToken: idToken.tokenString, accessToken: google.accessToken.tokenString)
        return (credential, google.profile?.name, google.profile?.imageURL(withDimension: 200))
    }

    /// The account that holds this device's Game Center player, looked at from a second Firebase
    /// app, so that the account signed in here stays signed in.
    private func gameCenterAccount() async throws -> HeldAccount {
        let side = try sideApp()
        let user = try await side.auth.signIn(with: GameCenterAuthProvider.getCredential()).user
        defer { try? side.auth.signOut() }
        let snapshot = try await side.users.document(user.uid).getDocument()
        return HeldAccount(
            id: user.uid, created: user.metadata.creationDate, document: snapshot.exists ? snapshot.data() : nil)
    }

    /// A second Firebase app, on the same project, for reaching an account other than the one
    /// signed in. Made the first time it is needed.
    private func sideApp() throws -> (auth: Auth, users: CollectionReference) {
        let name = "GameCenterSide"
        if FirebaseApp.app(name: name) == nil {
            guard let options = FirebaseApp.app()?.options else { throw AccountError.other("Firebase is not configured") }
            FirebaseApp.configure(name: name, options: options)
        }
        guard let app = FirebaseApp.app(name: name) else { throw AccountError.other("Firebase is not configured") }
        return (Auth.auth(app: app), Firestore.firestore(app: app).collection("users"))
    }
}

private extension AccountUser {
    init(_ user: User) {
        self.init(
            id: user.uid, isGuest: user.isAnonymous, email: user.email, name: user.displayName,
            photoURL: user.photoURL,
            providers: Set(user.providerData.compactMap { AccountProvider(rawValue: $0.providerID) }),
            created: user.metadata.creationDate)
    }
}
