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
        var user = try await signIn(with: credential)
        // The first name only, as 1.x shows it.
        let fullName = user.name ?? google.profile?.name ?? "Player"
        user.name = fullName.split(separator: " ").first.map(String.init) ?? "Player"
        user.photoURL = google.profile?.imageURL(withDimension: 200)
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

    func signIn(email: String, password: String) async throws -> AccountUser {
        let guest = currentGuest
        do {
            let result = try await auth.signIn(withEmail: email, password: password)
            await deleteGuest(guest)
            return AccountUser(result.user)
        } catch let error as NSError {
            switch AuthErrorCode(rawValue: error.code) {
            case .wrongPassword: throw AccountError.wrongPassword
            case .invalidEmail: throw AccountError.invalidEmail
            default: throw AccountError.other(error.localizedDescription)
            }
        }
    }

    func register(email: String, password: String) async throws -> AccountUser {
        let result = try await auth.createUser(withEmail: email, password: password)
        do {
            try await result.user.sendEmailVerification()
        } catch {
            print("Error sending verification email: \(error.localizedDescription)")
        }
        return AccountUser(result.user)
    }

    func sendVerificationEmail() async throws {
        try await auth.currentUser?.sendEmailVerification()
    }

    func reloadUser() async throws -> AccountUser? {
        try await auth.currentUser?.reload()
        return user
    }

    func sendPasswordReset(to email: String) async throws {
        try await auth.sendPasswordReset(withEmail: email)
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

    // MARK: - Helpers

    private var currentGuest: User? {
        auth.currentUser.flatMap { $0.isAnonymous ? $0 : nil }
    }

    /// Signs in with a provider. The guest this device was before is deleted: guests keep nothing.
    private func signIn(with credential: AuthCredential) async throws -> AccountUser {
        let guest = currentGuest
        let result = try await auth.signIn(with: credential)
        await deleteGuest(guest)
        return AccountUser(result.user)
    }

    /// Deletes the guest this device was before signing in. Takes the user as `sending`: Firebase's
    /// `User` is not marked safe to share, and `delete()` runs it off the main actor.
    private func deleteGuest(_ guest: sending User?) async {
        do { try await guest?.delete() } catch { print("Error deleting old anonymous user: \(error)") }
    }
}

private extension AccountUser {
    init(_ user: User) {
        self.init(id: user.uid, isGuest: user.isAnonymous, email: user.email,
                  isEmailVerified: user.isEmailVerified, name: user.displayName, photoURL: user.photoURL)
    }
}
