import Foundation
import HexChessCore
import Observation

/// Where online games begin: making a code, joining one, resuming, or being paired with a stranger.
/// Each gives an `OnlineMatch` for the game screen.
@MainActor
@Observable
final class OnlineLobby {
    /// Whether there is a game to offer to resume: one with an opponent, whom this device has seen
    /// join, or who was there when it was joined, found or opened. A game made here is not one
    /// until someone joins it (`OnlineMatch`), so a code made and walked away from never offers
    /// Resume, and one a friend joined stays offered (Sawyer, December 2026: Resume showed for a
    /// moment on leaving Host's page with a code). It changes as games are joined and ended.
    var hasGameToResume: Bool { services.lastGame.code != nil }

    /// The code of the game Host's page made and holds, until it is thrown away (`discard`).
    var hostedCode: String? { lastCode }

    @ObservationIgnored private let services: OnlineMatch.Services
    /// The last game this device made since launch. A new one leaves it on the server, as 1.x
    /// deleted it, so a game cannot be left waiting for ever.
    @ObservationIgnored private var lastCode: String?

    enum Failure: Error, Equatable {
        /// Nobody is signed in, not even as a guest: there is no network.
        case noPlayer
        /// No game has that code.
        case noSuchGame
        /// Someone else has already joined it.
        case gameIsFull
    }

    init(services: OnlineMatch.Services) {
        self.services = services
    }

    private var server: any OnlineServer { services.server }

    /// Who plays from this device, if anyone has signed in yet, even as a guest.
    var playerID: String? { services.player.playerID }

    /// The best-rated players, best first.
    func leaderboard() async throws -> [LeaderboardEntry] {
        try await server.leaderboard(limit: 100)
    }

    /// A player as the server knows them now, for a game opened from its link (`GameReplay`). Nil
    /// for nobody of that id, and where the server cannot be asked: no network, or nobody signed
    /// in here yet, not even as a guest.
    func profile(of playerID: String) async -> PlayerProfile? {
        guard await services.player.signedIn() != nil else { return nil }
        return try? await server.profile(of: playerID)
    }

    // MARK: - Starting a game

    /// A new game, waiting for someone to join with its code. Its maker plays Black.
    func create() async throws -> OnlineMatch {
        let me = try await currentPlayer()
        if let lastCode {
            self.lastCode = nil
            try? await server.leave(lastCode)
        }
        let game = try await server.create()
        lastCode = game.code
        // No game to resume yet: it becomes one when someone joins (`OnlineMatch`).
        return try started(game, me, isNewHere: true, remembers: false)
    }

    /// Takes the other seat of the game with this code, as White. The code of a game the player
    /// is in already carries on with it.
    func join(_ code: String) async throws -> OnlineMatch {
        let me = try await currentPlayer()
        guard !code.isEmpty else { throw Failure.noSuchGame }
        return try started(try await server.join(code.uppercased()), me)
    }

    /// The game this device was last in. One that is gone, or that this player is not in, is
    /// forgotten.
    func resume() async throws -> OnlineMatch {
        try await resume(isNewHere: false)
    }

    private func resume(isNewHere: Bool) async throws -> OnlineMatch {
        let me = try await currentPlayer()
        guard let code = services.lastGame.code else { throw Failure.noSuchGame }
        guard let game = try await server.game(code), game.side(of: me) != nil else {
            forget()
            throw Failure.noSuchGame
        }
        return try started(game, me, isNewHere: isNewHere)
    }

    /// Waits until the server pairs this player with someone, then opens that game. Cancelling
    /// the task leaves the queue. `onWaiting` hears what to expect, unless someone is there at once.
    func findRandomMatch(
        onWaiting: @escaping @MainActor (MatchOutlook) -> Void = { _ in }
    ) async throws -> OnlineMatch {
        _ = try await currentPlayer()
        let code = try await server.findMatch(onWaiting: onWaiting)
        try Task.checkCancellation()
        services.lastGame.code = code
        return try await resume()
    }

    /// A game made with `create()` that is not going to be played after all.
    func discard(_ match: OnlineMatch) {
        match.leave()
        if lastCode == match.code { lastCode = nil }
    }

    /// Opens the game a notification was about.
    func open(_ code: String) async throws -> OnlineMatch {
        let isNewHere = services.lastGame.code != code
        services.lastGame.code = code
        return try await resume(isNewHere: isNewHere)
    }

    // MARK: - Helpers

    /// - Parameters:
    ///   - isNewHere: the game is not the one this device was last in; nil to see for itself. The
    ///     game a device was last in is forgotten when it ends on that device's screen, so one
    ///     still remembered has an end its player has not been shown.
    ///   - remembers: it is now the game this device was last in, to resume.
    private func started(
        _ game: OnlineGame, _ me: String, isNewHere: Bool? = nil, remembers: Bool = true
    ) throws -> OnlineMatch {
        let isNewHere = isNewHere ?? (services.lastGame.code != game.code)
        guard let match = OnlineMatch(game: game, playerID: me, services: services, isNewHere: isNewHere) else {
            throw Failure.noSuchGame
        }
        if remembers { services.lastGame.code = game.code }
        return match
    }

    private func forget() {
        services.lastGame.code = nil
    }

    private func currentPlayer() async throws -> String {
        guard let id = await services.player.signedIn() else { throw Failure.noPlayer }
        return id
    }
}
