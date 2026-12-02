import AuthenticationServices
import CryptoKit
import Foundation
import HexChessKit

/// The player on this device: who the server knows them as, and the profile the app shows.
///
/// There is one, built by `AppComposition`. The profile is kept in user defaults too, under 1.x's
/// keys, so that it shows at once and without a network; the server's copy wins when it comes.
/// Everything that reaches the server goes through an `AccountBackend`.
@MainActor
final class Account: ObservableObject {
    /// Signed in with Google, Apple or an email address. A guest is not.
    @Published private(set) var isLoggedIn: Bool {
        didSet { defaults.set(isLoggedIn, for: .isLoggedIn) }
    }
    /// Also what the sign-in form types into.
    @Published var email = ""
    @Published private(set) var displayName = ""
    @Published private(set) var profileImageURL: URL?
    /// A country code, such as "PL", or empty.
    @Published private(set) var country = ""
    @Published private(set) var elo = Elo.start
    /// Only an email address can be unverified: the other providers check ownership themselves.
    @Published private(set) var isEmailVerified = true
    /// Shown on the sign-in form: what went wrong, or what was just sent.
    @Published var errorMessage = ""

    /// Called on signing out or deleting the account: what was earned here goes with the player.
    var onSignOut: () -> Void = {}

    private let backend: any AccountBackend
    private let defaults: UserDefaults
    private var appleNonce: String?

    init(backend: any AccountBackend, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
        isLoggedIn = defaults.bool(for: .isLoggedIn)
        if isLoggedIn {
            loadFromDevice()
            isEmailVerified = backend.user?.isEmailVerified ?? true
            Task { await loadFromServer() }
        } else {
            // Everyone plays online as somebody, so someone who has not signed in is a guest.
            becomeGuest()
        }
    }

    // MARK: - The profile

    func rename(to name: String) {
        guard backend.user != nil, !name.isEmpty else { return }
        displayName = name
        update("displayName", to: name, rememberedAs: .displayName)
    }

    func setCountry(_ code: String) {
        guard !code.isEmpty else { return }
        country = code
        update("country", to: code, rememberedAs: .country)
    }

    /// Put on the server only for a player with no photo from Google, so that opponents see some
    /// face.
    func setGameCenterPhoto(base64: String) {
        update("gameCenterPhotoBase64", to: base64, rememberedAs: .gameCenterPhotoBase64)
    }

    /// The token Apple gives this device for push notifications.
    func setDeviceToken(_ token: String) {
        update("deviceToken", to: token, rememberedAs: .deviceToken)
    }

    /// The token Firebase Cloud Messaging gives this device, which the Cloud Functions send to.
    func setMessagingToken(_ token: String) {
        update("fcmToken", to: token, rememberedAs: .fcmToken)
    }

    /// The signed-in player's document as the server has it. Nil for nobody, or on failure.
    func document() async -> [String: Any]? {
        guard let id = backend.user?.id else { return nil }
        do {
            return try await backend.document(of: id)
        } catch {
            print("Error loading the player's document: \(error.localizedDescription)")
            return nil
        }
    }

