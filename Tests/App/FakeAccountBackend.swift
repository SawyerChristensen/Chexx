import Foundation
@testable import HexChess

/// A server that answers each sign-in as the test says, and remembers what it was asked.
///
/// The merge rules for one player's two accounts are the server's, and its own tests cover them
/// (`Backend/cloudflare/test/unit/accounts.test.ts`); here only the app's half is under test: what it
/// sends, and what it makes of the answer.
@MainActor
final class FakeAccountBackend: AccountBackend {
    private(set) var player: ServerPlayer?
    /// What a sign-in with a proof other than the device's answers. The device's own signs in
    /// whoever is here, or a new guest.
    var answer: (SignInProof) throws -> SignInResult = { _ in throw AccountError.other("not in this test") }
    /// What linking answers.
    var linking: (SignInProof) throws -> SignInResult = { _ in throw AccountError.other("not in this test") }
    private(set) var proofs: [SignInProof] = []
    private(set) var links: [SignInProof] = []
    private(set) var updates: [(name: String?, country: String?)] = []
    private(set) var avatars: [Data] = []
    private(set) var reports: [AchievementReport] = []
    /// What the server keeps of the progress after a report.
    var keeping: (AchievementProgress, AchievementReport) -> AchievementProgress = { $0.adding($1) }
    /// Each device told of, by token: whether it wants turn notifications. The last word.
    private(set) var devices: [String: Bool] = [:]
    private(set) var signOuts = 0
    private(set) var deletions = 0
    private var guests = 0

    init(player: ServerPlayer? = nil) {
        self.player = player
    }

    func newGuest() -> ServerPlayer {
        guests += 1
        return ServerPlayer(id: "guest\(guests)")
    }

    func signIn(_ proof: SignInProof) async throws -> SignInResult {
        proofs.append(proof)
        let result: SignInResult
        if proof == .device {
            result = player.map { SignInResult(player: $0, happened: .signedIn) }
                ?? SignInResult(player: newGuest(), happened: .new)
        } else {
            result = try answer(proof)
        }
        player = result.player
        return result
    }

    func link(_ proof: SignInProof) async throws -> SignInResult {
        links.append(proof)
        let result = try linking(proof)
        player = result.player
        return result
    }

    func refresh() async throws -> ServerPlayer {
        guard let player else { throw AccountError.other("nobody") }
        return player
    }

    func update(name: String?, country: String?) async throws {
        updates.append((name, country))
        if let name { player?.name = name }
        if let country { player?.country = country }
    }

    func setAvatar(_ jpeg: Data) async throws {
        avatars.append(jpeg)
        player?.avatar = "v\(avatars.count)"
    }

    func report(_ achievements: AchievementReport) async throws -> AchievementProgress {
        reports.append(achievements)
        for id in achievements.unlocked { player?.achievements[id] = true }
        let kept = keeping(player?.progress ?? AchievementProgress(), achievements)
        player?.progress = kept
        return kept
    }

    func setDevice(_ token: String, turnNotifications: Bool) async throws {
        devices[token] = turnNotifications
    }

    func signOut() async throws {
        signOuts += 1
        player = newGuest()
    }

    func deleteAccount() async throws {
        deletions += 1
        player = newGuest()
    }
}

extension ServerPlayer {
    /// A 1.x player, or one signed in with Game Center.
    static func signedIn(_ id: String, name: String, elo: Int = 1000, country: String = "",
                         _ providers: Set<AccountProvider>, photoURL: URL? = nil) -> ServerPlayer {
        ServerPlayer(id: id, name: name, country: country, elo: elo, providers: providers, photoURL: photoURL)
    }
}
