import Foundation
import HexChessCore

/// The online server, kept in memory: for tests, UI tests and previews.
///
/// Plays by the Hex Chess server's rules (`Backend/cloudflare/src/games/match.ts`, `results.ts`):
/// it picks the codes, seats the maker as Black and the one who joins as White, takes a move only
/// from the side to move and only if it is legal, ends the game when the rules say, and works out
/// both ratings with `Elo`, from the ratings in the seats. A game against a guest is unrated for
/// both, and the same two players get three rated games at most. Random Match pairs the first two
/// to wait, the first as Black.
///
/// Every device asks through its own `session(for:)`, which knows who is asking, as the real
/// server knows from the sign-in. Watchers hear of a change after the request that made it, never
/// during it.
@MainActor
final class InMemoryServer {
    struct Player: Equatable {
        var name: String
        var country: String
        /// Nil for a guest.
        var elo: Int?
        /// Their Game Center photo, a JPEG.
        var photo: Data?
    }

    private(set) var players: [String: Player] = [:]
    private(set) var games: [String: OnlineGame] = [:]
    /// The ends each player said they saw, by code and side.
    private(set) var reports: [String: [Side: String]] = [:]
    /// Codes handed out, in order. Random ones once it runs out.
    var codes: [String] = []
    private var boards: [String: Game] = [:]
    private var watchers: [UUID: (code: String, onChange: @MainActor (OnlineGame) -> Void)] = [:]
    private var queue: [(id: UUID, playerID: String, found: CheckedContinuation<String, Error>)] = []
    /// Rated games between the same two players, by the pair.
    private var ratedGames: [String: Int] = [:]

    /// The same two players' rated games, as a day's limit (`docs/CLOUDFLARE_PLAN.md`, decision C10).
    static let ratedGamesPerPair = 3

    init() {}

    /// What a device talks to: this server, as `player` (their id, and whether they are a guest).
    func session(for player: @escaping @MainActor () -> (id: String, isGuest: Bool)?) -> InMemorySession {
        InMemorySession(server: self, player: player)
    }

    // MARK: - Arranging a test

    func putPlayer(_ id: String, name: String = "", country: String = "", elo: Int? = Elo.start, photo: Data? = nil) {
        players[id] = Player(name: name, country: country, elo: elo, photo: photo)
    }

    var waitingInQueue: [String] { queue.map(\.playerID) }

    /// A game that is no longer there, as after 90 days without a move.
    func removeGame(_ code: String) {
        games[code] = nil
        boards[code] = nil
    }

    // MARK: - Games

    func create(by player: String, white: String? = nil, random: Bool = false) -> OnlineGame {
        var code = codes.isEmpty ? Self.newCode() : codes.removeFirst()
        while games[code] != nil { code = Self.newCode() }
        var game = OnlineGame(
            code: code, status: .waiting, black: seat(player), white: nil, moves: [], end: nil,
            rated: nil, ratings: nil, isRandomMatch: random)
        if let white {
            game.white = seat(white)
            game.status = .playing
        }
        boards[code] = Game(OnlineMatch.variant)
        save(game)
        return game
    }

    func join(_ code: String, by player: String) throws -> OnlineGame {
        guard var game = games[code] else { throw OnlineLobby.Failure.noSuchGame }
        if game.side(of: player) != nil { return game }
        guard game.status == .waiting else { throw OnlineLobby.Failure.gameIsFull }
        game.white = seat(player)
        game.black = seat(game.black.id)
        game.status = .playing
        save(game)
        return game
    }

    /// Plays `move` as the `ply`th; the same move again is harmless. Throws what the server
    /// refuses with.
    func play(_ move: Move, ply: Int, in code: String, by player: String) throws {
        guard var game = games[code], var board = boards[code] else { throw Refused.notFound }
        guard let side = game.side(of: player) else { throw Refused.reason("notYourGame") }
        if ply < game.moves.count {
            guard game.moves[ply] == move else { throw Refused.reason("ply") }
            return
        }
        guard game.status == .playing else { throw Refused.reason("notPlaying") }
        guard ply == game.moves.count else { throw Refused.reason("ply") }
        guard side == board.sideToMove else { throw Refused.reason("notYourTurn") }
        do { board = try board.playing(move).game } catch { throw Refused.reason("illegal") }
        boards[code] = board
        game.moves.append(move)
        if let outcome = board.outcome {
            finish(&game, kind: Self.kind(of: outcome), winner: outcome.winner, outcome: outcome)
        }
        save(game)
    }

