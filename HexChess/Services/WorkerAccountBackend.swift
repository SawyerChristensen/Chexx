import Foundation

/// The live `AccountBackend`: the Hex Chess server, through `HexChessAPI`
/// (`docs/CLOUDFLARE_PLAN.md` §3 and §4.1).
///
/// The first sign-in of a launch carries the 1.x Firebase sign-in, while this device still has one
/// (`LegacySession`, §6.2): the server moves the device onto the player's 1.x account, and the app
/// is done with that sign-in, unless the server says to try again at the next launch. Done means
/// signed out of Firebase on production alone (`ServerLegacySession`).
@MainActor
final class WorkerAccountBackend: AccountBackend {
    private(set) var player: ServerPlayer?
    private let api: HexChessAPI
    private let legacy: any LegacySession

    init(api: HexChessAPI, legacy: any LegacySession) {
        self.api = api
        self.legacy = legacy
    }

    func signIn(_ proof: SignInProof) async throws -> SignInResult {
        let firebaseIdToken = await legacy.idToken()
        let answer: SignInAnswer
        do {
            do {
                answer = try await api.signIn(proof, legacy: firebaseIdToken)
            } catch ServerError.refused(status: 401, _) where firebaseIdToken != nil {
                // A 1.x sign-in the server cannot check must not keep the player out: without it.
                answer = try await api.signIn(proof)
            }
        } catch ServerError.refused(status: 404, error: "noAccount") {
            throw AccountError.noAccount
        } catch ServerError.refused(status: 401, _) {
            throw AccountError.other(String(localized: "That sign-in could not be checked. Try again."))
        }
        player = answer.player
        // Claimed, or nothing to bring: done with Firebase. Later: the next launch sends it again.
        if let claim = answer.legacy, claim != .later { legacy.finish() }
        return SignInResult(player: answer.player, happened: answer.happened, legacy: answer.legacy)
    }

    func link(_ proof: SignInProof) async throws -> SignInResult {
        let answer: LinkAnswer
        do {
            answer = try await api.link(proof)
        } catch ServerError.refused(status: 409, error: "anotherPlayer") {
            throw AccountError.anotherPlayer
        } catch ServerError.refused(status: 401, error: "badProof") {
            throw AccountError.other(String(localized: "That sign-in could not be checked. Try again."))
        }
        player = answer.player
        return SignInResult(player: answer.player, happened: answer.happened)
    }

    func refresh() async throws -> ServerPlayer {
        let fresh: ServerPlayer = try await api.get("me")
        player = fresh
        return fresh
    }

    func update(name: String?, country: String?) async throws {
        player = try await api.send("PATCH", "me", json: ProfileChange(name: name, country: country)) as ServerPlayer
    }

    func setAvatar(_ jpeg: Data) async throws {
        try await api.send("PUT", "me/avatar", data: jpeg, contentType: "image/jpeg")
        _ = try await refresh()
    }

    func report(_ achievements: AchievementReport) async throws {
        let kept: AchievementsAnswer = try await api.send("POST", "me/achievements", json: achievements)
        player?.achievements = kept.achievements
        player?.progress = kept.progress
    }

    func setDevice(_ token: String, turnNotifications: Bool) async throws {
        #if DEBUG
        let sandbox = true // A build run from Xcode gets its token from APNs' sandbox.
        #else
        let sandbox = false
        #endif
        try await api.send("PUT", "me/devices/\(token)",
                           json: DeviceRequest(kind: "apns", sandbox: sandbox, turns: turnNotifications))
    }

    func signOut() async throws {
        try api.forgetDevice()
        player = nil
        _ = try await signIn(.device)
    }

    func deleteAccount() async throws {
        try await api.send("DELETE", "me")
        try api.forgetDevice()
        player = nil
        _ = try await signIn(.device)
    }
}
