import Foundation
import HexChessCore
import HexChessUI
import Observation

/// One online game as this device plays it: the side played here, the opponent, and the game as
/// the server last showed it.
///
/// `OnlineMode` waits on it for the opponent's moves and `OnlineReaction` hands it this device's,
/// so the game screen knows nothing of the server. The server referees: it plays the opponent's
/// moves to this device as it played them, and works out both ratings when the game ends. A
/// resignation, and a draw offered and agreed, go to the server too, and the game ends when it
/// says so (`ending(after:)`), for the player who resigned as for the other.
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
    /// How the game had ended when the match was found, if its players ended it and this device
    /// has shown that end before: the board then opens on a game that is over, and nothing is
    /// celebrated or counted a second time.
    let startingEnd: Outcome?
    /// Nil until someone takes the other seat.
    private(set) var opponentID: String?
    /// Nil until the opponent's profile has been looked for. Without a name when there is none.
    private(set) var opponent: PlayerProfile?
    /// The opponent's rating as the game began; nil for a guest, and until someone joins.
    private(set) var opponentRating: Int?
    /// What the game did to this player's rating, once the server has said.
    private(set) var rating: RatingChange = .unknown
    /// Someone has joined, and the server's game goes on: it may be resigned.
    private(set) var isBeingPlayed = false
    /// The draw offered and not yet answered, if there is one.
    private(set) var drawOffer: DrawOffer?
    /// This player may offer a draw: someone has joined, the game goes on, no offer stands, and
    /// their last was a move each ago.
    private(set) var canOfferDraw = false
    /// This player has resigned, and the server has yet to say the game is over.
    private(set) var isResigning = false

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
    /// How many moves the server had when this player last offered a draw from this device.
    @ObservationIgnored private var offeredDrawAt: Int?

    /// What a match talks to.
    struct Services {
        let server: any OnlineServer
        let player: any OnlinePlayer
        let achievements: any AchievementService
        let liveActivity: any LiveActivityReporting
        let lastGame: LastOnlineGame
    }

    /// Nil if `playerID` has no seat in `game`.
    ///
    /// - Parameter isNewHere: this is not the game this device was last in. If its players have
    ///   ended it, a resignation or a draw agreed, this device was told at the time, or was never
    ///   in it: the end is shown and not told again (`startingEnd`).
    init?(game: OnlineGame, playerID: String, services: Services, isNewHere: Bool = false) {
        guard let side = game.side(of: playerID) else { return nil }
        code = game.code
        self.game = game
        self.playerID = playerID
        self.services = services
        self.side = side
        isRandomMatch = game.isRandomMatch
        startingMoves = game.moves
        startingEnd = isNewHere && game.status == .over ? game.end?.madeByPlayers : nil
        opponentID = game.opponent(of: playerID)?.id
        opponentRating = game.opponent(of: playerID)?.rating
        showDrawOffer()
    }

    var liveActivity: any LiveActivityReporting { services.liveActivity }

    /// The game the board opens on: the server's moves, played on trust, since the opponent may be
    /// on 1.x, which only refuses a move from the wrong side, as no real game has.
    var startingGame: Game {
        let game = (try? Game(Self.variant, trusting: startingMoves)) ?? Game(Self.variant)
        return startingEnd.flatMap { game.ended($0)?.game } ?? game
    }

    /// `game` as the Lock Screen shows it: from this device's side, against the opponent.
    func liveGame(_ game: Game) -> LiveGame {
        LiveGame(game, playedAs: side, against: liveOpponentName)
    }

    /// The opponent as the Lock Screen names them.
    private var liveOpponentName: String {
        opponent?.displayName ?? NSLocalizedString("Unknown Player", comment: "")
    }

    /// The opponent's name and region code: as their profile has them, or until it is here, as
    /// their seat in the game does. Nil while nobody has joined, and for someone with no name.
    var opponentName: (name: String, country: String)? {
        if let opponent, let name = opponent.name { return (name, opponent.country) }
        guard let seat = game.opponent(of: playerID), !seat.name.isEmpty else { return nil }
        return (seat.name, seat.country)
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
    /// move, and answers with the ratings. An end the players made, a resignation or an agreed
    /// draw, came from the server, which needs no telling.
    func finish(_ outcome: Outcome, in game: Game) {
        forget()
        guard outcome.isOnTheBoard else { return }
        let ply = game.moves.count
        enqueue { try await $0.report(outcome, ply: ply, to: $1) }
    }

    // MARK: - Resigning, and agreeing a draw

    /// Gives the game up. It ends once the server says so.
    func resign() {
        guard isBeingPlayed, !isResigning else { return }
        isResigning = true
        enqueue({ try await $0.resign($1) }, refused: { [weak self] in self?.isResigning = false })
    }

    /// Offers the opponent a draw, which stands until they answer or move.
    func offerDraw() {
        guard canOfferDraw else { return }
        offeredDrawAt = game.moves.count
        // Shown at once; the server's word, when it comes, is the one that counts.
        game.drawOffer = side
        showDrawOffer()
        enqueue({ try await $0.draw(.offer, in: $1) }, refused: { [weak self] in self?.putAwayDrawOffer(by: self?.side) })
    }

    /// Accepts or declines the draw the opponent offered. Accepted, the game ends once the server
    /// says so.
    func answerDraw(accepting: Bool) {
        guard drawOffer == .theirs else { return }
        putAwayDrawOffer(by: side.opponent)
        enqueue { try await $0.draw(accepting ? .accept : .decline, in: $1) }
    }

    /// How the game ended, once the server says its players ended it: one resigned, or they agreed
    /// a draw. Not before `moves` are all of the game the server has, so that the board has the
    /// last move first. Nil if the match is left first.
    func ending(after moves: [Move]) async -> Outcome? {
        for await game in updates() {
            guard game.status == .over, let outcome = game.end?.madeByPlayers,
                  game.moves.count <= moves.count else { continue }
            return outcome
        }
        return nil
    }

    private func putAwayDrawOffer(by offerer: Side?) {
        if game.drawOffer == offerer { game.drawOffer = nil }
        showDrawOffer()
    }

    private func showDrawOffer() {
        isBeingPlayed = game.status == .playing && game.white != nil
        drawOffer = isBeingPlayed ? game.drawOffer.map { $0 == side ? .ours : .theirs } : nil
        let isTooSoon = offeredDrawAt.map { game.moves.count < $0 + OnlineGame.movesBetweenDrawOffers } ?? false
        canOfferDraw = isBeingPlayed && game.drawOffer == nil && !isTooSoon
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
        forget()
        let server = services.server
        Task { [code] in try? await server.leave(code) }
    }

    /// No longer the game to resume, if it was: one made here that nobody joined never was, and
    /// another game may be (`OnlineLobby.hasGameToResume`).
    private func forget() {
        if services.lastGame.code == code { services.lastGame.code = nil }
    }

    // MARK: - What the server says

    private func received(_ newer: OnlineGame) {
        game = newer
        if opponentID == nil, let opponent = newer.opponent(of: playerID) {
            opponentID = opponent.id
            opponentRating = opponent.rating
            // Someone joined while this device waited: now a game to come back to
            // (`OnlineLobby.hasGameToResume`).
            services.lastGame.code = code
            services.achievements.unlock(.friendlyHexchange)
            loadOpponent(opponent.id)
        }
        if newer.status == .over {
            showRating(newer)
            isResigning = false
        }
        showDrawOffer()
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
        // Made out here: the Task holds the match strongly while it loads, but the Lock Screen's
        // activity keeps this for as long as it lasts.
        let follow: @MainActor @Sendable (String) -> Void = { [weak self] in
            self?.followLiveActivity(at: $0)
        }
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
                gameID: code, showing: liveGame(board), photo: isRandomMatch ? nil : profile.photo,
                pushToken: follow)
        }
    }

    /// The server is told where the Lock Screen's activity is, to send it the opponent's moves
    /// while the app is asleep: without it the activity said "Waiting on Sam…" after Sam moved.
    private func followLiveActivity(at token: String) {
        guard !isLeft else { return }
        let name = liveOpponentName
        enqueue { try await $0.followLiveActivity(at: token, opponentName: name, in: $1) }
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
    /// reached, until it is through or turned down, when `refused` runs. A move made just before
    /// the screen closed still goes: once the match is left, it gives up only after half a minute
    /// of tries.
    private func enqueue(
        _ request: @escaping @MainActor (any OnlineServer, String) async throws -> Void,
        refused: (@MainActor () -> Void)? = nil
    ) {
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
                    refused?()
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
