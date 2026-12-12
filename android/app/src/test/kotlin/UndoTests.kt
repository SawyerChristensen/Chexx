package com.owlorchard.hexchess

import java.io.File
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.delay
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/// Taking a move back: one move in pass and play, against the CPU its reply too, and nothing where
/// the opponent is on another device. The game then goes on as if the move had never been made:
/// its saved file follows, and it earns what it would have earned (Sawyer, December 2026).
class UndoTests {
    private val glinski = Variant.glinski
    private lateinit var saves: SavedGames

    @Before
    fun setUp() {
        saves = SavedGames(directory = TestGames.folder())
    }

    @After
    fun tearDown() {
        saves.directory.deleteRecursively()
    }

    private fun controller(mode: GameMode): Pair<GameController, RecordingReaction> {
        val reaction = RecordingReaction()
        return GameController(game = Game(Variant.glinski), mode = mode, reactions = listOf(reaction)) to reaction
    }

    /// The CPU, as far as the controller can tell: it answers with `replies`, and has Undo.
    private fun cpu(
        players: Players = Players(white = Players.Player.person, black = Players.Player.cpu), replies: String,
    ): ScriptedMode {
        val mode = ScriptedMode(players = players, replies = glinski.moves(replies))
        mode.actions = listOf(GameAction.undo)
        return mode
    }

    // MARK: - Pass and play

    @Test
    fun testInPassAndPlayUndoTakesBackOneMove() = onMain {
        val (controller, reaction) = controller(PassAndPlayMode())
        assertFalse("nothing has been played", controller.canUndo)
        for (move in listOf("f5 f6", "e7 e6")) controller.play(glinski.move(move))

        controller.undo()

        assertEquals(listOf(glinski.move("f5 f6")), controller.game.moves)
        assertEquals(Side.black, controller.game.sideToMove)
        assertEquals("the board turns back to whoever moves again", Side.black, controller.orientation)
        assertEquals(setOf(Side.white, Side.black), controller.movableSides)
        assertEquals(listOf(1), reaction.takenBack)
        assertEquals("taking a move back is no event of the game", 2, reaction.heard.size)

        controller.play(glinski.move("g7 g6"))
        assertEquals("and something else is played", glinski.moves("f5 f6, g7 g6"), controller.game.moves)
        controller.undo()
        controller.undo()
        assertTrue(controller.game.moves.isEmpty())
        assertFalse("back at the start", controller.canUndo)
        controller.undo()
        assertEquals(listOf(1, 1, 0), reaction.takenBack)
    }

    @Test
    fun testUndoPutsLookingBackAway() = onMain {
        val (controller, _) = controller(PassAndPlayMode())
        for (move in listOf("f5 f6", "e7 e6", "e4 e5")) controller.play(glinski.move(move))
        controller.show(ply = 0)

        controller.undo()

        assertEquals(2, controller.game.moves.size)
        assertEquals("the board shows the game as it now stands", 2, controller.shownPly)
    }

    @Test
    fun testAFinishedGameIsNotUndone() = onMain {
        val (controller, reaction) = controller(PassAndPlayMode())
        for (move in TestGames.whiteMatesInNine) controller.play(move)

        assertFalse("its ending has been heard, and its win counted", controller.canUndo)
        controller.undo()

        assertEquals(Outcome.checkmate(winner = Side.white), controller.game.outcome)
        assertEquals(emptyList<Int>(), reaction.takenBack)
    }

    // MARK: - Against the CPU

    @Test
    fun testAgainstTheCPUUndoTakesBackItsReplyToo() = onMain {
        val mode = cpu(replies = "f7 f6, e7 e6")
        val (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("e4 e5"))
        wait { controller.game.moves.size == 2 }

        assertTrue(controller.canUndo)
        controller.undo()

        assertTrue("the person's move and the CPU's answer to it", controller.game.moves.isEmpty())
        assertEquals("the person is to move again", setOf(Side.white), controller.movableSides)
        assertEquals(listOf(0), reaction.takenBack)
        assertEquals("the CPU is told the person is thinking again, about this position", 3, mode.held.size)

        controller.play(glinski.move("f5 f6"))
        wait { controller.game.moves.size == 2 }
        assertEquals("and the CPU answers the new move", glinski.moves("f5 f6, e7 e6"), controller.game.moves)
    }

    @Test
    fun testUndoWhileTheCPUThinksTakesBackThePersonsMoveAndNoReplyComes() = onMain {
        val mode = cpu(replies = "f7 f6")
        mode.thinkingTime = 200.milliseconds
        val (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("e4 e5"))
        assertTrue(controller.isWaitingForOpponent)

        controller.undo()

        assertTrue(controller.game.moves.isEmpty())
        assertFalse(controller.isWaitingForOpponent)
        assertEquals(setOf(Side.white), controller.movableSides)
        delay(400)
        assertTrue("what the CPU was thinking of playing is forgotten", controller.game.moves.isEmpty())
        assertEquals("only the person's move was ever an event", 1, reaction.heard.size)
    }

