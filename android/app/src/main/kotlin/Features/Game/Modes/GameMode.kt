package com.owlorchard.hexchess

/// Who plays each side of a game.
data class Players(val white: Player, val black: Player) {
    enum class Player {
        /// Someone holding this device.
        person,
        cpu,

        /// Someone on another device, online or nearby; or, in a game only looked at, whoever
        /// played it (`ReplayMode`).
        remote,
    }

    /// The Swift's `players[side]`.
    operator fun get(side: Side): Player = if (side == Side.white) white else black

    /// The sides someone holding this device plays: only these can be moved on the board, and
    /// only their wins are celebrated.
    val localSides: Set<Side> get() = Side.entries.filter { this[it] == Player.person }.toSet()
}

/// What the players of a game can do to it from under the board, besides move (`GameControls`).
enum class GameAction {
    /// Take the last move back: where everyone who could object is on this device, or is the CPU.
    /// How far back is the controller's to say (`GameController.undo`).
    undo,
    resign,
    offerDraw,
}

/// A draw one player has offered and the other has not yet answered.
enum class DrawOffer {
    /// Offered from this device.
    ours,

    /// Offered to this device, to accept or decline.
    theirs,
}

/// A way of playing: who plays each side, where the game is kept, and how a side that nobody here
/// plays chooses its move. Adding a mode is one file beside this one, plus a menu row.
///
/// Everything here is called on the main thread, as the Swift's is `@MainActor`. The Swift's `in:`
/// labels are dropped, a Kotlin name being unable to be `in`: `orientation(game)`,
/// `opponentMove(game)`, `personIsThinking(game, holding = cell)`; `ending(after = game)` keeps its.
///
/// What a view reads while the game goes on (`canResign`, `canOfferDraw`, `drawOffer`) is read
/// again by Compose only if the mode keeps what it answers from in snapshot state
/// (`mutableStateOf`), as the Swift's are read from an `@Observable` match.
interface GameMode {
    val players: Players

    /// Where a game in progress is kept between launches. Nil if it is kept elsewhere.
    val saveSlot: SaveSlot?

    /// Who the opponent is, as a saved game records it. Read only when there is a `saveSlot`.
    val savedOpponent: SavedGame.Opponent

    /// The side at the bottom of the board.
    fun orientation(game: Game): Side

    /// The move for the side to move, which nobody here plays. Nil if there is none, or if the
    /// coroutine asking was cancelled (it may also throw its `CancellationException` on, which the
    /// controller takes as the same). It is played on trust, since an online opponent may be on
    /// 1.x, whose rules differ a little.
    suspend fun opponentMove(game: Game): Move? = null

    /// It is the turn of someone here. `holding` is the piece they hold, if any.
    fun personIsThinking(game: Game, holding: Cell?) {}

    /// The game is being left or started again. Stops anything still working on it.
    fun stop() {}

    /// The game on the board is over, and the screen still shows it. Stops anything still working
    /// on it, as `stop()` does, unless the mode has more to do before the game is left.
    fun gameEnded() {
        stop()
    }

    // MARK: Ending the game away from the board

    /// What this way of playing has under the board, in order: the buttons a game of it shows
    /// from first move to last, whether or not they can be pressed right now.
    val actions: List<GameAction> get() = emptyList()

    /// Someone here may give the game up: where the opponent is on another device, or is the CPU.
    val canResign: Boolean get() = false

    /// Someone here gives the game up. `ending(after:)` says when that has ended it.
    fun resign() {}

    /// Someone here may offer the opponent a draw now.
    val canOfferDraw: Boolean get() = false

    /// The draw offered and not yet answered, if there is one.
    val drawOffer: DrawOffer? get() = null

    fun offerDraw() {}

    /// Answers the draw offered to this device.
    fun answerDraw(accepting: Boolean) {}

    /// How the game ended, once its players have ended it themselves: one resigned, or a draw was
    /// agreed. Waits until then, and until `after` has every move made before that; nil if it
    /// never happens, or the coroutine asking was cancelled (or it throws its
    /// `CancellationException` on).
    suspend fun ending(after: Game): Outcome? = null
}
