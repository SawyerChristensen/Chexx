import Foundation
import HexChessCore
import HexChessFormats

/// The live `OnlineServer`: the Hex Chess server, through `HexChessAPI` (`docs/CLOUDFLARE_PLAN.md`
/// §4). Requests go over HTTPS; an open game listens on its own socket (`GameSocket`), and Random
/// Match waits on one.
@MainActor
final class WorkerServer: OnlineServer {
    private let api: HexChessAPI

    init(api: HexChessAPI) {
        self.api = api
    }

    // MARK: - Games

    func game(_ code: String) async throws -> OnlineGame? {
        try await api.find("games/\(code)")
    }

    func create() async throws -> OnlineGame {
        try await api.send("POST", "games", json: EmptyRequest())
    }

    func join(_ code: String) async throws -> OnlineGame {
        do {
            return try await api.send("POST", "games/\(code)/join", json: EmptyRequest())
        } catch ServerError.refused(status: 404, _) {
            throw OnlineLobby.Failure.noSuchGame
        } catch ServerError.refused(status: 409, _) {
            throw OnlineLobby.Failure.gameIsFull
        }
    }

    func send(_ move: Move, ply: Int, to code: String) async throws {
        let request = MoveRequest(ply: ply, move: try OnlineMoves.pair(for: move))
        let _: OnlineGame = try await api.send("POST", "games/\(code)/moves", json: request)
    }

    func report(_ outcome: Outcome, ply: Int, to code: String) async throws {
        try await api.send("POST", "games/\(code)/end", json: EndReport(ply: ply, outcome: outcome.wireName))
    }

    func resign(_ code: String) async throws {
        let _: OnlineGame = try await api.send("POST", "games/\(code)/resign", json: EmptyRequest())
    }

    func draw(_ action: DrawAction, in code: String) async throws {
        let request = DrawRequest(action: action.rawValue)
        let _: OnlineGame = try await api.send("POST", "games/\(code)/draw", json: request)
    }

    func leave(_ code: String) async throws {
        do {
            try await api.send("DELETE", "games/\(code)")
        } catch ServerError.refused(status: 409, _), ServerError.refused(status: 404, _) {
            // Someone joined after all, or it is gone already: nothing to leave.
        }
    }

    func followLiveActivity(at token: String, opponentName: String, in code: String) async throws {
        let request = LiveActivityRequest(token: token, sandbox: DeviceRequest.isSandbox, opponentName: opponentName)
        try await api.send("PUT", "games/\(code)/live-activity", json: request)
    }

    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGame) -> Void) -> any OnlineWatch {
        GameSocket(api: api, code: code, onChange: onChange)
    }

    // MARK: - Random Match

    func findMatch(onWaiting: @escaping @MainActor (MatchOutlook) -> Void) async throws -> String {
        let socket = try await api.socket("queue/socket")
        let life = SocketLife()
        let keepingAlive = GameSocket.keepAlive(socket, life)
        defer {
            keepingAlive.cancel()
            socket.cancel(with: .normalClosure, reason: nil)
        }
        return try await withTaskCancellationHandler {
            while true {
                let message: URLSessionWebSocketTask.Message
                do {
                    message = try await socket.receive()
                    life.heard()
                } catch {
                    if Task.isCancelled { throw CancellationError() }
                    if (socket.response as? HTTPURLResponse)?.statusCode == 401 { api.sessionRefused() }
                    throw ServerError.unreachable
                }
                guard case .string(let text) = message,
                      let frame = try? HexChessAPI.decoder.decode(QueueFrame.self, from: Data(text.utf8))
                else { continue }
                if frame.t == "waiting" { onWaiting(frame.outlook) }
                if frame.t == "matched", let code = frame.code { return code }
            }
        } onCancel: {
            socket.cancel(with: .goingAway, reason: nil)
        }
    }

    // MARK: - Players

    func profile(of playerID: String) async throws -> PlayerProfile? {
        guard let player: PublicPlayer = try await api.find("players/\(playerID)") else { return nil }
        return PlayerProfile(
            name: player.name, country: player.country ?? "",
            photo: photo(of: player.id, avatar: player.avatar, photoURL: player.photoURL))
    }

    func leaderboard(limit: Int) async throws -> [LeaderboardEntry] {
        let answer: LeaderboardAnswer = try await api.get("leaderboard?limit=\(limit)")
        return answer.rows.map { row in
            LeaderboardEntry(
                id: row.id, name: row.name ?? "Player", country: row.country ?? "", elo: row.elo,
                photo: photo(of: row.id, avatar: row.avatar, photoURL: row.photoURL))
        }
    }

    /// The Google account's picture, or else the Game Center photo on the server: the order the
    /// player sees their own in (`Account.picture`).
    private func photo(of playerID: String, avatar: String?, photoURL: String?) -> PlayerPhoto? {
        if let url = photoURL.flatMap(URL.init(string:)) { return .url(url) }
        return avatar.map { .url(api.avatarURL(of: playerID, version: $0)) }
    }
}
