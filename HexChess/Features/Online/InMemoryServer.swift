import Foundation
import HexChessCore

/// The online server, kept in memory: for tests, UI tests and previews.
///
/// Keeps each document as the raw fields Firestore would hold, and reads them back through the
/// same `OnlineGameDocument(fields:)` the live server uses, so a test can write a document exactly
/// as 1.x would and see what 2.0 makes of it. Pairs the matchmaking queue as the Cloud Function in
/// `Backend/functions` does. Watchers hear of a change after the write that made it, as with
/// Firestore, never during it.
@MainActor
final class InMemoryServer: OnlineServer {
    private(set) var games: [String: [String: Any]] = [:]
    private(set) var users: [String: [String: Any]] = [:]
    private var queue: [(playerID: String, elo: Int)] = []
    private var matched: [String: String] = [:]
    private var gameWatchers: [UUID: (code: String, onChange: @MainActor (OnlineGameDocument?) -> Void)] = [:]
    private var queueWatchers: [UUID: (playerID: String, onMatch: @MainActor (String) -> Void)] = [:]

    /// Codes the matchmaking pairing hands out, in order. Random ones when it runs out.
    var matchCodes: [String] = []

    init() {}

    // MARK: - Arranging a test

    /// Writes a game's fields as they stand, as another client (1.x, say) would.
    func put(_ fields: [String: Any], at code: String) {
        games[code] = fields
        changed(code)
    }

    /// Changes some of a game's fields, as another client would.
    func update(_ code: String, with fields: [String: Any]) {
        guard games[code] != nil else { return }
        games[code]?.merge(fields) { $1 }
        changed(code)
    }

    func putUser(_ playerID: String, _ fields: [String: Any]) {
        users[playerID] = fields
    }

    var waitingInQueue: [String] { queue.map(\.playerID) }

    // MARK: - Games

    func game(_ code: String) async throws -> OnlineGameDocument? {
        games[code].flatMap(OnlineGameDocument.init(fields:))
    }

    func create(_ game: OnlineGameDocument, code: String) async throws -> Bool {
        guard games[code] == nil else { return false }
        put(game.fields, at: code)
        return true
    }

    func join(_ code: String, as seat: OnlineGameDocument.Seat) async throws {
        guard games[code] != nil else { throw InMemoryServerError.noSuchDocument }
        update(code, with: OnlineGameDocument.joinFields(seat))
    }

    func send(_ moves: [Move], to code: String) async throws {
        guard games[code] != nil else { throw InMemoryServerError.noSuchDocument }
        update(code, with: ["hexPgn": try OnlineGameDocument.hexPgn(moves)])
    }

    func markReadyToDelete(_ code: String) async throws {
        guard games[code] != nil else { throw InMemoryServerError.noSuchDocument }
        update(code, with: ["readyToDelete": true])
    }

    func delete(_ code: String) async throws {
        games[code] = nil
        changed(code)
    }

    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGameDocument?) -> Void) -> any OnlineWatch {
        let id = UUID()
        gameWatchers[id] = (code, onChange)
        let game = games[code].flatMap(OnlineGameDocument.init(fields:))
        Task { @MainActor in if self.gameWatchers[id] != nil { onChange(game) } }
        return Watch { [weak self] in self?.gameWatchers[id] = nil }
    }

    private func changed(_ code: String) {
        let game = games[code].flatMap(OnlineGameDocument.init(fields:))
        for (id, watcher) in gameWatchers where watcher.code == code {
            Task { @MainActor in if self.gameWatchers[id] != nil { watcher.onChange(game) } }
        }
    }

    // MARK: - Matchmaking

    func enterQueue(_ playerID: String, elo: Int) async throws {
        queue.removeAll { $0.playerID == playerID }
        matched[playerID] = nil
        queue.append((playerID, elo))
        pairTheLongestWaiting()
    }

    func watchQueue(_ playerID: String, onMatch: @escaping @MainActor (String) -> Void) -> any OnlineWatch {
        let id = UUID()
        queueWatchers[id] = (playerID, onMatch)
        if let code = matched[playerID] { notify(id, code) }
        return Watch { [weak self] in self?.queueWatchers[id] = nil }
    }

    func leaveQueue(_ playerID: String) async throws {
        queue.removeAll { $0.playerID == playerID }
        matched[playerID] = nil
    }

    /// As `matchPlayers` in `Backend/functions/index.js`: the first to wait plays Black.
    private func pairTheLongestWaiting() {
        let waiting = queue.filter { matched[$0.playerID] == nil }
        guard waiting.count >= 2 else { return }
        let (black, white) = (waiting[0], waiting[1])
        let code = matchCodes.isEmpty ? UUID().uuidString : matchCodes.removeFirst()
        put([
            "player1Id": black.playerID, "player1Color": "black", "player1Elo": black.elo,
            "player2Id": white.playerID, "player2Color": "white", "player2Elo": white.elo,
            "hexPgn": [Int](), "status": OnlineGameDocument.inProgress, "isRandomMatch": true,
        ], at: code)
        for player in [black.playerID, white.playerID] {
            matched[player] = code
            for (id, watcher) in queueWatchers where watcher.playerID == player { notify(id, code) }
        }
    }

    private func notify(_ watcher: UUID, _ code: String) {
        Task { @MainActor in self.queueWatchers[watcher]?.onMatch(code) }
    }

    // MARK: - Players

    func profile(of playerID: String) async throws -> PlayerProfile? {
        users[playerID].map(PlayerProfile.init(fields:))
    }

    func elo(of playerID: String) async throws -> Int? {
        users[playerID]?["eloScore"] as? Int
    }

    func setElo(_ elo: Int, of playerID: String) async throws {
        guard users[playerID] != nil else { throw InMemoryServerError.noSuchDocument }
        users[playerID]?["eloScore"] = elo
    }

    func leaderboard(limit: Int) async throws -> [LeaderboardEntry] {
        let entries = users.compactMap { LeaderboardEntry(id: $0.key, fields: $0.value) }
        return Array(entries.sorted { $0.elo > $1.elo }.prefix(limit))
    }
}

enum InMemoryServerError: Error {
    /// Firestore refuses to update a document that is not there.
    case noSuchDocument
}

private final class Watch: OnlineWatch {
    private var onCancel: (() -> Void)?

    init(_ onCancel: @escaping () -> Void) { self.onCancel = onCancel }

    func cancel() {
        onCancel?()
        onCancel = nil
    }
}
