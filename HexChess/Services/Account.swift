import AuthenticationServices
import CryptoKit
import Foundation

/// The player on this device: who the server knows them as, and the profile the app shows.
///
/// There is one, built by `AppComposition`. The profile is kept in user defaults too, under 1.x's
/// keys, so that it shows at once and without a network; the server's copy wins when it comes.
/// Everything that reaches the server goes through an `AccountBackend`.
///
/// From 2.0 on, a player with Game Center is signed in with it, and their 1.x account moves over to
/// it the first time they open the app (`adoptGameCenter`, in `Account+GameCenter`).
@MainActor
final class Account: ObservableObject {
    /// Signed in with Game Center, Google or Apple (or, from 1.x, an email address). A guest is not.
    @Published private(set) var isLoggedIn: Bool {
        didSet { defaults.set(isLoggedIn, for: .isLoggedIn) }
    }
    /// The ways into the account: Game Center, and Google for Android, say.
    @Published private(set) var providers: Set<AccountProvider>
    @Published private(set) var email = ""
    @Published private(set) var displayName = ""
    @Published private(set) var profileImageURL: URL?
    /// A country code, such as "PL", or empty.
    @Published private(set) var country = ""
    @Published private(set) var elo = Elo.start
    /// Shown on the profile page: what went wrong signing in or linking.
    @Published var errorMessage = ""

    /// Called on signing out or deleting the account: what was earned here goes with the player.
    var onSignOut: () -> Void = {}

    // Not private, for `Account+GameCenter`. Nothing else uses them.
    let backend: any AccountBackend
    let defaults: UserDefaults
    /// The anonymous sign-in under way, which signing in to Game Center waits for.
    private(set) var guestSignIn: Task<Void, Never>?
    /// Set while `adoptGameCenter` runs, so that GameKit saying so twice does not run it twice.
    var isMovingToGameCenter = false
    /// The Game Center player this account is, once `adoptGameCenter` has seen them this launch:
    /// whose name it goes by (`takeGameCenterName`).
    var gameCenterPlayer: GameCenterPlayer?
    private var appleNonce: String?

    init(backend: any AccountBackend, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
        isLoggedIn = defaults.bool(for: .isLoggedIn)
        providers = backend.user?.providers ?? []
        if isLoggedIn {
            loadFromDevice()
            Task { await loadFromServer() }
        } else {
            // Everyone plays online as somebody, so someone who has not signed in is a guest.
            becomeGuest()
        }
    }

    /// Signed in with Game Center, which is then the way to sign out too.
    var isGameCenterAccount: Bool { providers.contains(.gameCenter) }

    var hasGoogle: Bool { providers.contains(.google) }

    // MARK: - The profile

    /// The name the player chose, on the profile page. A Game Center player has no say: they go by
    /// their Game Center name (`takeGameCenterName`).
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

    /// The player's Game Center photo, a small square JPEG, which the leaderboard shows beside their
    /// name. (Android puts the Play Games one in the same field.) A player without one gets an
    /// empty hexagon there, as does everyone who has not moved to Game Center.
    func setAvatar(_ jpeg: Data) {
        update("avatar", to: jpeg.base64EncodedString(), rememberedAs: .avatar)
    }

    /// The token Apple gives this device for push notifications.
    func setDeviceToken(_ token: String) {
        update("deviceToken", to: token, rememberedAs: .deviceToken)
    }

    /// The token Firebase Cloud Messaging gives this device, at every launch and whenever it
    /// changes. Kept on the device; on the server only while the player wants turn notifications.
    @discardableResult
    func setMessagingToken(_ token: String) -> Task<Void, Never>? {
        defaults.set(token, for: .fcmToken)
        return syncTurnNotifications()
    }

    /// Makes the server match Settings ▸ Online Turn Notification. The Cloud Function sends a
    /// player's "your move" notification to the `fcmToken` in their document: on, this device's
    /// token goes there; off, it comes out, and the server has nowhere to send one. Only this
    /// device's token comes out, since another of the player's devices may have put its own there
    /// since. Also runs at every launch (`setMessagingToken`), which mends a change that failed
    /// for want of a network.
    @discardableResult
    func syncTurnNotifications() -> Task<Void, Never>? {
        guard let id = backend.user?.id, let token = defaults.string(for: .fcmToken) else { return nil }
        let isOn = defaults.bool(for: .playerTurnNotifEnabled)
        return Task {
            do {
                if isOn {
                    try await backend.updateDocument(["fcmToken": token], of: id)
                } else if try await backend.document(of: id)?["fcmToken"] as? String == token {
                    try await backend.removeFields(["fcmToken"], of: id)
                }
            } catch {
                print("Error updating the turn notification token: \(error.localizedDescription)")
            }
        }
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

    /// Adds a Google account to this one, so that the player can sign in to it on Android.
    func linkGoogle() async {
        do {
            providers = try await backend.linkGoogle().providers
            errorMessage = ""
        } catch {
            errorMessage = Self.message(for: error)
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

    // MARK: - Helpers (not private, for `Account+GameCenter`)

    func signedIn(_ user: AccountUser) {
        isLoggedIn = true
        errorMessage = ""
        email = user.email ?? ""
        providers = user.providers
    }

    private func becomeGuest() {
        guard backend.user == nil else { return }
        guestSignIn = Task {
            do { try await backend.signInAsGuest() } catch { print("Anonymous sign-in failed: \(error)") }
            providers = backend.user?.providers ?? []
        }
    }

    /// Forgets the player on this device, and with `onSignOut`, what they earned here.
    func forget() {
        isLoggedIn = false
        providers = []
        email = ""
        profileImageURL = nil
        displayName = ""
        country = ""
        elo = Elo.start
        gameCenterPlayer = nil
        let keys: [SettingsKey] = [
            .isLoggedIn, .email, .displayName, .profileImageURL, .country, .eloScore, .gameCenterPlayerID, .avatar,
        ]
        for key in keys { defaults.removeObject(for: key) }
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
    /// Either way, a Game Center player's name is their Game Center name.
    func loadFromServer() async {
        guard let id = backend.user?.id else { return }
        do {
            if let fields = try await backend.document(of: id) {
                email = fields["email"] as? String ?? ""
                displayName = fields["displayName"] as? String ?? ""
                country = fields["country"] as? String ?? ""
                elo = fields["eloScore"] as? Int ?? Elo.start
                saveToDevice()
                takeGameCenterName()
            } else {
                if let gameCenterName { displayName = gameCenterName }
                var fields: [String: Any] = [
                    "email": email, "displayName": displayName, "country": country, "eloScore": elo,
                ]
                if let profileImageURL { fields["profileImageURL"] = profileImageURL.absoluteString }
                try await backend.setDocument(fields, of: id)
                saveToDevice()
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
