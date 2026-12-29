import AuthenticationServices
import CryptoKit
import Foundation

/// The player on this device: who the server knows them as, and the profile the app shows.
///
/// There is one, built by `AppComposition`. Everyone has an account on the server, a guest too
/// (`docs/CLOUDFLARE_PLAN.md` §3.1): at launch the device signs in with its own secret, as its guest
/// or whoever it was signed in as. The profile is kept in user defaults too, under 1.x's keys, so
/// that it shows at once and without a network; the server's copy wins when it comes. Everything
/// that reaches the server goes through an `AccountBackend`.
///
/// From 2.0 on, a player with Game Center is signed in with it (`adoptGameCenter`, in
/// `Account+GameCenter`); the server decides what becomes of the account here.
@MainActor
final class Account: ObservableObject {
    /// Not a guest: a Game Center player, or a 1.x account signed in with Apple, Google or email.
    @Published private(set) var isLoggedIn: Bool {
        didSet { defaults.set(isLoggedIn, for: .isLoggedIn) }
    }
    /// The ways into the account: Game Center, and Google for Android, say.
    @Published private(set) var providers: Set<AccountProvider> = []
    @Published private(set) var displayName = ""
    /// The picture of the Google account linked, shown ahead of Game Center's (`picture`).
    @Published private(set) var profileImageURL: URL?
    /// A country code, such as "PL", or empty.
    @Published private(set) var country = ""
    @Published private(set) var elo = Elo.start
    /// Shown on the profile page: what went wrong signing in or linking.
    @Published var errorMessage = ""

    /// Called when this device's player leaves it: what was earned here goes with them.
    var onSignOut: () -> Void = {}

    // Not private, for `Account+GameCenter`. Nothing else uses them.
    let backend: any AccountBackend
    let defaults: UserDefaults
    /// Google's sign-in sheet, handing back the ID token the server checks. Offline, it says so.
    private let googleIDToken: () async throws -> String
    /// Loads a picture from its link and makes it small for games nearby (`NearbyPhoto`). Offline,
    /// nothing.
    let smallPicture: (URL) async -> Data?
    /// The Google picture being made small now, so that each is loaded once.
    var loadingPicture: URL?
    /// The flag a signed-in player starts with (`Country.ofDevice`).
    private let deviceCountry: String?
    /// The launch's sign-in with the device's secret, which every later sign-in waits for.
    private(set) var launchSignIn: Task<Void, Never>?
    /// Set while `adoptGameCenter` runs, so that GameKit saying so twice does not run it twice.
    var isMovingToGameCenter = false
    /// The Game Center player this account was signed in with this launch.
    var gameCenterPlayer: GameCenterPlayer?
    private var appleNonce: String?

    init(backend: any AccountBackend, defaults: UserDefaults = .standard, deviceCountry: String? = nil,
         googleIDToken: @escaping () async throws -> String = { throw AccountError.other("Signing in needs the internet.") },
         smallPicture: @escaping (URL) async -> Data? = { _ in nil }) {
        self.backend = backend
        self.defaults = defaults
        self.deviceCountry = deviceCountry
        self.googleIDToken = googleIDToken
        self.smallPicture = smallPicture
        isLoggedIn = defaults.bool(for: .isLoggedIn)
        if isLoggedIn { loadFromDevice() }
        launchSignIn = Task { await signInOnLaunch() }
    }

    /// Signed in with Game Center, which is then the way to sign out too.
    var isGameCenterAccount: Bool { providers.contains(.gameCenter) || providers.contains(.dev) }

    var hasGoogle: Bool { providers.contains(.google) }

    // MARK: - The profile

    /// The name the player chose, on the profile page. A Game Center player has no say: the server
    /// names them after their Game Center alias at each sign-in.
    func rename(to name: String) {
        guard !name.isEmpty, name != displayName else { return }
        displayName = name
        defaults.set(name, for: .displayName)
        change { try await $0.update(name: name, country: nil) }
    }

    func setCountry(_ code: String) {
        guard !code.isEmpty, code != country else { return }
        country = code
        defaults.set(code, for: .country)
        change { try await $0.update(name: nil, country: code) }
    }

    /// The player's Game Center photo, a small square JPEG, which the leaderboard and their
    /// opponents show beside their name. Put up only when it differs from the one the server has.
    func setAvatar(_ jpeg: Data) {
        let digest = SHA256.hash(data: jpeg).map { String(format: "%02x", $0) }.joined()
        Task {
            await launchSignIn?.value
            guard backend.player?.avatar == nil || defaults.string(for: .avatar) != digest else { return }
            do {
                try await backend.setAvatar(jpeg)
                defaults.set(digest, for: .avatar)
            } catch {
                print("Error putting the photo up: \(error.localizedDescription)")
            }
        }
    }

    /// The token Apple gives this device for push notifications, at every launch.
    func setDeviceToken(_ token: String) {
        defaults.set(token, for: .deviceToken)
        syncTurnNotifications()
    }

    /// Makes the server match Settings ▸ Online Turn Notification for this device
    /// (`docs/CLOUDFLARE_PLAN.md` §7.4). Each device has its own row there, so another of the
    /// player's phones keeps its own choice. Also runs at every launch, and on every sign-in,
    /// which mends a change that failed for want of a network.
    @discardableResult
    func syncTurnNotifications() -> Task<Void, Never>? {
        guard let token = defaults.string(for: .deviceToken) else { return nil }
        return Task {
            await launchSignIn?.value
            let isOn = defaults.bool(for: .playerTurnNotifEnabled)
            do { try await backend.setDevice(token, turnNotifications: isOn) } catch {
                print("Error updating the turn notifications: \(error.localizedDescription)")
            }
        }
    }

