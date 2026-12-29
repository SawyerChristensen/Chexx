import Foundation

/// A way into an account, as the server names it (`docs/CLOUDFLARE_PLAN.md` §3.1). The device's own
/// secret and the 1.x Firebase sign-in are ways in too, but the server keeps those to itself.
enum AccountProvider: String, Sendable, CaseIterable {
    /// How players sign in from 2.0 on, where Game Center is on.
    case gameCenter = "gamecenter"
    /// Kept for Android, which reaches the same account through it.
    case google
    /// For a 1.x player without Game Center. The server takes it off an account that gets Game
    /// Center.
    case apple
    /// Android's Game Center.
    case playGames = "playgames"
    /// A made-up player, which only a server on the Mac allows (`-devPlayer`). Counts as Game Center.
    case dev
}

/// The player signed in on this device, as the server sees them (`GET /v1/me`).
struct ServerPlayer: Equatable, Sendable {
    let id: String
    var name: String
    /// A region code such as "PL", or empty.
    var country: String
    /// Nil for a guest, who has no rating.
    var elo: Int?
    /// The ways in the player knows of.
    var providers: Set<AccountProvider>
    /// The version of their photo on the server, nil without one.
    var avatar: String?
    /// The Google account's picture, kept as a link: 1.x's, or the one linked since.
    var photoURL: URL?
    var achievements: [String: Bool]
    var progress: AchievementProgress
    /// When the account was made. Nil when the server does not say.
    var created: Date?

    var isGuest: Bool { elo == nil }

    init(id: String, name: String = "", country: String = "", elo: Int? = nil,
         providers: Set<AccountProvider> = [], avatar: String? = nil, photoURL: URL? = nil,
         achievements: [String: Bool] = [:], progress: AchievementProgress = AchievementProgress(),
         created: Date? = nil) {
        self.id = id
        self.name = name
        self.country = country
        self.elo = elo
        self.providers = providers
        self.avatar = avatar
        self.photoURL = photoURL
        self.achievements = achievements
        self.progress = progress
        self.created = created
    }
}

/// The achievements that count across games (`AchievementManager`), as the server keeps them.
struct AchievementProgress: Equatable, Sendable, Codable {
    var totalWins: Int?
    var winningOpenings: [String]?
    /// The server's answer only: the wins each device has reported as its own (`WinTally`), by the
    /// tally's id. They are in `totalWins`.
    var tallies: [String: Int]?
}

/// The games won on this device by the player signed in, which the server adds to those won on
/// their others. The id is made up, and a new one whenever the device starts counting again.
struct WinTally: Equatable, Sendable, Codable {
    var id: String
    var wins: Int
}

/// What the device sends the server to say who the player is (`POST /v1/session`).
enum SignInProof: Equatable, Sendable {
    /// This device's secret alone: its guest, or whoever is signed in on it.
    case device
    case gameCenter(GameCenterProof)
    /// The identity token Apple handed the app, and the raw nonce whose SHA-256 the request carried.
    case apple(identityToken: String, nonce: String)
    case google(idToken: String)
    /// A made-up player, for a server on the Mac (`-devPlayer`).
    case dev(name: String)
}

/// GameKit's identity-verification signature, which the server checks against Apple's certificate.
struct GameCenterProof: Equatable, Sendable {
    let publicKeyURL: String
    /// Base64.
    let signature: String
    /// Base64.
    let salt: String
    /// Milliseconds since 1970.
    let timestamp: UInt64
    let teamPlayerID: String
    let bundleID: String
    /// The player's Game Center alias, which a Game Center account goes by.
    let displayName: String
}

/// What a sign-in or a link did (`docs/CLOUDFLARE_PLAN.md` §3.4).
enum SignInHappening: String, Sendable, Decodable {
    /// Into the account the device was on already.
    case signedIn
    /// A new account.
    case new
    /// The way in was added to the account here.
    case linked
    /// The device moved to another account.
    case switched
    /// Two accounts of one player's became one.
    case merged
}

/// What became of the 1.x Firebase sign-in sent with a sign-in (`docs/CLOUDFLARE_PLAN.md` §6.2).
enum LegacyClaim: String, Sendable, Decodable {
    /// The device is on the 1.x account now: sign out of Firebase.
    case claimed
    /// 1.x has nothing of this player's to bring: sign out of Firebase too.
    case none
    /// Firestore could not be read just then: keep the Firebase sign-in, and send it again at the
    /// next launch.
    case later
}

struct SignInResult: Equatable, Sendable {
    let player: ServerPlayer
    let happened: SignInHappening
    /// Only when the sign-in carried the 1.x sign-in.
    var legacy: LegacyClaim?
}

/// Achievements to add to the server's (`POST /v1/me/achievements`). The server keeps the union
/// and the larger counts, and adds up the devices' tallies, so sending one twice is harmless.
struct AchievementReport: Equatable, Sendable, Encodable {
    var unlocked: [String]
    var progress: AchievementProgress
    var tally: WinTally?
}

enum AccountError: Error, Equatable {
    /// Apple or Google with no Hex Chess account: 2.0 makes no new accounts with either.
    case noAccount
    /// Linking a second Game Center player to one account.
    case anotherPlayer
    /// The provider's or the server's own message, shown as it is.
    case other(String)

