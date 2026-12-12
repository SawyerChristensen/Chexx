package com.owlorchard.hexchess

/// A finished game opened from its link, to step through (`GameReplay`). Nobody here plays either
/// side, so no piece can be picked up, and it is kept nowhere: it has no reactions either
/// (`GameSetup`), so nothing is saved, counted, earned or played aloud. White is at the bottom, as
/// a game is written down.
class ReplayMode : GameMode {
    override val players = Players(white = Players.Player.remote, black = Players.Player.remote)
    override val saveSlot: SaveSlot? = null
    override val savedOpponent: SavedGame.Opponent = SavedGame.Opponent.passAndPlay

    override fun orientation(game: Game): Side = Side.white
}
