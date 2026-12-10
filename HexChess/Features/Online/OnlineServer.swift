import Foundation
import HexChessCore

/// The server online games are played through, no wider than they need it
/// (`docs/CLOUDFLARE_PLAN.md` §7.3). It knows who is asking, picks the codes, referees the moves
/// and works out the ratings.
///
/// Live, it is the Hex Chess server (`WorkerServer`). In tests, UI tests and previews it is
/// `InMemoryServer`, which plays by the same rules in memory, so everything above this protocol
/// runs without a network.
@MainActor
protocol OnlineServer: AnyObject {
    // MARK: Games

    /// Nil if there is no such game.
    func game(_ code: String) async throws -> OnlineGame?
    /// A new game with a code the server picks, the player asking in Black's seat.
    func create() async throws -> OnlineGame
    /// Takes White's seat; or, for a player already seated, the game as it stands. Throws
    /// `OnlineLobby.Failure.noSuchGame` or `.gameIsFull`.
    func join(_ code: String) async throws -> OnlineGame
    /// One move, the `ply`th of the game, counted from 0. Sending one twice is harmless.
    func send(_ move: Move, ply: Int, to code: String) async throws
    /// The end this device saw, after `ply` moves: the server checks it against its own.
    func report(_ outcome: Outcome, ply: Int, to code: String) async throws
    /// Gives the game up: it ends, won by the other player. Again is harmless.
    func resign(_ code: String) async throws
    /// Offers a draw, or accepts or declines the one the other player offered. Throws if the
    /// server turns it down: no offer to accept, or an offer too soon after the last.
    func draw(_ action: DrawAction, in code: String) async throws
    /// Leaves a game nobody joined, so that no one can join it later. A game under way stays.
    func leave(_ code: String) async throws
    /// The Lock Screen's Live Activity of the game is reached by push at `token`, and names the
    /// opponent `opponentName`. The server sends it the board after each of the opponent's moves,
    /// and at the end the result: a locked phone has put the app to sleep.
    func followLiveActivity(at token: String, opponentName: String, in code: String) async throws
    /// Calls `onChange` with the game soon after it is called, then after every change, until the
    /// watch is cancelled.
    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGame) -> Void) -> any OnlineWatch

    // MARK: Random Match

    /// Waits until the server pairs the player with someone, and gives the code of their game.
    /// Cancelling the task leaves the queue.
    func findMatch() async throws -> String

    // MARK: Players

    /// Nil if there is no such player.
    func profile(of playerID: String) async throws -> PlayerProfile?
    /// The highest-rated players, best first.
    func leaderboard(limit: Int) async throws -> [LeaderboardEntry]
}

/// Something the server keeps telling us about until it is cancelled.
@MainActor
protocol OnlineWatch: AnyObject {
    func cancel()
}

/// A player's photo: the server's link to it, or, in memory, the JPEG itself.
enum PlayerPhoto: Equatable, Sendable {
    case url(URL)
    case jpeg(Data)
}

/// Another player as the game screen shows them.
struct PlayerProfile: Equatable, Sendable {
    var name: String?
    /// A region code such as "NZ", or empty.
    var country: String = ""
    /// Their Google picture, or their Game Center photo; nil for neither.
    var photo: PlayerPhoto?
}

/// One row of the leaderboard.
struct LeaderboardEntry: Identifiable, Equatable, Sendable {
    /// The player's id.
    let id: String
    let name: String
    let country: String
    let elo: Int
    /// Their Google picture, or their Game Center photo (Play Games on Android); nil for neither.
    let photo: PlayerPhoto?
}