    /// What the profile screen shows.
    var message: String {
        switch self {
        case .noAccount:
            return String(localized: "No Hex Chess account signs in with that. Sign in to Game Center instead.")
        case .anotherPlayer:
            return String(localized: "This account already has another Game Center player.")
        case .other(let message):
            return message
        }
    }
}

/// Who the server knows this device as, and the requests about them: the seam between `Account`
/// and the server.
///
/// `WorkerAccountBackend` is the live one. `OfflineAccountBackend` stands in under test.
@MainActor
protocol AccountBackend: AnyObject {
    /// Nil until the device has signed in, as a guest at least.
    var player: ServerPlayer? { get }

    /// Signs the device in with `proof`. The server applies the rules for two accounts of one
    /// person's, and says what it did.
    func signIn(_ proof: SignInProof) async throws -> SignInResult
    /// Adds a way in to the account signed in. One that leads to another account of the same
    /// person's folds the two into one.
    func link(_ proof: SignInProof) async throws -> SignInResult
    /// The player as the server has them now.
    func refresh() async throws -> ServerPlayer
    func update(name: String?, country: String?) async throws
    /// A JPEG, 64 KB at most.
    func setAvatar(_ jpeg: Data) async throws
    /// Answers with the progress the server keeps after it.
    func report(_ achievements: AchievementReport) async throws -> AchievementProgress
    /// Settings ▸ Online Turn Notification, for this device's push token.
    func setDevice(_ token: String, turnNotifications: Bool) async throws
    /// Forgets this device's way into the account; the device is a new guest after.
    func signOut() async throws
    /// Deletes the account on the server; the device is a new guest after.
    func deleteAccount() async throws
}

/// No server: one player for the whole launch, kept in memory. What the app runs on under UI test
/// and while it hosts the unit tests, so that no test reaches a server.
@MainActor
final class OfflineAccountBackend: AccountBackend {
    private(set) var player: ServerPlayer?
    /// The devices told of, by token: whether each wants turn notifications.
    private(set) var devices: [String: Bool] = [:]

    /// A guest, unless a UI test asks for a player signed in already (`AppEnvironment`).
    init(player: ServerPlayer = ServerPlayer(id: OfflineAccountBackend.newGuestID())) {
        self.player = player
    }

    func signIn(_ proof: SignInProof) async throws -> SignInResult {
        guard proof == .device, let player else { throw Self.offline }
        return SignInResult(player: player, happened: .signedIn)
    }

    func link(_ proof: SignInProof) async throws -> SignInResult { throw Self.offline }

    func refresh() async throws -> ServerPlayer {
        guard let player else { throw Self.offline }
        return player
    }

    func update(name: String?, country: String?) async throws {
        if let name { player?.name = name }
        if let country { player?.country = country }
    }

    func setAvatar(_ jpeg: Data) async throws {}

    func report(_ achievements: AchievementReport) async throws -> AchievementProgress {
        guard var player else { throw Self.offline }
        for id in achievements.unlocked { player.achievements[id] = true }
        player.progress = player.progress.adding(achievements)
        self.player = player
        return player.progress
    }

    func setDevice(_ token: String, turnNotifications: Bool) async throws {
        devices[token] = turnNotifications
    }

    func signOut() async throws { player = ServerPlayer(id: Self.newGuestID()) }

    func deleteAccount() async throws { player = ServerPlayer(id: Self.newGuestID()) }

    private static let offline = AccountError.other("Signing in needs the internet.")

    /// Shaped like the server's: 28 letters and digits.
    static func newGuestID() -> String {
        String(UUID().uuidString.filter(\.isLetter).prefix(8)) + UUID().uuidString.filter(\.isNumber).prefix(20)
    }
}

extension AchievementProgress {
    /// What the server keeps after `report`: the wins its device had not told of yet added to the
    /// others', or the larger count, and both sets of openings (`countingWins` in the server's
    /// `src/accounts/model.ts`).
    func adding(_ report: AchievementReport) -> AchievementProgress {
        var merged = self
        if let tally = report.tally, tally.wins > (tallies?[tally.id] ?? 0) {
            merged.totalWins = (totalWins ?? 0) + tally.wins - (tallies?[tally.id] ?? 0)
            merged.tallies = (tallies ?? [:]).merging([tally.id: tally.wins]) { $1 }
        }
        if let wins = report.progress.totalWins, wins > (merged.totalWins ?? 0) { merged.totalWins = wins }
        let openings = Set(winningOpenings ?? []).union(report.progress.winningOpenings ?? [])
        if openings != Set(winningOpenings ?? []) { merged.winningOpenings = openings.sorted() }
        return merged
    }

    /// What two devices know, or two accounts: every device's wins once, however many have heard of
    /// them, and of the wins in no tally the larger count, since the two may be the same games
    /// (`winsOfBoth` in the server's `src/accounts/model.ts`).
    func joined(with other: AchievementProgress) -> AchievementProgress {
        let all = (tallies ?? [:]).merging(other.tallies ?? [:], uniquingKeysWith: max)
        return AchievementProgress(
            totalWins: max(winsInNoTally, other.winsInNoTally) + all.values.reduce(0, +),
            winningOpenings: Set(winningOpenings ?? []).union(other.winningOpenings ?? []).sorted(),
            tallies: all)
    }

    private var winsInNoTally: Int { max(0, (totalWins ?? 0) - (tallies ?? [:]).values.reduce(0, +)) }
}
