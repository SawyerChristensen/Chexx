package com.owlorchard.hexchess

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.referentialEqualityPolicy
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/// Plays a game. Holds it, takes the moves made on the board, asks the mode for the moves nobody
/// here makes, and tells each reaction what happened.
///
/// Knows nothing of sounds, files, achievements or the network: those are reactions. So "where does
/// the check sound happen?" has one answer, `SoundReaction`.
///
/// Main thread only, as the Swift's is `@MainActor`. What a view reads (`game`,
/// `isWaitingForOpponent`, `reviewed`) is snapshot state, as the Swift's is `@Observable`.
class GameController(game: Game, val mode: GameMode, private val reactions: List<GameReaction>) {
    var game: Game by mutableStateOf(game, referentialEqualityPolicy())
        private set

    /// A side nobody here plays is choosing its move.
    var isWaitingForOpponent: Boolean by mutableStateOf(false)
        private set

    /// The game as it stood after the move the player has stepped back to; nil while the board
    /// shows the game as it stands. Kept here, not by the board, which holds no game.
    var reviewed: Game? by mutableStateOf(null, referentialEqualityPolicy())
        private set

    /// Where the Swift's two `Task`s run: on the main thread, each begun after whatever began it
    /// has returned, as a `Task` is (so not `Dispatchers.Main.immediate`).
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var opponentTask: Job? = null
    private var endingTask: Job? = null

    /// The side at the bottom of the board.
    val orientation: Side get() = mode.orientation(game)

    /// The sides whose pieces can be picked up right now: nobody's, while the board shows an
    /// earlier move, or once the game is over.
    val movableSides: Set<Side>
        get() = if (isWaitingForOpponent || reviewed != null || game.outcome != null) emptySet() else mode.players.localSides

    /// What the board shows: the game, or the earlier move the player has stepped back to.
    val shownGame: Game get() = reviewed ?: game

    /// How many moves the board shows played.
    val shownPly: Int get() = shownGame.records.size

    /// Begins play, or carries on with a resumed game. If the side to move is nobody's here, asks
    /// for its move.
    fun start() {
        continuePlay()
    }

    /// A move made on the board. Ignored unless someone here is to move, and while the board
    /// shows an earlier move: what has been played is only looked at.
    fun play(move: Move) {
        if (reviewed != null || isWaitingForOpponent || mode.players[game.sideToMove] != Players.Player.person) return
        apply(move)
    }

    /// Someone here picked up the piece on `cell`, or put it down (nil).
    fun pickedUp(cell: Cell?) {
        if (game.outcome != null || isWaitingForOpponent ||
            mode.players[game.sideToMove] != Players.Player.person
        ) {
            return
        }
        mode.personIsThinking(game, holding = cell)
    }

    /// The same players, from the start.
    fun rematch() {
        stop()
        reviewed = null
        game = Game(game.variant)
        continuePlay()
    }

    // MARK: - Looking back

    /// Shows the game as it stood after its first `ply` moves, none for the start; the newest
    /// move, or past it, goes back to the game itself. The game goes on meanwhile, and the next
    /// move made in it, by anyone, brings the board back to it.
    fun show(ply: Int) {
        val ply = maxOf(0, ply)
        if (ply >= game.records.size) {
            reviewed = null
            return
        }
        if (ply == reviewed?.records?.size) return
        // Trusted, as the game itself was played: an opponent on 1.x may have made a move 2.0
        // would not.
        reviewed = try {
            Game(game.variant, trusting = game.moves.take(ply))
        } catch (_: Exception) {
            null
        }
    }

    /// One move back, or one on.
    fun step(by: Int) {
        show(ply = shownPly + by)
    }

    // MARK: - Taking a move back

    /// How many moves an undo takes back: as far as the last move made by someone here, so that
    /// they are to move again. One in pass and play; against the CPU its reply too, or the
    /// person's move alone while the CPU is still thinking about it. None if nobody here has moved.
    private val undoablePlies: Int
        get() {
            val last = game.records.indexOfLast { mode.players[it.piece.side] == Players.Player.person }
            return if (last < 0) 0 else game.records.size - last
        }

    /// Someone here may take a move back: where the mode has it, while the game goes on. Not once
    /// it is over, when its ending has been heard by every reaction and its win counted.
    val canUndo: Boolean get() = game.outcome == null && GameAction.undo in mode.actions && undoablePlies > 0

