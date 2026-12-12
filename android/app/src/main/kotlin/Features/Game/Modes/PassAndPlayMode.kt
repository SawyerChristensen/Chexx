package com.owlorchard.hexchess

/// Two people sharing one device. The board turns to face whoever is to move.
class PassAndPlayMode : GameMode {
    override val players = Players(white = Players.Player.person, black = Players.Player.person)
    override val saveSlot: SaveSlot? = SaveSlot.passAndPlay
    override val savedOpponent: SavedGame.Opponent = SavedGame.Opponent.passAndPlay
    override val actions: List<GameAction> = listOf(GameAction.undo)

    override fun orientation(game: Game): Side = game.sideToMove
}