    /// The CPU's opening is not the person's to take back.
    @Test
    fun testThereIsNothingToUndoUntilSomeoneHereHasMoved() = onMain {
        val mode = cpu(Players(white = Players.Player.cpu, black = Players.Player.person), replies = "e4 e5, f5 f6")
        val (controller, _) = controller(mode)
        controller.start()
        assertFalse("the CPU is thinking about its first move", controller.canUndo)
        wait { controller.game.moves.size == 1 }
        assertFalse("only the CPU has moved", controller.canUndo)
        controller.undo()
        assertEquals(1, controller.game.moves.size)

        mode.thinkingTime = 10.seconds
        controller.play(glinski.move("e7 e6"))
        assertTrue(controller.canUndo)
        controller.undo()

        assertEquals("the CPU's opening stays", listOf(glinski.move("e4 e5")), controller.game.moves)
        assertEquals(setOf(Side.black), controller.movableSides)
        controller.stop()
    }

    /// The real CPU, through the menu's own setup: its reply taken back, the file following, and a
    /// reply it was still holding back never played.
    @Test
    fun testTheRealCPUIsUndoneAndItsSavedGameFollows() = onMain {
        val chosen = TestGames.choices(mapOf(SettingsKey.cpuLevel.name to CPULevel.easy.id))
        val controller = GameSetup.cpu(resume = false)
            .makeController(services = GameServices.disconnected, saves = saves, chosen = chosen)
        controller.start()

        controller.play(glinski.move("e4 e5"))
        wait { controller.game.moves.size == 2 }
        assertEquals(2, saves.load(SaveSlot.singlePlayer, legacyOpponent = SavedGame.Opponent.passAndPlay)?.moves?.size)
        controller.undo()
        assertTrue(controller.game.moves.isEmpty())
        assertFalse("nothing to resume, as before the first move", saves.exists(SaveSlot.singlePlayer))

        // Taken back before the CPU's piece has set off (`CPUMode`'s pace).
        controller.play(glinski.move("f5 f6"))
        controller.undo()
        delay(700)
        assertTrue(controller.game.moves.isEmpty())

        controller.play(glinski.move("e4 e5"))
        wait { controller.game.moves.size == 2 }
        assertEquals("the CPU still answers", 2, controller.game.moves.size)
        assertEquals(2, saves.load(SaveSlot.singlePlayer, legacyOpponent = SavedGame.Opponent.passAndPlay)?.moves?.size)
        controller.stop()
    }

    // MARK: - Where there is none

    @Test
    fun testAgainstAnotherDeviceThereIsNoUndo() = onMain {
        val mode = ScriptedMode(players = Players(white = Players.Player.person, black = Players.Player.remote))
        mode.actions = listOf(GameAction.resign, GameAction.offerDraw)
        mode.thinkingTime = 10.seconds
        val (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("e4 e5"))

        assertFalse(controller.canUndo)
        controller.undo()

        assertEquals("a move sent to an opponent stays made", 1, controller.game.moves.size)
        assertEquals(emptyList<Int>(), reaction.takenBack)
        controller.stop()
    }

    // MARK: - What follows the game

    @Test
    fun testAMoveTakenBackIsTakenBackInTheSavedGame() = onMain {
        val mode = PassAndPlayMode()
        val reactions = GameReactions.all(mode, rulesRevision = 2, services = GameServices.disconnected, saves = saves)
            .filter { it is SaveReaction }
        val controller = GameController(game = Game(Variant.glinski), mode = mode, reactions = reactions)
        for (move in listOf("f5 f6", "e7 e6")) controller.play(glinski.move(move))

        controller.undo()
        assertEquals(
            listOf(glinski.move("f5 f6")),
            saves.load(SaveSlot.passAndPlay, legacyOpponent = SavedGame.Opponent.passAndPlay)?.moves,
        )

        controller.undo()
        assertFalse("back at the start there is nothing to resume", saves.exists(SaveSlot.passAndPlay))
    }

    /// A game with a move taken back earns what it would have earned without, and its win is
    /// counted once.
    @Test
    fun testAGameWithAMoveTakenBackEarnsEverythingAsUsual() = onMain {
        val achievements = SpyAchievementService()
        val againstCPU = Players(white = Players.Player.person, black = Players.Player.cpu)
        // Played from one device, so the test makes both sides' moves; the reaction is told Black
        // is the CPU.
        val controller = GameController(
            game = Game(Variant.glinski), mode = PassAndPlayMode(),
            reactions = listOf(AchievementReaction(players = againstCPU, achievements = achievements)),
        )
        val moves = TestGames.whiteMatesInNine

        for (move in moves.take(4)) controller.play(move)
        controller.undo()
        controller.undo()
        for (move in moves.drop(2)) controller.play(move)

        assertEquals(Outcome.checkmate(winner = Side.white), controller.game.outcome)
        assertTrue(achievements.unlocked.contains(AchievementID.hexceptionalWin))
        assertTrue(achievements.unlocked.contains(AchievementID.hexMachina))
        assertEquals(listOf<String?>("33-34"), achievements.recordedWins)
    }
}
