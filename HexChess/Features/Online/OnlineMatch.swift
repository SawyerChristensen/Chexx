import Foundation
import HexChessCore
import Observation

/// One online game as this device plays it: the side played here, the opponent, and the game as
/// the server last showed it.
///
/// `OnlineMode` waits on it for the opponent's moves and `OnlineReaction` hands it this device's,
/// so the game screen knows nothing of the server. The opponent may be on 1.x: everything sent is
/// in 1.x's format, and their moves are played on trust (see `Game.playing(trusting:)`).
@MainActor
@Observable
final class OnlineMatch {
    let code: String
    /// The side played on this device.
    let side: Side
    /// Made by matchmaking, between strangers, whose photos are not shown.
    let isRandomMatch: Bool
    /// The moves on the server when the match was found. A resumed game starts from them.
    let startingMoves: [Move]
    /// Nil until someone takes the other seat.
    private(set) var opponentID: String?
    /// Nil until the opponent's profile has been looked for. Without a name when there is none,
    /// as for a guest.
    private(set) var opponent: PlayerProfile?
    /// What the game did to this player's rating, once it has ended.
    private(set) var rating: RatingChange = .unknown

    enum RatingChange: Equatable {
        /// Not ended, or the rating could not be changed.
        case unknown
        /// Guests have no rating.
        case guest
        case changed(from: Int, to: Int)
    }

    /// Only Gliński's game can be played with someone on 1.x.
    static let variant = Variant.glinski

    @ObservationIgnored private let playerID: String
    @ObservationIgnored private var document: OnlineGameDocument
    @ObservationIgnored private let services: Services
    @ObservationIgnored private var watch: (any OnlineWatch)?
    @ObservationIgnored private var listeners: [UUID: AsyncStream<OnlineGameDocument>.Continuation] = [:]

    /// What a match talks to.
    struct Services {
        let server: any OnlineServer
        let player: any OnlinePlayer
        let achievements: any AchievementService
        let liveActivity: any LiveActivityReporting
        let lastGame: LastOnlineGame
    }

    /// - Parameter playerID: whose seat in `document` is played here.
    init?(code: String, document: OnlineGameDocument, playerID: String, services: Services) {
        guard let seat = document.seat(of: playerID) else { return nil }
        self.code = code
        self.document = document
        self.playerID = playerID
        self.services = services
        side = seat.side
        isRandomMatch = document.isRandomMatch
        startingMoves = document.moves
        opponentID = document.opponent(of: playerID)?.playerID
    }

    var liveActivity: any LiveActivityReporting { services.liveActivity }

    // MARK: - Playing

    /// Starts listening to the server. Called once, when the game screen opens.
    func begin() {
        guard watch == nil else { return }
        watch = services.server.watch(code) { [weak self] in self?.received($0) }
        if let opponentID { loadOpponent(opponentID) }
    }

    /// The move after `moves`, once the server has it. Nil if the match is left first.
    func move(after moves: [Move]) async -> Move? {
        for await document in updates() {
            guard document.moves.count > moves.count, document.moves.starts(with: moves) else { continue }
            return document.moves[moves.count]
        }
        return nil
    }

    /// Writes the game's moves, the last of them made here.
    func send(_ moves: [Move]) {
        let server = services.server
        Task { [code] in
            do { try await server.send(moves, to: code) } catch { print("Could not send the move: \(error)") }
        }
    }

    /// The game is over. Changes this player's rating, and deletes the game once both players have
    /// seen the end, as 1.x does: the first marks it, the second deletes it.
    func finish(_ outcome: Outcome, in game: Game) {
        services.lastGame.code = nil
        Task {
            await changeRating(score: game.variant.score(of: side, for: outcome))
            await finalize()
        }
    }

    /// The game screen is closing. A game nobody joined is deleted, so no one can join it later.
    func leave() {
        watch?.cancel()
        watch = nil
        for listener in listeners.values { listener.finish() }
        listeners = [:]
        services.liveActivity.end()
        guard opponentID == nil else { return }
        services.lastGame.code = nil
        let server = services.server
        Task { [code] in try? await server.delete(code) }
    }

    // MARK: - What the server says

    private func received(_ newer: OnlineGameDocument?) {
        // A deleted game: the other player has seen it end, or gave up waiting.
        guard let newer else { return }
        document = newer
        if opponentID == nil, let opponent = newer.opponent(of: playerID) {
            opponentID = opponent.playerID
            // Someone joined while this device waited.
            services.achievements.unlock(.friendlyHexchange)
            loadOpponent(opponent.playerID)
        }
        for listener in listeners.values { listener.yield(newer) }
    }

    /// The document as it stands, then each change. Only the newest matters.
    private func updates() -> AsyncStream<OnlineGameDocument> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: OnlineGameDocument.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.listeners[id] = nil }
        }
        continuation.yield(document)
        return stream
    }

    private func loadOpponent(_ id: String) {
        Task {
            let profile = (try? await services.server.profile(of: id)) ?? PlayerProfile(name: nil)
            opponent = profile
            if watch != nil { services.liveActivity.start(gameID: code, opponentName: profile.displayName) }
        }
    }

    private func changeRating(score: Double) async {
        guard !services.player.isGuest else { return rating = .guest }
        guard let mine = document.seat(of: playerID), let theirs = document.opponent(of: playerID) else { return }
        let new = Elo.rating(mine.elo, against: theirs.elo, scoring: score)
        do {
            try await services.server.setElo(new, of: playerID)
            services.player.ratingChanged(to: new)
            rating = .changed(from: mine.elo, to: new)
        } catch {
            print("Could not change the rating: \(error)")
        }
    }

    private func finalize() async {
        let server = services.server
        do {
            guard let latest = try await server.game(code) else { return }
            if latest.readyToDelete {
                try await server.delete(code)
            } else {
                try await server.markReadyToDelete(code)
            }
        } catch {
            print("Could not finish the game on the server: \(error)")
        }
    }
}

extension OnlineMatch.RatingChange {
    /// The line the game-over window shows under the result. Empty while unknown.
    var text: String {
        switch self {
        case .unknown:
            return ""
        case .guest:
            return NSLocalizedString(
                "Sign in to track your ELO rating",
                comment: "Shown instead of an ELO change when the local player is signed in anonymously (guest).")
        case .changed(let old, let new):
            let difference = new - old
            return String(
                format: NSLocalizedString(
                    "Your ELO rating changed from %d to %d (%@)",
                    comment: "Your ELO rating changed from {oldElo} to {newElo} ({+/- difference})."),
                old, new, difference >= 0 ? "+\(difference)" : "\(difference)")
        }
    }
}

extension PlayerProfile {
    /// Their name, or "Unknown Player".
    var displayName: String { name ?? NSLocalizedString("Unknown Player", comment: "") }
}

extension OnlineMatch: Hashable {
    nonisolated static func == (a: OnlineMatch, b: OnlineMatch) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
