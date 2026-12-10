import Foundation
import HexChessCore
import HexChessUI

/// A click for each move, a chime for check, and a fanfare or a sigh at the end.
@MainActor
final class SoundReaction: GameReaction {
    private let players: Players
    private let settings: UserDefaults
    private let sounds: SoundEffects?

    /// - Parameters:
    ///   - sounds: the app's, which outlives the game, so that no player is let go of mid-sound
    ///     when the game is (`SoundEffects`); nil plays nothing.
    ///   - settings: where Settings ▸ Sound Effects is kept: the defaults the app shares with its
    ///     iMessage app.
    init(players: Players, sounds: SoundEffects?, settings: UserDefaults = .appGroup) {
        self.players = players
        self.sounds = sounds
        self.settings = settings
    }

    /// Read each time, so turning sounds off in the middle of a game takes effect at once.
    /// On by default, as the settings switch shows it.
    private var isOn: Bool { settings.isOn(.soundEffectsEnabled) }

    /// A piece put back clicks as a piece put down does.
    func tookBack(to game: Game) {
        if isOn { sounds?.play(.move) }
    }

    func handle(_ event: GameEvent, in game: Game) {
        guard isOn else { return }

        switch event {
        case .moved:
            sounds?.play(.move)
        case .check:
            sounds?.play(.check)
        case .ended(let outcome):
            // A draw sounds like a loss, as it always has.
            let won = game.variant.winner(of: outcome).map { players[$0] == .person } ?? false
            sounds?.play(won ? .win : .loss)
        }
    }
}
