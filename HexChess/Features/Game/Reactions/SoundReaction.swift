import Foundation
import HexChessCore
import HexChessUI
import enum HexChessKit.SettingsKey

/// A click for each move, a chime for check, and a fanfare or a sigh at the end.
@MainActor
final class SoundReaction: GameReaction {
    private let players: Players
    private let defaults: UserDefaults
    private let sounds = SoundEffects()

    init(players: Players, defaults: UserDefaults = .standard) {
        self.players = players
        self.defaults = defaults
    }

    func handle(_ event: GameEvent, in game: Game) {
        // Read each time, so turning sounds off in the middle of a game takes effect at once.
        // On by default, as the settings switch shows it.
        guard defaults.object(forKey: SettingsKey.soundEffectsEnabled.name) as? Bool ?? true else { return }

        switch event {
        case .moved:
            sounds.play(.move)
        case .check:
            sounds.play(.check)
        case .ended(let outcome):
            // A draw sounds like a loss, as it always has.
            let won = outcome.winner.map { players[$0] == .person } ?? false
            sounds.play(won ? .win : .loss)
        }
    }
}
