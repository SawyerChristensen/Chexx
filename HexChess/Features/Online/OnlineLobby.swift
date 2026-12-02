import Foundation
import HexChessCore
import Observation

/// Where online games begin: making a code, joining one, resuming, or being paired with a stranger.
/// Each gives an `OnlineMatch` for the game screen.
@MainActor
@Observable
final class OnlineLobby {
    /// Whether there is a game to offer to resume. It changes as games are made, left and ended.
    var hasGameToResume: Bool { services.lastGame.code != nil }

    @ObservationIgnored private let services: OnlineMatch.Services
    /// The last game this device was in since launch. A new game replaces it on the server, as
    /// it did in 1.x, so a game cannot be left waiting for ever.
    @ObservationIgnored private var lastCode: String?

    enum Failure: Error, Equatable {
        /// Nobody is signed in, not even as a guest: there is no network.
        case noPlayer
        case codesTaken
        /// No game has that code, or it is one this version cannot play.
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

    // MARK: - Starting a game

    /// A new game, waiting for someone to join with its code. Its maker plays Black.
    func create() async throws -> OnlineMatch {
        let me = try currentPlayer()
        if let lastCode {
            self.lastCode = nil
            try? await server.delete(lastCode)
        }
        let game = OnlineGameDocument(creator: me, elo: await elo(of: me))
        for _ in 0..<5 {
            let code = Self.newCode()
            guard try await server.create(game, code: code) else { continue }
            return started(code, game, me)
        }
        throw Failure.codesTaken
    }

    /// Takes the other seat of the game with this code, as White.
    func join(_ code: String) async throws -> OnlineMatch {
        let me = try currentPlayer()
        guard !code.isEmpty, var game = try await server.game(code) else { throw Failure.noSuchGame }
        // Typed in the code of a game already joined: carry on with it.
        if game.seat(of: me) != nil { return started(code, game, me) }
        // 1.x joins whatever it finds, even a game that has its two players.
        guard game.second == nil else { throw Failure.gameIsFull }
        let seat = OnlineGameDocument.Seat(playerID: me, side: .white, elo: await elo(of: me))
        try await server.join(code, as: seat)
        game.second = seat
        game.status = OnlineGameDocument.inProgress
        return started(code, game, me)
    }

    /// The game this device was last in. One that is gone, or that this player is not in, is
    /// forgotten.
    func resume() async throws -> OnlineMatch {
        let me = try currentPlayer()
        guard let code = services.lastGame.code else { throw Failure.noSuchGame }
        guard let game = try await server.game(code), game.seat(of: me) != nil else {
            forget()
            throw Failure.noSuchGame
        }
        return started(code, game, me)
    }

    /// Waits in the matchmaking queue until a Cloud Function pairs this player with another, then
    /// joins that game. Cancelling the task leaves the queue.
    func findRandomMatch() async throws -> OnlineMatch {
        let me = try currentPlayer()
        try await server.enterQueue(me, elo: await elo(of: me))
        let code = await matchedCode(for: me)
        try? await server.leaveQueue(me)
        guard let code else { throw CancellationError() }
        services.lastGame.code = code
        return try await resume()
    }

    /// A game made with `create()` that is not going to be played after all.
    func discard(_ match: OnlineMatch) {
        match.leave()
    }

    // MARK: - Helpers

    private func started(_ code: String, _ game: OnlineGameDocument, _ me: String) -> OnlineMatch {
        lastCode = code
        services.lastGame.code = code
        // The seat is there: every caller has just checked or written it.
        return OnlineMatch(code: code, document: game, playerID: me, services: services)!
    }

    private func forget() {
        services.lastGame.code = nil
    }

    private func currentPlayer() throws -> String {
        guard let id = services.player.playerID else { throw Failure.noPlayer }
        return id
    }

    /// 1.x's: a player with no rating yet, a guest included, plays as a new player.
    private func elo(of playerID: String) async -> Int {
        (try? await server.elo(of: playerID)) ?? Elo.start
    }

    /// Nil if the task is cancelled first.
    private func matchedCode(for playerID: String) async -> String? {
        let (codes, continuation) = AsyncStream.makeStream(of: String.self)
        let watch = server.watchQueue(playerID) { continuation.yield($0) }
        defer {
            watch.cancel()
            continuation.finish()
        }
        for await code in codes { return code }
        return nil
    }

    /// Six capital letters, as 1.x and the matchmaking function make them.
    static func newCode() -> String {
        String((0..<6).map { _ in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".randomElement()! })
    }
}
