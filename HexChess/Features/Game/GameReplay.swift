import HexChessCore
import HexChessFormats
import Observation

/// A finished game opened from its link (`SharedGame`), to step through: the game, and who played
/// it. The link is the whole game; no server keeps it. Where it carries a player's id on the Hex
/// Chess server, and the server can be reached, their name and picture are asked for as they are
/// now (`begin()`); until it answers, and with no network, they are known by the name in the link,
/// or else by their colour (`GameSeats.init(replay:)`).
///
/// `GameSetup.replay` shows it in the Play tab as a game that is over, with nothing reacting to it
/// (`ReplayMode`).
@MainActor
@Observable
final class GameReplay {
    let shared: SharedGame
    /// The game, played again from the link's moves, and over.
    let game: Game
    /// The players as the server knows them now, once it has answered.
    private(set) var profiles: [Side: PlayerProfile] = [:]

    @ObservationIgnored private let profile: @MainActor (String) async -> PlayerProfile?
    @ObservationIgnored private var hasBegun = false

    /// Nil for a link whose moves are no game, or leave it still going (`SharedGame.game()`).
    ///
    /// - Parameter profile: a player as the server knows them, by their id; nil with nobody of
    ///   that id, or no server to ask (`OnlineLobby.profile(of:)`).
    init?(_ shared: SharedGame, profile: @escaping @MainActor (String) async -> PlayerProfile?) {
        guard let game = try? shared.game() else { return nil }
        self.shared = shared
        self.game = game
        self.profile = profile
    }

    /// Asks the server who the players are now. Called once, as the game is shown.
    func begin() {
        guard !hasBegun else { return }
        hasBegun = true
        for side in Side.allCases {
            guard let id = shared[side].id else { continue }
            Task { [weak self, profile] in
                guard let found = await profile(id) else { return }
                self?.profiles[side] = found
            }
        }
    }
}

extension GameReplay: Hashable {
    nonisolated static func == (a: GameReplay, b: GameReplay) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
