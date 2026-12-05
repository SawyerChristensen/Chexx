import Foundation
import HexChessCore
import HexChessUI
import Observation

/// One online game as this device plays it: the side played here, the opponent, and the game as
/// the server last showed it.
///
/// `OnlineMode` waits on it for the opponent's moves and `OnlineReaction` hands it this device's,
/// so the game screen knows nothing of the server. The server referees: it plays the opponent's
/// moves to this device as it played them, and works out both ratings when the game ends.
@MainActor
@Observable
final class OnlineMatch {
    let code: String
    /// The side played on this device.
    let side: Side
    /// Made by Random Match, between strangers, whose photos are not shown.
    let isRandomMatch: Bool
    /// The moves on the server when the match was found. A resumed game starts from them.
    let startingMoves: [Move]
    /// Nil until someone takes the other seat.
    private(set) var opponentID: String?
    /// Nil until the opponent's profile has been looked for. Without a name when there is none.
    private(set) var opponent: PlayerProfile?
    /// What the game did to this player's rating, once the server has said.
    private(set) var rating: RatingChange = .unknown

    enum RatingChange: Equatable {
        /// Not ended, or a game that did not count: against a guest, or past the day's limit.
        case unknown
        /// Guests have no rating.
        case guest
        case changed(from: Int, to: Int)
    }

    /// Only Gliński's game is played online.
    static let variant = Variant.glinski

    @ObservationIgnored private let playerID: String
    @ObservationIgnored private var game: OnlineGame
    @ObservationIgnored private let services: Services
    @ObservationIgnored private var watch: (any OnlineWatch)?
    @ObservationIgnored private var listeners: [UUID: AsyncStream<OnlineGame>.Continuation] = [:]
    /// The moves and the end report made here, sent one after another, in order.
    @ObservationIgnored private var outbox: Task<Void, Never>?
    @ObservationIgnored private var isLeft = false

    /// What a match talks to.
    struct Services {
        let server: any OnlineServer
        let player: any OnlinePlayer
        let achievements: any AchievementService
        let liveActivity: any LiveActivityReporting
        let lastGame: LastOnlineGame
    }

    /// Nil if `playerID` has no seat in `game`.
    init?(game: OnlineGame, playerID: String, services: Services) {
        guard let side = game.side(of: playerID) else { return nil }
        code = game.code
        self.game = game
        self.playerID = playerID
        self.services = services
        self.side = side
        isRandomMatch = game.isRandomMatch
        startingMoves = game.moves
        opponentID = game.opponent(of: playerID)?.id
    }

    var liveActivity: any LiveActivityReporting { services.liveActivity }

    /// `game` as the Lock Screen shows it: from this device's side, against the opponent.
    func liveGame(_ game: Game) -> LiveGame {
        LiveGame(game, playedAs: side, against: opponent?.displayName
            ?? NSLocalizedString("Unknown Player", comment: ""))
    }

    // MARK: - Playing

    /// Starts listening to the server. Called once, when the game screen opens.
    func begin() {
        guard watch == nil, !isLeft else { return }
        watch = services.server.watch(code) { [weak self] in self?.received($0) }
        if let opponentID { loadOpponent(opponentID) }
        if game.status == .over { showRating(game) }
    }

    /// The move after `moves`, once the server has it. Nil if the match is left first.
    func move(after moves: [Move]) async -> Move? {
        for await game in updates() {
            guard game.moves.count > moves.count, game.moves.starts(with: moves) else { continue }
            return game.moves[moves.count]
        }
        return nil
    }

    /// Sends the move made here, the `ply`th of the game.
    func send(_ move: Move, ply: Int) {
        enqueue { try await $0.send(move, ply: ply, to: $1) }
    }

    /// The game is over on this device's board: the server hears what it saw, after the last
    /// move, and answers with the ratings.
    func finish(_ outcome: Outcome, in game: Game) {
        services.lastGame.code = nil
        let ply = game.moves.count
        enqueue { try await $0.report(outcome, ply: ply, to: $1) }
    }

    /// The game screen is closing. A game nobody joined is left on the server too, so no one can
    /// join it later.
    func leave() {
        isLeft = true
        watch?.cancel()
        watch = nil
        for listener in listeners.values { listener.finish() }
        listeners = [:]
        services.liveActivity.end()
        guard opponentID == nil else { return }
        services.lastGame.code = nil
        let server = services.server
        Task { [code] in try? await server.leave(code) }
    }

    // MARK: - What the server says

    private func received(_ newer: OnlineGame) {
        game = newer
        if opponentID == nil, let opponent = newer.opponent(of: playerID) {
            opponentID = opponent.id
            // Someone joined while this device waited.
            services.achievements.unlock(.friendlyHexchange)
            loadOpponent(opponent.id)
        }
        if newer.status == .over { showRating(newer) }
        for listener in listeners.values { listener.yield(newer) }
    }

    /// The game as it stands, then each change. Only the newest matters.
    private func updates() -> AsyncStream<OnlineGame> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: OnlineGame.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        listeners[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.listeners[id] = nil }
        }
        continuation.yield(game)
        return stream
    }

    private func loadOpponent(_ id: String) {
        Task {
            let seat = game.opponent(of: playerID)
            let profile = (try? await services.server.profile(of: id))
                ?? PlayerProfile(name: seat?.name, country: seat?.country ?? "")
            opponent = profile
            // As the server last showed it; trusted, as the game screen trusts it. A game opened
            // after it ended has nothing to follow on the Lock Screen.
            let board = (try? Game(Self.variant, trusting: game.moves)) ?? Game(Self.variant)
            guard watch != nil, game.status != .over, board.outcome == nil else { return }
            // A stranger's photo is not shown, here as over the board.
            services.liveActivity.start(
                gameID: code, showing: liveGame(board), photo: isRandomMatch ? nil : profile.photo)
        }
    }

    /// The server worked out both ratings when the game ended (`docs/CLOUDFLARE_PLAN.md` §5.1).
    /// A second `over` that says the game did not count after all (an app said, after the end,
    /// that it saw another end) takes the change back, as the server does; the server's own
    /// figure comes with the next sign-in.
    private func showRating(_ game: OnlineGame) {
        if services.player.isGuest { return rating = .guest }
        guard game.rated == true, let change = game.ratings?[side] else {
            if game.rated == false, case .changed(let before, _) = rating {
                services.player.ratingChanged(to: before)
                rating = .unknown
            }
            return
        }
        guard rating != .changed(from: change.before, to: change.after) else { return }
        services.player.ratingChanged(to: change.after)
        rating = .changed(from: change.before, to: change.after)
    }

    /// Runs `request` after everything sent before it, trying again while the server cannot be
    /// reached, until it is through or turned down. A move made just before the screen closed
    /// still goes: once the match is left, it gives up only after half a minute of tries.
    private func enqueue(_ request: @escaping @MainActor (any OnlineServer, String) async throws -> Void) {
        let before = outbox
        let server = services.server
        outbox = Task { [weak self, code] in
            await before?.value
            var pause: Duration = .seconds(1)
            for attempt in 1... {
                do {
                    try await request(server, code)
                    return
                } catch ServerError.unreachable {
                    if attempt >= Self.triesAfterLeaving, self?.isLeft ?? true { return }
                    try? await Task.sleep(for: pause)
                    pause = min(pause * 2, .seconds(15))
                } catch {
                    print("The server turned down a move or report: \(error)")
                    return
                }
            }
        }
    }

    /// 1, 2, 4, 8 and 15 seconds apart.
    private static let triesAfterLeaving = 6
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
