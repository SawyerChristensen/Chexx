package com.owlorchard.hexchess

/// Something that happens because of what happened in a game: a sound, a saved file, an
/// achievement. One small type each, so each has one place to look for it.
///
/// Called on the main thread. The Swift's `handle(_:in:)` is `handle(event, game)`, a Kotlin name
/// being unable to be `in`; `tookBack(to = game)` keeps its label.
interface GameReaction {
    /// - Parameter game: the game after the move that caused the event.
    fun handle(event: GameEvent, game: Game)

    /// The players took a move back, or two: `to` is the game as it stands now, still going on.
    /// Not an event of the game, which has no record of it; most reactions have nothing to do.
    fun tookBack(to: Game) {}
}

/// Every reaction a game played on this device has.
object GameReactions {
    /// The Swift's `all(for:rulesRevision:services:saves:)`: `all(mode, rulesRevision = …,
    /// services = …, saves = …)`.
    ///
    /// - Parameter rulesRevision: the rules the game began under, kept in its saves.
    fun all(
        mode: GameMode,
        rulesRevision: Int,
        services: GameServices,
        saves: SavedGames = SavedGames.live,
    ): List<GameReaction> {
        val reactions = mutableListOf<GameReaction>(
            SoundReaction(players = mode.players, sounds = services.sounds),
            HapticReaction(players = mode.players),
            AchievementReaction(players = mode.players, achievements = services.achievements),
            ReviewReaction(players = mode.players, reviews = services.reviews),
        )
        mode.saveSlot?.let { slot ->
            reactions.add(
                SaveReaction(
                    slot = slot, opponent = mode.savedOpponent, rulesRevision = rulesRevision, saves = saves,
                ),
            )
        }
        return reactions
    }
}
