package com.owlorchard.hexchess

import java.io.File
import java.nio.file.Files
import java.util.concurrent.Executors
import kotlin.time.Duration
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.setMain

/// The tests' main thread: one thread of its own, which `Dispatchers.Main` is for as long as the
/// tests run, so that a test, the controller's coroutines and a mode's take turns on it as an
/// XCTest's `@MainActor` test and the app's tasks do. The clock is the real one: the CPU thinks on
/// its own thread, in its own time.
object TestMain {
    private val dispatcher = Executors.newSingleThreadExecutor { work ->
        Thread(work, "test-main").apply { isDaemon = true }
    }.asCoroutineDispatcher()

    init {
        @OptIn(ExperimentalCoroutinesApi::class)
        Dispatchers.setMain(dispatcher)
    }

    fun run(test: suspend CoroutineScope.() -> Unit) = runBlocking(dispatcher) { test() }
}

/// Runs `test` on the tests' main thread: a Swift test of a `@MainActor` class.
fun onMain(test: suspend CoroutineScope.() -> Unit) = TestMain.run(test)

/// Lets the controller's coroutines run until `done`, for at most two seconds.
suspend fun wait(until: () -> Boolean) {
    repeat(200) {
        if (until()) return
        delay(10)
    }
}

/// Records what it was asked to do instead of doing it.
class SpyAchievementService : AchievementService {
    val unlocked = mutableListOf<AchievementID>()
    val recordedWins = mutableListOf<String?>()

    override fun unlock(achievement: AchievementID) {
        unlocked.add(achievement)
    }

    override fun recordWin(openingKey: String?) {
        recordedWins.add(openingKey)
    }
}

class SpyReviewPrompting : ReviewPrompting {
    /// How long each ask was told to wait.
    val waits = mutableListOf<Duration>()
    val requests: Int get() = waits.size

    override fun requestReview(after: Duration) {
        waits.add(after)
    }
}

/// Remembers every event, and the number of moves played when it came.
class RecordingReaction : GameReaction {
    data class Heard(val event: GameEvent, val moves: Int)

    val heard = mutableListOf<Heard>()

    /// How many moves the game had left each time one was taken back.
    val takenBack = mutableListOf<Int>()

    val events: List<GameEvent> get() = heard.map { it.event }

    override fun handle(event: GameEvent, game: Game) {
        heard.add(Heard(event, game.moves.size))
    }

    override fun tookBack(to: Game) {
        takenBack.add(to.moves.size)
    }
}

/// A mode whose opponent plays the moves it is given, in order.
class ScriptedMode(override val players: Players, replies: List<Move> = emptyList()) : GameMode {
    override val saveSlot: SaveSlot? = null
    override val savedOpponent: SavedGame.Opponent = SavedGame.Opponent.passAndPlay
    val replies = replies.toMutableList()

    /// How long the opponent takes to answer.
    var thinkingTime: Duration = Duration.ZERO
    val held = mutableListOf<Cell?>()
    var stops = 0
        private set

    override fun orientation(game: Game): Side = Side.white

    override suspend fun opponentMove(game: Game): Move? {
        // As the Swift's `try? await Task.sleep`: cancelled, it answers all the same, and the
        // controller takes no notice.
        try {
            delay(thinkingTime)
        } catch (_: CancellationException) {
        }
        return if (replies.isEmpty()) null else replies.removeAt(0)
    }

    override fun personIsThinking(game: Game, holding: Cell?) {
        held.add(holding)
    }

    override fun stop() {
        stops += 1
    }

    // Ending the game away from the board: what the test says the players did, told to whoever
    // waits once the board has `endsAfter` moves.
    override var actions: List<GameAction> = emptyList()
    override var canResign = false
    override var canOfferDraw = false
    override var drawOffer: DrawOffer? = null
    var resignations = 0
        private set
    var offers = 0
        private set
    val answers = mutableListOf<Boolean>()

    /// How the players end the game, and after how many moves.
    data class End(val outcome: Outcome, val after: Int)

    var end: End? = null
        set(value) {
            field = value
            for (waiter in waiters) waiter.trySend(Unit)
        }
    private val waiters = mutableListOf<Channel<Unit>>()

    override fun resign() {
        resignations += 1
    }

    override fun offerDraw() {
        offers += 1
    }

    override fun answerDraw(accepting: Boolean) {
        answers.add(accepting)
    }

    override suspend fun ending(after: Game): Outcome? {
        val waiter = Channel<Unit>(Channel.UNLIMITED)
        waiters.add(waiter)
        waiter.trySend(Unit)
        for (told in waiter) {
            val end = end
            if (end != null && after.moves.size >= end.after) return end.outcome
        }
        return null
    }
}

/// A move written as two tile names, such as "f5 f6", or "f10 f11=5" with a piece number.
fun Variant.move(text: String): Move {
    val parts = text.split(" ")
    val to = parts[1].split("=")
    return Move(
        from = board.cell(named = parts[0])!!, to = board.cell(named = to[0])!!,
        promotion = if (to.size == 2) PieceKind.ID(rawValue = to[1].toInt()) else null,
    )
}

fun Variant.moves(text: String): List<Move> = text.split(",").map { move(it.trim()) }

object TestGames {
    /// White, the CPU at Hard, mates in nine against a Black that helps:
    /// e5 Ng9 Nf4 Rh8 d5 Rd8 i4 Re8 g5 g6 Bxk7 Ri5 Bxh8+ Bxh8 Nxg6 Rh6 Nxi7#.
    val whiteMatesInNine: List<Move> = Variant.glinski.moves(
        "e4 e5, d9 g9, h1 f4, i8 h8, d3 d5, c8 d8, i2 i4, d8 e8, g4 g5, g7 g6, f3 k7, e8 i5, k7 h8, f9 h8, f4 g6, i5 h6, g6 i7",
    )

    /// A temporary folder for saved games, removed when the test ends.
    fun folder(): File = Files.createTempDirectory("HexChessTests").toFile()

    /// The menu's choices as a test made them, where the Swift's tests have a `UserDefaults` of
    /// their own: the keys are the same.
    fun choices(chosen: Map<String, String> = emptyMap()) = GameSetup.MenuChoices(string = { chosen[it] })
}
