import Foundation
import HexChessCore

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

    func resign(_ code: String) async throws { try server.resign(code, by: try me()) }

    func draw(_ action: DrawAction, in code: String) async throws {
        try server.draw(action, in: code, by: try me())
    }

    func leave(_ code: String) async throws { server.leave(code, by: try me()) }

    func followLiveActivity(at token: String, opponentName: String, in code: String) async throws {
        try server.followLiveActivity(at: token, in: code, by: try me())
    }

    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGame) -> Void) -> any OnlineWatch {
        server.watch(code, onChange: onChange)
    }

    func findMatch(onWaiting: @escaping @MainActor (MatchOutlook) -> Void) async throws -> String {
        try await server.findMatch(by: try me(), onWaiting: onWaiting)
    }
    func profile(of playerID: String) async throws -> PlayerProfile? { server.profile(of: playerID) }
    func leaderboard(limit: Int) async throws -> [LeaderboardEntry] { server.leaderboard(limit: limit) }
}