    /// Changes fields of the signed-in player's document; a dotted key reaches into a map.
    func updateDocument(_ fields: [String: Any]) {
        guard let id = backend.user?.id else { return }
        Task {
            do { try await backend.updateDocument(fields, of: id) } catch {
                print("Error updating the player's document: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Signing in

    @discardableResult
    func signInWithGoogle() async -> Bool {
        do {
            let user = try await backend.signInWithGoogle()
            signedIn(user)
            displayName = user.name ?? "Player"
            profileImageURL = user.photoURL
            if let url = user.photoURL {
                defaults.set(url.absoluteString, for: .profileImageURL)
            } else {
                defaults.removeObject(for: .profileImageURL)
            }
            await loadFromServer()
            return true
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    /// Asks for the name, and for a nonce that ties Apple's answer to this request.
    func signInWithAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
        request.requestedScopes = [.fullName]
        let nonce = Self.randomNonce()
        appleNonce = nonce
        request.nonce = Self.sha256(nonce)
    }

    func signInWithAppleCompletion(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let failure):
            errorMessage = failure.localizedDescription
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let nonce = appleNonce,
                  let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                print("Unable to read the identity token Apple sent.")
                return
            }
            Task {
                do {
                    let user = try await backend.signInWithApple(
                        idToken: token, nonce: nonce, givenName: credential.fullName?.givenName)
                    signedIn(user)
                    if let name = user.name { displayName = name }
                    await loadFromServer()
                } catch {
                    print("Error authenticating: \(error.localizedDescription)")
                }
            }
        }
    }

    /// Signs in, or, for an address the server does not know, makes an account with it.
    func signIn(email: String, password: String) {
        Task {
            do {
                signedIn(try await backend.signIn(email: email, password: password))
                displayName = self.email
                await loadFromServer()
            } catch let error as AccountError where error == .wrongPassword || error == .invalidEmail {
                errorMessage = error.message
            } catch {
                // 1.x's rule: any other failure is taken for an address it does not know yet.
                register(email: email, password: password)
            }
        }
    }

    func register(email: String, password: String) {
        Task {
            do {
                signedIn(try await backend.register(email: email, password: password))
                displayName = self.email
                await loadFromServer()
            } catch {
                errorMessage = Self.message(for: error)
            }
        }
    }

    func resendEmailVerification() {
        Task {
            do {
                try await backend.sendVerificationEmail()
                errorMessage = "Verification email sent!"
            } catch {
                errorMessage = "Failed to send verification email: \(Self.message(for: error))"
            }
        }
    }

    /// Verifying happens in a mail client, away from the app, so the app asks again.
    func refreshEmailVerification() {
        Task {
            do {
                if let user = try await backend.reloadUser() { isEmailVerified = user.isEmailVerified }
            } catch {
                print("Error reloading user for email verification status: \(error.localizedDescription)")
            }
        }
    }

    func sendPasswordReset(email: String) {
        Task {
            do {
                try await backend.sendPasswordReset(to: email)
                errorMessage = "Password reset email sent!"
            } catch {
                errorMessage = "Failed to send password reset: \(Self.message(for: error))"
            }
        }
    }

    // MARK: - Signing out

    func signOut() {
        do {
            try backend.signOut()
        } catch {
            errorMessage = Self.message(for: error)
            return
        }
        forget()
        becomeGuest()
    }

    /// Deletes the player's document and their account, and forgets them here.
    func deleteAccount() {
        forget()
        Task {
            do { try await backend.deleteUser() } catch {
                print("Error deleting the account: \(error.localizedDescription)")
            }
            becomeGuest()
        }
    }

    // MARK: - Helpers

    private func signedIn(_ user: AccountUser) {
        isLoggedIn = true
        errorMessage = ""
        email = user.email ?? ""
        isEmailVerified = user.isEmailVerified
    }

    private func becomeGuest() {
        guard backend.user == nil else { return }
        Task {
            do { try await backend.signInAsGuest() } catch { print("Anonymous sign-in failed: \(error)") }
        }
    }

    private func forget() {
        isLoggedIn = false
        email = ""
        profileImageURL = nil
        displayName = ""
        country = ""
        elo = Elo.start
        isEmailVerified = true
        for key in [SettingsKey.isLoggedIn, .email, .displayName, .profileImageURL, .country, .eloScore] {
            defaults.removeObject(for: key)
        }
        onSignOut()
    }

    private func loadFromDevice() {
        email = defaults.string(for: .email) ?? ""
        displayName = defaults.string(for: .displayName) ?? ""
        profileImageURL = defaults.string(for: .profileImageURL).flatMap(URL.init(string:))
        country = defaults.string(for: .country) ?? ""
        elo = defaults.object(forKey: SettingsKey.eloScore.rawValue) as? Int ?? Elo.start
    }

    private func saveToDevice() {
        defaults.set(email, for: .email)
        defaults.set(displayName, for: .displayName)
        defaults.set(country, for: .country)
        defaults.set(elo, for: .eloScore)
    }

    /// The server's copy of the profile; or, for a player it has none for, this one written there.
    private func loadFromServer() async {
        guard let id = backend.user?.id else { return }
        do {
            if let fields = try await backend.document(of: id) {
                email = fields["email"] as? String ?? ""
                displayName = fields["displayName"] as? String ?? ""
                country = fields["country"] as? String ?? ""
                elo = fields["eloScore"] as? Int ?? Elo.start
                saveToDevice()
            } else {
                var fields: [String: Any] = [
                    "email": email, "displayName": displayName, "country": country, "eloScore": elo,
                ]
                if let profileImageURL { fields["profileImageURL"] = profileImageURL.absoluteString }
                try await backend.setDocument(fields, of: id)
            }
        } catch {
            print("Error loading user data: \(error.localizedDescription)")
        }
    }

    /// Writes one field of the player's document, unless this device knows it is there already.
    private func update(_ field: String, to value: String, rememberedAs key: SettingsKey) {
        guard let id = backend.user?.id, defaults.string(for: key) != value else { return }
        Task {
            do {
                try await backend.updateDocument([field: value], of: id)
                defaults.set(value, for: key)
            } catch {
                print("Error updating \(field): \(error.localizedDescription)")
            }
        }
    }

    private static func message(for error: Error) -> String {
        (error as? AccountError)?.message ?? error.localizedDescription
    }

    private static func randomNonce(length: Int = 32) -> String {
        let charset = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in charset.randomElement(using: &generator)! })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

extension Account: OnlinePlayer {
    var playerID: String? { backend.user?.id }

    var isGuest: Bool { backend.user?.isGuest ?? true }

    func ratingChanged(to elo: Int) {
        self.elo = elo
        defaults.set(elo, for: .eloScore)
    }
}