    /// What the server keeps of the player's achievements; nil without a network.
    func earnings() async -> ServerPlayer? {
        await launchSignIn?.value
        do { return try await backend.refresh() } catch {
            print("Error loading the player's achievements: \(error.localizedDescription)")
            return nil
        }
    }

    /// Adds to the achievements the server keeps. `kept` hears the progress it has after, if it
    /// answers.
    func report(_ achievements: AchievementReport, kept: @escaping @MainActor (AchievementProgress) -> Void = { _ in }) {
        change { kept(try await $0.report(achievements)) }
    }

    /// The profile as the server has it now.
    func loadFromServer() async {
        await launchSignIn?.value
        do { adopt(try await backend.refresh()) } catch {
            print("Error loading the profile: \(error.localizedDescription)")
        }
    }

    // MARK: - Signing in

    /// A 1.x player coming back with Google lands on their 1.x account.
    @discardableResult
    func signInWithGoogle() async -> Bool {
        do {
            let token = try await googleIDToken()
            await signIn(.google(idToken: token))
            return isLoggedIn
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
    }

    /// Asks for a nonce that ties Apple's answer to this request.
    func signInWithAppleRequest(_ request: ASAuthorizationAppleIDRequest) {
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
            Task { await signIn(.apple(identityToken: token, nonce: nonce)) }
        }
    }

    /// Adds a Google account to this one, so that the player can sign in to it on Android. A
    /// Google account that has a Hex Chess account already is the same person's: the server makes
    /// the two one.
    func linkGoogle() async {
        do {
            let token = try await googleIDToken()
            let result = try await backend.link(.google(idToken: token))
            errorMessage = ""
            adopt(result.player)
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    // MARK: - Signing out

    /// For a 1.x account not on Game Center: the device becomes a new guest.
    func signOut() {
        Task {
            do { try await backend.signOut() } catch {
                errorMessage = Self.message(for: error)
                return
            }
            forget()
            if let player = backend.player { adopt(player) }
        }
    }

    /// Deletes the account on the server, and forgets the player here.
    func deleteAccount() {
        Task {
            do { try await backend.deleteAccount() } catch {
                errorMessage = Self.message(for: error)
                return
            }
            forget()
            if let player = backend.player { adopt(player) }
        }
    }

    // MARK: - Helpers (not private, for `Account+GameCenter`)

    /// Signs in with `proof`, after the launch's sign-in, and adopts the answer.
    func signIn(_ proof: SignInProof) async {
        await launchSignIn?.value
        do {
            adopt(try await backend.signIn(proof))
        } catch {
            errorMessage = Self.message(for: error)
        }
    }

    /// Takes what the server answered: a device that moved to another account forgets what the
    /// one before had earned here.
    func adopt(_ result: SignInResult) {
        if result.happened == .switched, isLoggedIn { forget() }
        errorMessage = ""
        adopt(result.player)
        syncTurnNotifications()
    }

    func adopt(_ player: ServerPlayer) {
        isLoggedIn = !player.isGuest
        providers = player.providers
        displayName = player.name
        country = player.country
        profileImageURL = player.photoURL
        elo = player.elo ?? Elo.start
        saveToDevice()
        keepGooglePicture()
        // A player who has chosen no flag starts with the device's. Not a guest, whose profile has
        // nowhere to change it.
        if isLoggedIn, country.isEmpty, let deviceCountry { setCountry(deviceCountry) }
    }

    /// Forgets the player on this device, and with `onSignOut`, what they earned here.
    func forget() {
        isLoggedIn = false
        providers = []
        profileImageURL = nil
        displayName = ""
        country = ""
        elo = Elo.start
        gameCenterPlayer = nil
        let keys: [SettingsKey] = [
            .isLoggedIn, .email, .displayName, .profileImageURL, .country, .eloScore, .gameCenterPlayerID, .avatar,
            .nearbyGooglePhoto, .nearbyGooglePhotoURL,
        ]
        for key in keys { defaults.removeObject(for: key) }
        onSignOut()
    }

    private func signInOnLaunch() async {
        do { adopt(try await backend.signIn(.device)) } catch {
            // Offline: the profile kept on the device stands until the next launch.
            print("Signing in at launch failed: \(error.localizedDescription)")
        }
    }

    private func loadFromDevice() {
        displayName = defaults.string(for: .displayName) ?? ""
        profileImageURL = defaults.string(for: .profileImageURL).flatMap(URL.init(string:))
        country = defaults.string(for: .country) ?? ""
        elo = defaults.object(forKey: SettingsKey.eloScore.rawValue) as? Int ?? Elo.start
    }

    private func saveToDevice() {
        defaults.set(displayName, for: .displayName)
        defaults.set(country, for: .country)
        defaults.set(elo, for: .eloScore)
        defaults.set(profileImageURL?.absoluteString, for: .profileImageURL)
    }

    /// Sends a change once the launch's sign-in is done.
    private func change(_ request: @escaping @MainActor (any AccountBackend) async throws -> Void) {
        Task {
            await launchSignIn?.value
            do { try await request(backend) } catch {
                print("Error updating the account: \(error.localizedDescription)")
            }
        }
    }

    private static func message(for error: Error) -> String {
        if let error = error as? AccountError { return error.message }
        if let error = error as? ServerError, let message = error.message { return message }
        return error.localizedDescription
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
    var playerID: String? { backend.player?.id }

    func signedIn() async -> String? {
        await launchSignIn?.value
        return playerID
    }

    var isGuest: Bool { backend.player?.isGuest ?? !isLoggedIn }

    func ratingChanged(to elo: Int) {
        self.elo = elo
        defaults.set(elo, for: .eloScore)
    }
}
