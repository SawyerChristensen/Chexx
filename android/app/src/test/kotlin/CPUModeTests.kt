package com.owlorchard.hexchess

import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.TimeSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/// Playing the CPU: the menu's choices reaching the game, giving a game up, and the board staying
/// alive while the CPU thinks.
class CPUModeTests {
    private lateinit var saves: SavedGames

    /// What the menu last chose, where the Swift's tests have a `UserDefaults` of their own.
    private val defaults = mutableMapOf<String, String>()

    @Before
    fun setUp() {
        saves = SavedGames(directory = TestGames.folder())
    }

    @After
    fun tearDown() {
        saves.directory.deleteRecursively()
    }

    private fun begin(setup: GameSetup): Pair<GameController, CPUMode> {
        val controller = setup.makeController(
            services = GameServices.disconnected, saves = saves, chosen = TestGames.choices(defaults),
        )
        return controller to (controller.mode as CPUMode)
    }

    private fun choose(side: String, level: String) {
        defaults[SettingsKey.singlePlayerHumanColor.name] = side
        defaults[SettingsKey.cpuLevel.name] = level
    }

    private fun now(): Double = System.currentTimeMillis() / 1000.0

    // MARK: - The menu's choices

    @Test
    fun testUntilChosenThePersonPlaysWhiteAgainstMedium() = onMain {
        val (_, mode) = begin(GameSetup.cpu(resume = false))

        assertEquals(Side.white, mode.person)
        assertEquals(CPULevel.medium, mode.level)
        assertEquals(Players(white = Players.Player.person, black = Players.Player.cpu), mode.players)
    }

    @Test
    fun testANewGameTakesTheSideAndLevelChosenInTheMenu() = onMain {
        choose(side = "black", level = "extraHard")

        val (controller, mode) = begin(GameSetup.cpu(resume = false))

        assertEquals(CPULevel.extraHard, mode.level)
        assertEquals("the board faces the person", Side.black, controller.orientation)
        assertEquals(SavedGame.Opponent.cpu(side = Side.white, level = "extraHard"), mode.savedOpponent)
        controller.stop()
    }

    @Test
    fun testAResumedGameKeepsTheSideAndLevelItBeganWith() = onMain {
        val moves = Variant.glinski.moves("f5 f6")
        saves.save(
            SavedGame(
                variant = Variant.glinski.id, rulesRevision = 2, moves = moves,
                opponent = SavedGame.Opponent.cpu(side = Side.white, level = "hard"), savedAt = now(),
            ),
            to = SaveSlot.singlePlayer,
        )
        choose(side = "white", level = "easy")

        val (controller, mode) = begin(GameSetup.cpu(resume = true))

        assertEquals(Side.black, mode.person)
        assertEquals(CPULevel.hard, mode.level)
        assertEquals(moves, controller.game.moves)
    }

    // ANDROID: no `testA1xGameKeepsItsSideAndTakesTheChosenLevel`: there was no 1.x on Android, and
    // `SavedGame` reads no file of its (`SavedGame(data:legacyOpponent:)`).

    @Test
    fun testANewGameThrowsAwayTheSavedOne() = onMain {
        saves.save(
            SavedGame(
                variant = Variant.glinski.id, rulesRevision = 2, moves = Variant.glinski.moves("f5 f6"),
                opponent = SavedGame.Opponent.cpu(side = Side.black, level = "medium"), savedAt = now(),
            ),
            to = SaveSlot.singlePlayer,
        )

        val (controller, _) = begin(GameSetup.cpu(resume = false))

        assertTrue(controller.game.moves.isEmpty())
        assertFalse(saves.exists(SaveSlot.singlePlayer))
    }

    // MARK: - Giving the game up

    /// Through the menu's own setup: the flag under the board ends the game as the person's loss,
    /// and its file goes, so the menu offers nothing to resume.
    @Test
    fun testResigningToTheCPUEndsTheGameAndLeavesNothingToResume() = onMain {
        choose(side = "white", level = "easy")
        val (controller, mode) = begin(GameSetup.cpu(resume = false))
        assertEquals(listOf(GameAction.undo, GameAction.resign), mode.actions)
        controller.start()
        controller.play(Variant.glinski.move("e4 e5"))
        wait { controller.game.moves.size == 2 }
        assertTrue(saves.exists(SaveSlot.singlePlayer))
        assertTrue(controller.canResign)

        controller.resign()
        wait { controller.game.outcome != null }

        assertEquals(Outcome.resignation(winner = Side.black), controller.game.outcome)
        assertEquals("the moves stay, to look back over", 2, controller.game.moves.size)
        assertEquals(emptySet<Side>(), controller.movableSides)
        assertFalse("a game that is over is neither given up nor undone", controller.canResign || controller.canUndo)
        assertFalse("a game given up is not offered to resume", saves.exists(SaveSlot.singlePlayer))
    }

