package com.owlorchard.hexchess

/// Keeps the game in its file after every move, and removes the file when the game ends, so that
/// only an unfinished game is offered to resume.
///
/// - Parameter rulesRevision: the rules the game began under. A game resumed from 1.x keeps 1.x's,
///   so that its earlier moves are replayed under the rules they were played by.
class SaveReaction(
    private val slot: SaveSlot,
    private val opponent: SavedGame.Opponent,
    private var rulesRevision: Int,
    private val saves: SavedGames,
) : GameReaction {
    override fun handle(event: GameEvent, game: Game) {
        when (event) {
            is GameEvent.moved -> {
                // The first move of a rematch: a new game, under today's rules.
                if (game.records.size == 1) rulesRevision = game.variant.rulesRevision
                if (game.outcome != null) return
                save(game)
            }
            is GameEvent.check -> {}
            is GameEvent.ended -> saves.delete(slot)
        }
    }

    /// The file holds the game as it stands, so a move taken back stays taken back after the app
    /// is quit. Back at the start there is nothing to resume, as before the first move.
    override fun tookBack(to: Game) {
        if (to.moves.isEmpty()) saves.delete(slot) else save(to)
    }

    private fun save(game: Game) {
        saves.save(
            SavedGame(
                variant = game.variant.id, rulesRevision = rulesRevision, moves = game.moves,
                opponent = opponent, savedAt = System.currentTimeMillis() / 1000.0,
            ),
            to = slot,
        )
    }
}
