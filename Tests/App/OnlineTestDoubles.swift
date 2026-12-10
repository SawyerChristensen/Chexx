import Foundation
import HexChessCore
import HexChessUI
import XCTest
@testable import HexChess

/// Someone signed in on a device, as the online code sees them.
@MainActor
final class FakeOnlinePlayer: OnlinePlayer {
    let playerID: String?
    let isGuest: Bool
    private(set) var ratings: [Int] = []

    init(_ playerID: String?, isGuest: Bool = false) {
        self.playerID = playerID
        self.isGuest = isGuest
    }

    func signedIn() async -> String? { playerID }

    func ratingChanged(to elo: Int) { ratings.append(elo) }
}

@MainActor
final class SpyLiveActivity: LiveActivityReporting {
    private(set) var started: [(gameID: String, game: LiveGame, photo: PlayerPhoto?)] = []
    private(set) var updates: [LiveGame] = []
    private(set) var finished: [LiveGame] = []
    private(set) var ends = 0
    /// Where the last activity started hands its push token, as ActivityKit would.
    private(set) var pushToken: (@MainActor @Sendable (String) -> Void)?

    func start(gameID: String, showing game: LiveGame, photo: PlayerPhoto?,
               pushToken: @escaping @MainActor @Sendable (String) -> Void) {
        started.append((gameID, game, photo))
        self.pushToken = pushToken
    }
    func update(_ game: LiveGame) { updates.append(game) }
    func finish(_ game: LiveGame) { finished.append(game) }
    func end() { ends += 1 }
}

/// One phone: its player, its own saved settings and what it was asked to do.
@MainActor
final class OnlineDevice {
    let player: FakeOnlinePlayer
    let achievements = SpyAchievementService()
    let liveActivity = SpyLiveActivity()
    let lastGame: LastOnlineGame
    let lobby: OnlineLobby

    /// Signed in as `playerID`, whom the server meets at the first request.
    init(_ playerID: String, on server: InMemoryServer, isGuest: Bool = false) {
        player = FakeOnlinePlayer(playerID, isGuest: isGuest)
        let suite = "OnlineTests.\(playerID)"
        UserDefaults().removePersistentDomain(forName: suite)
        lastGame = LastOnlineGame(defaults: UserDefaults(suiteName: suite)!)
        lobby = OnlineLobby(services: OnlineMatch.Services(
            server: server.session { (playerID, isGuest) }, player: player, achievements: achievements,
            liveActivity: liveActivity, lastGame: lastGame))
    }

    /// The game screen for `match`, without the sound, saves and the rest: the moves it makes go
    /// to the server, and its opponent's come from there.
    func play(_ match: OnlineMatch) -> GameController {
        let mode = OnlineMode(match: match)
        let controller = GameController(
            game: match.startingGame, mode: mode,
            reactions: [OnlineReaction(match: match, players: mode.players),
                        LiveActivityReaction(match: match, activity: liveActivity)])
        match.begin()
        controller.start()
        return controller
    }
}

struct TimedOut: Error {}

extension XCTestCase {
    /// Lets the server's and the matches' tasks run until `done`, for at most two seconds.
    @MainActor
    func waitFor(_ what: String, file: StaticString = #filePath, line: UInt = #line,
                 until done: () -> Bool) async throws {
        for _ in 0..<1000 where !done() { try await Task.sleep(for: .milliseconds(2)) }
        guard done() else {
            XCTFail("timed out waiting for \(what)", file: file, line: line)
            throw TimedOut()
        }
    }

    /// Fails unless `body` throws `expected`.
    @MainActor
    func assertFails<T>(with expected: OnlineLobby.Failure, file: StaticString = #filePath, line: UInt = #line,
                        _ body: () async throws -> T) async {
        do {
            _ = try await body()
            XCTFail("expected \(expected)", file: file, line: line)
        } catch let failure as OnlineLobby.Failure {
            XCTAssertEqual(failure, expected, file: file, line: line)
        } catch {
            XCTFail("expected \(expected), got \(error)", file: file, line: line)
        }
    }
}
