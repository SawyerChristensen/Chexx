package com.owlorchard.hexchess

/// Someone here against someone on a device nearby, over Bluetooth. The board faces the side played
/// here, and the other side's moves come from that device, through the match.
class NearbyMode(val match: NearbyMatch) : GameMode {
    override val players: Players =
        if (match.side == Side.white) {
            Players(white = Players.Player.person, black = Players.Player.remote)
        } else {
            Players(white = Players.Player.remote, black = Players.Player.person)
        }

    /// Neither device keeps it: a game nearby is played out while the two are together.
    override val saveSlot: SaveSlot? = null
    override val savedOpponent = SavedGame.Opponent.passAndPlay

    override fun orientation(game: Game): Side = match.side

    override suspend fun opponentMove(game: Game): Move? = match.move(after = game.moves)

    override fun stop() {
        match.leave()
    }

    /// No draw by agreement nearby: the two can say so across the table, and one resign.
    override val actions: List<GameAction> = listOf(GameAction.resign)

    /// Until the other player has gone, when there is nobody to tell. (Snapshot state of the
    /// match's, so a view that reads it is drawn again when they go.)
    override val canResign: Boolean get() = !match.opponentLeft

    override fun resign() {
        match.resign()
    }

    override suspend fun ending(after: Game): Outcome? = match.ending(after = after.moves)
}
