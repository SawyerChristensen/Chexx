package com.owlorchard.hexchess

import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.TimeSource
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/// Someone here against the CPU. The board faces the person, whichever side they play.
///
/// The search runs on `CPUPlayer`, which keeps a thread of its own (the Swift's is an actor), so
/// it never runs on the main thread: a search there plays the same move and freezes the board for
/// as long as it takes, up to two seconds.
///
/// - Parameter pace: the least time from the person's move to the CPU's, so that the person's
///   piece has landed before the CPU's sets off. A reply from the opening book is otherwise
///   instant.
class CPUMode(
    val person: Side,
    val level: CPULevel,
    variant: Variant,
    private val pace: Duration = 350.milliseconds,
) : GameMode {
    override val players: Players =
        if (person == Side.white) {
            Players(white = Players.Player.person, black = Players.Player.cpu)
        } else {
            Players(white = Players.Player.cpu, black = Players.Player.person)
        }
    override val saveSlot: SaveSlot? = SaveSlot.singlePlayer

    /// A move can be taken back against the CPU, as chess.com lets its bots' opponents (Sawyer,
    /// December 2026), and the game earns what it would have earned without. The person can give
    /// the game up too: it ends at once, as a loss, and leaves nothing to resume.
    override val actions: List<GameAction> = listOf(GameAction.undo, GameAction.resign)

    private val cpu = CPUPlayer(level = level, variant = variant)

    /// Where pondering is begun from: the main thread, which only waits for the CPU's own.
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var ponderTask: Job? = null

    /// The person has given up the game being played, and the controller has yet to end it.
    private var hasResigned = false

    /// Whoever is waiting to hear that: the controller, for the game as it stands.
    private var resignation: CompletableDeferred<Unit>? = null

    override val savedOpponent: SavedGame.Opponent
        get() = SavedGame.Opponent.cpu(side = person.opponent, level = level.id)

    override fun orientation(game: Game): Side = person

    /// Cancelled, it answers nil, or ends where it waits with the coroutine's
    /// `CancellationException`: no move is played either way.
    override suspend fun opponentMove(game: Game): Move? {
        val asked = TimeSource.Monotonic.markNow()
        // Waits for the CPU's thread to finish the pass it is on, which stops as soon as it is
        // cancelled.
        stopPondering()
        val move = cpu.move(game)
        delay(pace - asked.elapsedNow())
        return if (currentCoroutineContext().isActive) move else null
    }

    /// Thinks about the person's position while they do, so the reply comes sooner. Picking up a
    /// piece starts again from that piece's moves, the likeliest to be played.
    override fun personIsThinking(game: Game, holding: Cell?) {
        stopPondering()
        val cpu = cpu
        ponderTask = scope.launch { cpu.ponder(on = game, pickedUp = holding) }
    }

    /// Also when the game has ended, or is started again: a resignation ends the game it was made
    /// in, and not the rematch after it.
    override fun stop() {
        stopPondering()
        hasResigned = false
    }

    // MARK: Giving the game up

    override val canResign: Boolean = true

    /// There is nobody to ask: the game is over as soon as the controller hears.
    override fun resign() {
        hasResigned = true
        resignation?.complete(Unit)
    }

    /// The CPU wins once the person gives up. Asked again after every move, the earlier asking
    /// cancelled, so only the newest is kept.
    override suspend fun ending(after: Game): Outcome? {
        val heard = CompletableDeferred<Unit>()
        resignation = heard
        // Given up between two askings, while nobody was listening.
        if (hasResigned) heard.complete(Unit)
        heard.await()
        return Outcome.resignation(winner = person.opponent)
    }

    private fun stopPondering() {
        ponderTask?.cancel()
        ponderTask = null
    }
}
