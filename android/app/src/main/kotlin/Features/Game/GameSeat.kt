package com.owlorchard.hexchess

/// Who sits at one side of a game, as that side's bar shows them (`PlayerBar`) and the card at
/// the game's end names them (`GameOverCard`).
data class GameSeat(
    val side: Side,
    /// Their name, ending in their flag where they have one (`Country.name`).
    val name: String,
    /// Their photo. Without one the seat shows its side's king: the CPU, both sides of a game
    /// passed between two people, a stranger from Random Match, and anyone with no photo.
    val photo: PlayerPhoto? = null,
    val isCPU: Boolean = false,
    /// Their rating, shown online, where the game changes it; nil for a guest.
    val rating: Int? = null,
    /// Their id on the server, which the game's link carries so that whoever opens it sees their
    /// name and picture (`SharedGame`); nil for the CPU, two people sharing the device, someone
    /// nearby, and a stranger from Random Match, whose photo is not shown.
    val playerID: String? = null,
    /// Someone on another device, who has taken the seat.
    val isOpponentElsewhere: Boolean = false,
    /// Nobody has taken the seat yet: an online game still waiting for its second player.
    val isEmpty: Boolean = false,
    /// Known here only by their colour, or as "You": a name that says nothing to anyone who was
    /// not at the board, so the game written out leaves it unsaid (`GameTranscript`).
    val isNameless: Boolean = false,
)

/// The two seats of a game.
data class GameSeats(val white: GameSeat, val black: GameSeat) {
    /// The Swift's `seats[side]`.
    operator fun get(side: Side): GameSeat = if (side == Side.white) white else black

    /// Who plays `controller`'s game: the player on this device from `account`, an online
    /// opponent from `match`, someone nearby from `nearby`.
    constructor(controller: GameController, match: OnlineMatch?, nearby: NearbyMatch?, account: Account) : this(
        white = seat(Side.white, controller, match, nearby, account),
        black = seat(Side.black, controller, match, nearby, account),
    )

    /// Who played a game opened from its link (`GameReplay`): as the server knows them now, where
    /// the link has their id and the server has answered; else by the name in the link; else by
    /// their colour.
    constructor(replay: GameReplay) : this(white = seat(Side.white, replay), black = seat(Side.black, replay))

    companion object {
        private fun seat(
            side: Side, controller: GameController, match: OnlineMatch?, nearby: NearbyMatch?, account: Account,
        ): GameSeat {
            val players = controller.mode.players
            return when (players[side]) {
                Players.Player.cpu -> {
                    val level = (controller.mode as? CPUMode)?.level ?: CPULevel.medium
                    GameSeat(side = side, name = level.localizedName, isCPU = true)
                }
                Players.Player.remote ->
                    if (match != null) {
                        opponent(match, side = side)
                    } else {
                        GameSeat(
                            side = side, name = nearby?.opponentName?.takeIf { it.isNotEmpty() } ?: unknown,
                            photo = nearby?.opponentPhoto?.let { PlayerPhoto.jpeg(it) }, isOpponentElsewhere = true,
                        )
                    }
                Players.Player.person ->
                    // Two people sharing the device are known by their colours.
                    if (players.localSides.size != 1) {
                        GameSeat(side = side, name = name(of = side), isNameless = true)
                    } else {
                        player(account, side = side, isRated = match != null)
                    }
            }
        }

        /// The player on this device. Their rating only online, where it is at stake.
        private fun player(account: Account, side: Side, isRated: Boolean): GameSeat {
            val name = account.displayName.ifEmpty { L("You") }
            return GameSeat(
                side = side, name = Country.name(name, withFlagOf = account.country), photo = account.picture,
                rating = if (isRated && !account.isGuest) account.elo else null, playerID = account.playerID,
                isNameless = account.displayName.isEmpty(),
            )
        }

        /// The online opponent: until someone joins, an empty seat; a stranger's photo is not shown.
        private fun opponent(match: OnlineMatch, side: Side): GameSeat {
            val opponent = match.opponent
                ?: return GameSeat(side = side, name = L("Waiting for opponent"), isEmpty = true)
            return GameSeat(
                side = side, name = Country.name(opponent.displayName, withFlagOf = opponent.country),
                photo = if (match.isRandomMatch) null else opponent.photo, rating = match.opponentRating,
                playerID = if (match.isRandomMatch) null else match.opponentID, isOpponentElsewhere = true,
            )
        }

        private fun seat(side: Side, replay: GameReplay): GameSeat {
            val player = replay.shared[side]
            val profile = replay.profiles[side]
            // The link's name ends in the flag it had when the game was shared (`transcriptName`).
            val name = profile?.name?.let { Country.name(it, withFlagOf = profile.country) } ?: player.name
            return GameSeat(
                side = side, name = name ?: name(of = side), photo = profile?.photo,
                playerID = player.id, isNameless = name == null,
            )
        }

        private val unknown: String get() = L("Unknown Player")

        /// "White" or "Black".
        fun name(of: Side): String = L(if (of == Side.white) "white" else "black")
    }
}

/// "Easy", "Medium", "Hard" or "Brutal", as the single-player menu's picker names it.
val CPULevel.localizedName: String
    get() = when (this) {
        CPULevel.easy -> L("Easy")
        CPULevel.hard -> L("Hard")
        CPULevel.extraHard -> L("Brutal")
        else -> L("Medium")
    }