    /// Takes back the last move made here, and the CPU's reply to it if it has made one; whatever
    /// the CPU was thinking of playing is forgotten.
    fun undo() {
        if (!canUndo) return
        // Trusted, as `show(ply:)` is: a game resumed from 1.x may hold a move 2.0 would not make.
        val earlier = try {
            Game(game.variant, trusting = game.moves.dropLast(undoablePlies))
        } catch (_: Exception) {
            return
        }
        opponentTask?.cancel()
        opponentTask = null
        isWaitingForOpponent = false
        game = earlier
        reviewed = null
        for (reaction in reactions) reaction.tookBack(to = earlier)
        continuePlay()
    }

    // MARK: - Ending the game by hand

    /// Someone here may give the game up: against someone on another device, or the CPU, while
    /// it goes on.
    val canResign: Boolean get() = game.outcome == null && mode.canResign

    /// Someone here gives the game up. It ends when the mode says it has (`listenForEnding`):
    /// online, once the server has heard; against the CPU, at once.
    fun resign() {
        if (!canResign) return
        mode.resign()
    }

    /// Someone here may offer the opponent a draw.
    val canOfferDraw: Boolean get() = game.outcome == null && mode.canOfferDraw

    /// The draw offered and not yet answered, while the game goes on.
    val drawOffer: DrawOffer? get() = if (game.outcome == null) mode.drawOffer else null

    fun offerDraw() {
        if (!canOfferDraw) return
        mode.offerDraw()
    }

    /// Answers the draw the opponent offered. Accepted, the game ends when the mode says it has.
    fun answerDraw(accepting: Boolean) {
        if (drawOffer != DrawOffer.theirs) return
        mode.answerDraw(accepting = accepting)
    }

    /// The game is being left. Stops anything still thinking about it.
    fun stop() {
        opponentTask?.cancel()
        opponentTask = null
        endingTask?.cancel()
        endingTask = null
        isWaitingForOpponent = false
        mode.stop()
    }

    // MARK: - Playing

    /// - Parameter trusted: the opponent's move, which their rules allowed. See `GameMode.opponentMove`.
    private fun apply(move: Move, trusted: Boolean = false) {
        val (next, events) = try {
            if (trusted) game.playing(trusting = move) else game.playing(move)
        } catch (_: Exception) {
            return
        }
        game = next
        reviewed = null
        tell(events, of = next)
        continuePlay()
    }

    private fun tell(events: List<GameEvent>, of: Game) {
        for (event in events) {
            for (reaction in reactions) reaction.handle(event, of)
        }
    }

    private fun continuePlay() {
        // The mode may still be thinking about the position before the last move.
        if (game.outcome != null) {
            endingTask?.cancel()
            endingTask = null
            mode.gameEnded()
            return
        }
        listenForEnding()
        if (mode.players[game.sideToMove] == Players.Player.person) {
            mode.personIsThinking(game, holding = null)
        } else {
            askOpponent()
        }
    }

    private fun askOpponent() {
        val asked = game
        val mode = mode
        isWaitingForOpponent = true
        opponentTask = scope.launch {
            // The mode does its thinking somewhere other than here: this coroutine is on the main
            // thread. Cancelled, it ends at `opponentMove` or at the line after it.
            val move = mode.opponentMove(asked)
            if (!isActive) return@launch
            isWaitingForOpponent = false
            if (move != null) apply(move, trusted = true)
        }
    }

    /// Waits for the players to end the game as it stands, away from the board: a resignation, or
    /// a draw agreed. Asked again after every move, so that such an end comes after the moves made
    /// before it.
    private fun listenForEnding() {
        endingTask?.cancel()
        val asked = game
        val mode = mode
        endingTask = scope.launch {
            val outcome = mode.ending(after = asked)
            if (!isActive || outcome == null) return@launch
            endingTask = null
            end(outcome)
        }
    }

    private fun end(outcome: Outcome) {
        val (ended, events) = game.ended(outcome) ?: return
        opponentTask?.cancel()
        opponentTask = null
        isWaitingForOpponent = false
        game = ended
        reviewed = null
        tell(events, of = ended)
        mode.gameEnded()
    }
}
