import Foundation
import HexChessCore

/// Something that happens because of what happened in a game: a sound, a saved file, an
/// achievement. One small type each, so each has one place to look for it.
@MainActor
protocol GameReaction {
    /// - Parameter game: the game after the move that caused the event.
    func handle(_ event: GameEvent, in game: Game)

    /// The players took a move back, or two: `game` is the game as it stands now, still going on.
    /// Not an event of the game, which has no record of it; most reactions have nothing to do.
    func tookBack(to game: Game)
}

extension GameReaction {
    func tookBack(to game: Game) {}
}

/// Every reaction a game played on this device has.
@MainActor
enum GameReactions {
    /// - Parameter rulesRevision: the rules the game began under, kept in its saves.
    static func all(
        for mode: any GameMode, rulesRevision: Int, services: GameServices,
        saves: SavedGames = .live, defaults: UserDefaults = .standard
    ) -> [any GameReaction] {
        var reactions: [any GameReaction] = [
            SoundReaction(players: mode.players, defaults: defaults),
            HapticReaction(players: mode.players),
            AchievementReaction(players: mode.players, achievements: services.achievements),
            ReviewReaction(players: mode.players, reviews: services.reviews),
        ]
        if let slot = mode.saveSlot {
            reactions.append(SaveReaction(
                slot: slot, opponent: mode.savedOpponent, rulesRevision: rulesRevision, saves: saves))
        }
        return reactions
    }
}