    /// Given up the moment the move is made, before the controller listens for the new position
    /// and while the CPU thinks: the game still ends, the reply is never played, and the loss
    /// earns nothing.
    @Test
    fun testResigningWhileTheCPUThinksEndsTheGameBeforeItsReply() = onMain {
        val mode = CPUMode(person = Side.white, level = CPULevel.easy, variant = Variant.glinski, pace = 300.milliseconds)
        val reaction = RecordingReaction()
        val achievements = SpyAchievementService()
        val controller = GameController(
            game = Game(Variant.glinski), mode = mode,
            reactions = listOf(reaction, AchievementReaction(players = mode.players, achievements = achievements)),
        )
        controller.start()
        controller.play(Variant.glinski.move("e4 e5"))
        assertTrue(controller.isWaitingForOpponent)

        controller.resign()
        wait { controller.game.outcome != null }

        assertEquals(Outcome.resignation(winner = Side.black), controller.game.outcome)
        assertFalse(controller.isWaitingForOpponent)
        delay(500)
        assertEquals("what the CPU was thinking of playing is forgotten", 1, controller.game.moves.size)
        assertEquals(GameEvent.ended(Outcome.resignation(winner = Side.black)), reaction.events.last())
        assertEquals("the person's move, and the end, once", 2, reaction.events.size)
        assertEquals(emptyList<AchievementID>(), achievements.unlocked)
        assertEquals(emptyList<String?>(), achievements.recordedWins)
    }

    /// The resignation ends the game it was made in, and not the rematch after it.
    @Test
    fun testARematchAfterResigningIsANewGame() = onMain {
        val mode = CPUMode(person = Side.white, level = CPULevel.easy, variant = Variant.glinski, pace = Duration.ZERO)
        val controller = GameController(game = Game(Variant.glinski), mode = mode, reactions = emptyList())
        controller.start()
        controller.play(Variant.glinski.move("e4 e5"))
        wait { controller.game.moves.size == 2 }
        controller.resign()
        wait { controller.game.outcome != null }

        controller.rematch()
        delay(100)

        assertNull(controller.game.outcome)
        assertTrue(controller.game.moves.isEmpty())
        assertEquals(setOf(Side.white), controller.movableSides)
        controller.play(Variant.glinski.move("f5 f6"))
        wait { controller.game.moves.size == 2 }
        assertEquals("the CPU plays on", 2, controller.game.moves.size)
        assertNull(controller.game.outcome)

        controller.resign()
        wait { controller.game.outcome != null }
        assertEquals("and can be given up in its turn", Outcome.resignation(winner = Side.black), controller.game.outcome)
    }

    /// A move taken back does not take the flag with it.
    @Test
    fun testAGameWithAMoveTakenBackCanStillBeGivenUp() = onMain {
        val mode = CPUMode(person = Side.black, level = CPULevel.easy, variant = Variant.glinski, pace = Duration.ZERO)
        val controller = GameController(game = Game(Variant.glinski), mode = mode, reactions = emptyList())
        controller.start()
        wait { controller.game.moves.size == 1 }
        controller.play(Variant.glinski.move("e7 e6"))
        wait { controller.game.moves.size == 3 }
        controller.undo()
        assertEquals(1, controller.game.moves.size)

        controller.resign()
        wait { controller.game.outcome != null }

        assertEquals("the CPU, playing White, wins", Outcome.resignation(winner = Side.white), controller.game.outcome)
        assertEquals(1, controller.game.moves.size)
    }

    // MARK: - Off the main thread

    /// A search on the main thread plays the very same move, so nothing but the clock can tell:
    /// the board would freeze for as long as the CPU thought.
    @Test
    fun testTheMainThreadKeepsRunningWhileTheCPUThinks() = onMain {
        // Out of the opening book, where Brutal thinks for its full two seconds.
        val game = Game(Variant.glinski, replaying = TestGames.whiteMatesInNine.take(8))
        val mode = CPUMode(person = Side.black, level = CPULevel.extraHard, variant = Variant.glinski, pace = Duration.ZERO)
        val heartbeat = Heartbeat()

        val started = TimeSource.Monotonic.markNow()
        val move = mode.opponentMove(game)
        val thinking = started.elapsedNow()
        heartbeat.stop()

        assertNotNull(move)
        assertTrue("too quick to tell: $thinking", thinking > 500.milliseconds)
        assertTrue(
            "the main thread stopped while the CPU thought: ${heartbeat.longestGap}",
            heartbeat.longestGap < 250.milliseconds,
        )
    }

    @Test
    fun testTheCPUWaitsForThePersonsPieceToLand() = onMain {
        val mode = CPUMode(person = Side.black, level = CPULevel.easy, variant = Variant.glinski, pace = 400.milliseconds)
        val started = TimeSource.Monotonic.markNow()

        val move = mode.opponentMove(Game(Variant.glinski)) // from the book: no thinking

        assertNotNull(move)
        assertTrue(started.elapsedNow() >= 400.milliseconds)
    }
}

/// Ticks on the main thread every 10 ms, and keeps the longest wait between two ticks.
///
/// The first wait is from when this is made, and the last ends when it is stopped: a search that
/// held the main thread from before the first tick until the move came back, which would let no
/// tick run at all, is the longest wait there could be, and counts.
private class Heartbeat {
    var longestGap: Duration = Duration.ZERO
        private set
    private var last = TimeSource.Monotonic.markNow()
    private val task: Job = CoroutineScope(Dispatchers.Main).launch {
        while (isActive) {
            delay(10)
            tick()
        }
    }

    private fun tick() {
        longestGap = maxOf(longestGap, last.elapsedNow())
        last = TimeSource.Monotonic.markNow()
    }

    fun stop() {
        task.cancel()
        tick()
    }
}