    /// The end `player` saw, as the server takes it in shadow mode (`docs/CLOUDFLARE_PLAN.md` §5):
    /// one the server's game does not have yet ends it, disputed and unrated, and one that differs
    /// from the server's end takes the ratings back.
    func report(_ outcome: Outcome, ply: Int, in code: String, by player: String) throws {
        guard var game = games[code] else { throw Refused.notFound }
        guard let side = game.side(of: player) else { return }
        reports[code, default: [:]][side] = outcome.wireName
        switch game.status {
        case .waiting:
            return
        case .playing:
            finish(&game, kind: "disputed", winner: nil, outcome: nil)
        case .over:
            guard let end = game.end, end.kind != "disputed", end.kind != "abandoned" else { return }
            let ours = end.winner.map { "\(end.kind) \($0.wireName)" } ?? end.kind
            guard ours != outcome.wireName || ply != end.ply else { return }
            takeBackRatings(&game)
        }
        save(game)
    }

    func leave(_ code: String, by player: String) {
        guard let game = games[code], game.black.id == player, game.status == .waiting else { return }
        games[code] = nil
        boards[code] = nil
    }

    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGame) -> Void) -> any OnlineWatch {
        let id = UUID()
        watchers[id] = (code, onChange)
        Task { [weak self] in
            if let game = self?.games[code], self?.watchers[id] != nil { onChange(game) }
        }
        return InMemoryWatch { [weak self] in self?.watchers[id] = nil }
    }

    // MARK: - Random Match

    func findMatch(by player: String) async throws -> String {
        let id = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { found in
                if let partner = queue.firstIndex(where: { $0.playerID != player }) {
                    let black = queue.remove(at: partner)
                    let game = create(by: black.playerID, white: player, random: true)
                    black.found.resume(returning: game.code)
                    found.resume(returning: game.code)
                } else {
                    queue.append((id, player, found))
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.stopWaiting(id) }
        }
    }

    private func stopWaiting(_ id: UUID) {
        guard let index = queue.firstIndex(where: { $0.id == id }) else { return }
        queue.remove(at: index).found.resume(throwing: CancellationError())
    }

    // MARK: - Players

    func profile(of id: String) -> PlayerProfile? {
        players[id].map { PlayerProfile(name: $0.name, country: $0.country, photo: $0.photo.map(PlayerPhoto.jpeg)) }
    }

    func leaderboard(limit: Int) -> [LeaderboardEntry] {
        players.compactMap { id, player in
            player.elo.map {
                LeaderboardEntry(id: id, name: player.name.isEmpty ? "Player" : player.name,
                                 country: player.country, elo: $0, photo: player.photo.map(PlayerPhoto.jpeg))
            }
        }
        .sorted { ($0.elo, $1.id) > ($1.elo, $0.id) }
        .prefix(limit)
        .map(\.self)
    }

    /// A device says who it is: a player the server has not seen is added, and one who has signed
    /// in since or out loses or gains the guest's want of a rating.
    func meet(_ id: String, isGuest: Bool) {
        guard var player = players[id] else {
            return putPlayer(id, elo: isGuest ? nil : Elo.start)
        }
        if isGuest { player.elo = nil } else if player.elo == nil { player.elo = Elo.start }
        players[id] = player
    }

    // MARK: - Behind the requests

    private func seat(_ id: String) -> OnlineGame.Seat {
        let player = players[id]
        return OnlineGame.Seat(
            id: id, name: player?.name ?? "", country: player?.country ?? "",
            avatar: player?.photo == nil ? nil : "1", rating: player?.elo)
    }

    /// Ends the game, and changes both ratings if it counts.
    private func finish(_ game: inout OnlineGame, kind: String, winner: Side?, outcome: Outcome?) {
        game.status = .over
        game.end = OnlineGame.End(kind: kind, winner: winner, ply: game.moves.count)
        game.rated = false
        guard let outcome, let white = game.white, let blackBefore = game.black.rating,
              let whiteBefore = white.rating else { return }
        let pair = [game.black.id, white.id].sorted().joined(separator: "|")
        guard ratedGames[pair, default: 0] < Self.ratedGamesPerPair else { return }
        ratedGames[pair, default: 0] += 1
        let variant = OnlineMatch.variant
        let blackAfter = Elo.rating(blackBefore, against: whiteBefore, scoring: variant.score(of: .black, for: outcome))
        let whiteAfter = Elo.rating(whiteBefore, against: blackBefore, scoring: variant.score(of: .white, for: outcome))
        // Each change is added to the rating as it is now, so two games at once both count.
        players[game.black.id]?.elo? += blackAfter - blackBefore
        players[white.id]?.elo? += whiteAfter - whiteBefore
        game.rated = true
        game.ratings = OnlineGame.Ratings(
            black: .init(before: blackBefore, after: blackAfter), white: .init(before: whiteBefore, after: whiteAfter))
    }

    private func takeBackRatings(_ game: inout OnlineGame) {
        guard game.rated == true, let ratings = game.ratings, let white = game.white else { return }
        players[game.black.id]?.elo? -= ratings.black.after - ratings.black.before
        players[white.id]?.elo? -= ratings.white.after - ratings.white.before
        game.rated = false
        game.ratings = nil
    }

    private func save(_ game: OnlineGame) {
        games[game.code] = game
        for (id, watcher) in watchers where watcher.code == game.code {
            Task { [weak self] in
                if let latest = self?.games[game.code], self?.watchers[id] != nil { watcher.onChange(latest) }
            }
        }
    }

    private static func kind(of outcome: Outcome) -> String {
        switch outcome {
        case .checkmate: "checkmate"
        case .stalemate: "stalemate"
        case .quietMoveLimit: "quietMoveLimit"
        case .repetition: "repetition"
        }
    }

    /// Six capital letters, as the server makes them.
    static func newCode() -> String {
        String((0..<6).map { _ in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".randomElement()! })
    }

    /// What the server says no with.
    enum Refused: Error, Equatable {
        case notFound
        case reason(String)
    }
}

/// One device's way to the in-memory server: the server's requests, as the player it was made for.
@MainActor
final class InMemorySession: OnlineServer {
    let server: InMemoryServer
    private let player: @MainActor () -> (id: String, isGuest: Bool)?

    init(server: InMemoryServer, player: @escaping @MainActor () -> (id: String, isGuest: Bool)?) {
        self.server = server
        self.player = player
    }

    private func me() throws -> String {
        guard let player = player() else { throw OnlineLobby.Failure.noPlayer }
        server.meet(player.id, isGuest: player.isGuest)
        return player.id
    }

    func game(_ code: String) async throws -> OnlineGame? { server.games[code] }
    func create() async throws -> OnlineGame { server.create(by: try me()) }
    func join(_ code: String) async throws -> OnlineGame { try server.join(code, by: try me()) }

    func send(_ move: Move, ply: Int, to code: String) async throws {
        try server.play(move, ply: ply, in: code, by: try me())
    }

    func report(_ outcome: Outcome, ply: Int, to code: String) async throws {
        try server.report(outcome, ply: ply, in: code, by: try me())
    }

    func leave(_ code: String) async throws { server.leave(code, by: try me()) }

    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGame) -> Void) -> any OnlineWatch {
        server.watch(code, onChange: onChange)
    }

    func findMatch() async throws -> String { try await server.findMatch(by: try me()) }
    func profile(of playerID: String) async throws -> PlayerProfile? { server.profile(of: playerID) }
    func leaderboard(limit: Int) async throws -> [LeaderboardEntry] { server.leaderboard(limit: limit) }
}

@MainActor
private final class InMemoryWatch: OnlineWatch {
    private var stop: (() -> Void)?

    init(stop: @escaping () -> Void) { self.stop = stop }

    func cancel() {
        stop?()
        stop = nil
    }
}
