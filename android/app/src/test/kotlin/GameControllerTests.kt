package com.owlorchard.hexchess

import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.delay
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class GameControllerTests {
    private val glinski = Variant.glinski
    private val personAgainstCPU = Players(white = Players.Player.person, black = Players.Player.cpu)
    private val cpuAgainstPerson = Players(white = Players.Player.cpu, black = Players.Player.person)

    private fun controller(mode: GameMode, game: Game = Game(Variant.glinski)): Pair<GameController, RecordingReaction> {
        val reaction = RecordingReaction()
        return GameController(game = game, mode = mode, reactions = listOf(reaction)) to reaction
    }

    @Test
    fun testAMoveMadeOnTheBoardIsPlayedAndEveryReactionHearsIt() = onMain {
        val (controller, reaction) = controller(PassAndPlayMode())

        controller.play(glinski.move("f5 f6"))

        assertEquals(listOf(glinski.move("f5 f6")), controller.game.moves)
        assertEquals(Side.black, controller.game.sideToMove)
        val moved = reaction.events.firstOrNull() as? GameEvent.moved ?: return@onMain fail("no move heard")
        val (record) = moved
        assertEquals("f6", record.notation)
        assertEquals(1, reaction.heard.size)
    }

    @Test
    fun testAnIllegalMoveIsIgnored() = onMain {
        val (controller, reaction) = controller(PassAndPlayMode())

        controller.play(glinski.move("f5 f8"))

        assertTrue(controller.game.moves.isEmpty())
        assertTrue(reaction.events.isEmpty())
    }

    @Test
    fun testEveryEventOfAMoveArrivesInOrder() = onMain {
        val (controller, reaction) = controller(PassAndPlayMode())

        for (move in TestGames.whiteMatesInNine) controller.play(move)

        assertEquals(Outcome.checkmate(winner = Side.white), controller.game.outcome)
        val last = reaction.events.takeLast(2)
        assertTrue(
            "expected the mating move, then the ending: $last",
            last.first() is GameEvent.moved && last.last() == GameEvent.ended(Outcome.checkmate(winner = Side.white)),
        )
        // Bxh8+ is the only check before the mate, which is an ending rather than a check.
        val checks = reaction.heard.filter { it.event is GameEvent.check }
        assertEquals(listOf(13), checks.map { it.moves })
    }

    @Test
    fun testTheOpponentAnswersAPersonsMove() = onMain {
        val mode = ScriptedMode(players = personAgainstCPU, replies = listOf(glinski.move("f7 f6")))
        val (controller, reaction) = controller(mode)
        controller.start()

        controller.play(glinski.move("f5 f5")) // not a move: ignored
        controller.play(glinski.move("e4 e5"))
        wait { controller.game.moves.size == 2 }

        assertEquals(listOf(glinski.move("e4 e5"), glinski.move("f7 f6")), controller.game.moves)
        assertEquals(listOf(1, 2), reaction.heard.map { it.moves })
        assertFalse(controller.isWaitingForOpponent)
        assertEquals(setOf(Side.white), controller.movableSides)
    }

    @Test
    fun testTheOpponentOpensWhenItPlaysWhite() = onMain {
        val mode = ScriptedMode(players = cpuAgainstPerson, replies = listOf(glinski.move("e4 e5")))
        val (controller, _) = controller(mode)

        controller.start()
        assertTrue(controller.isWaitingForOpponent)
        assertEquals("nothing can be picked up while the CPU thinks", emptySet<Side>(), controller.movableSides)
        wait { controller.game.moves.isNotEmpty() }

        assertEquals(listOf(glinski.move("e4 e5")), controller.game.moves)
    }

    @Test
    fun testAMoveForTheOpponentsSideIsIgnored() = onMain {
        val mode = ScriptedMode(players = cpuAgainstPerson)
        mode.thinkingTime = 10.seconds
        val (controller, reaction) = controller(mode)
        controller.start()

        controller.play(glinski.move("e4 e5"))

        assertTrue(controller.game.moves.isEmpty())
        assertTrue(reaction.events.isEmpty())
        controller.stop()
    }

    @Test
    fun testLeavingWhileTheOpponentThinksPlaysNothing() = onMain {
        val mode = ScriptedMode(players = cpuAgainstPerson, replies = listOf(glinski.move("e4 e5")))
        mode.thinkingTime = 300.milliseconds
        val (controller, reaction) = controller(mode)
        controller.start()

        controller.stop()
        delay(500)

        assertTrue(controller.game.moves.isEmpty())
        assertTrue(reaction.events.isEmpty())
        assertFalse(controller.isWaitingForOpponent)
        assertEquals(1, mode.stops)
    }

    @Test
    fun testARematchStartsAgainAndTheOpponentOpensAgain() = onMain {
        val opening = glinski.move("e4 e5")
        val mode = ScriptedMode(players = cpuAgainstPerson, replies = listOf(opening, opening))
        val (controller, reaction) = controller(mode)
        controller.start()
        wait { controller.game.moves.size == 1 }

        controller.rematch()
        assertTrue(controller.game.moves.isEmpty())
        wait { controller.game.moves.size == 1 }

        assertEquals(listOf(opening), controller.game.moves)
        assertEquals("a rematch itself is not an event", listOf(1, 1), reaction.heard.map { it.moves })
    }

    @Test
    fun testThePieceInHandIsPassedToTheMode() = onMain {
        val mode = ScriptedMode(players = personAgainstCPU)
        val (controller, _) = controller(mode)
        controller.start()
        val f5 = glinski.board.cell(named = "f5")

        controller.pickedUp(f5)
        controller.pickedUp(null)

        assertEquals("starting play counts as thinking with nothing in hand", listOf(null, f5, null), mode.held)
    }

    @Test
    fun testAFinishedGameAsksNobodyForAMove() = onMain {
        val mode = ScriptedMode(players = personAgainstCPU, replies = listOf(glinski.move("f7 f6")))
        val mated = Game(Variant.glinski, replaying = TestGames.whiteMatesInNine)
        val (controller, _) = controller(mode, game = mated)

        controller.start()
        controller.pickedUp(glinski.board.cell(named = "f5"))

        assertFalse(controller.isWaitingForOpponent)
        assertEquals(emptyList<Cell?>(), mode.held)
    }

    @Test
    fun testTheModeStopsThinkingWhenTheGameEnds() = onMain {
        val mode = ScriptedMode(players = Players(white = Players.Player.person, black = Players.Player.person))
        val (controller, _) = controller(mode)

        for (move in TestGames.whiteMatesInNine) controller.play(move)

        assertNotNull(controller.game.outcome)
        assertEquals("a CPU pondering the person's mating move would otherwise run on", 1, mode.stops)
    }

    @Test
    fun testPassAndPlayTurnsTheBoardToWhoeverIsToMove() = onMain {
        val (controller, _) = controller(PassAndPlayMode())
        assertEquals(Side.white, controller.orientation)

        controller.play(glinski.move("f5 f6"))

        assertEquals(Side.black, controller.orientation)
        assertEquals(setOf(Side.white, Side.black), controller.movableSides)
    }

    // MARK: - Ended by the players

    /// The mode says when the players have ended the game; the controller ends it then, tells
    /// every reaction, and takes no more moves.
    @Test
    fun testAGameItsPlayersEndIsOverForTheBoardAndEveryReaction() = onMain {
        val mode = ScriptedMode(players = Players(white = Players.Player.person, black = Players.Player.remote))
        mode.thinkingTime = 10.seconds
        val (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("f5 f6"))
        assertTrue(controller.isWaitingForOpponent)

        mode.end = ScriptedMode.End(Outcome.resignation(winner = Side.white), after = 1)
        wait { controller.game.outcome != null }

        assertEquals(Outcome.resignation(winner = Side.white), controller.game.outcome)
        assertEquals(1, controller.game.moves.size)
        assertEquals(GameEvent.ended(Outcome.resignation(winner = Side.white)), reaction.events.lastOrNull())
        assertEquals("the move, then the end", listOf(1, 1), reaction.heard.map { it.moves })
        assertFalse("nobody is asked for a move in a game that is over", controller.isWaitingForOpponent)
        assertEquals(emptySet<Side>(), controller.movableSides)
        assertEquals(1, mode.stops)
        controller.play(glinski.move("e7 e6"))
        assertEquals(1, controller.game.moves.size)
    }

    /// An end that comes with a move the board has not shown yet waits for that move.
    @Test
    fun testThePlayersEndWaitsForTheMovesMadeBeforeIt() = onMain {
        val mode = ScriptedMode(players = personAgainstCPU, replies = listOf(glinski.move("e7 e6")))
        mode.thinkingTime = 100.milliseconds
        val (controller, reaction) = controller(mode)
        controller.start()
        controller.play(glinski.move("f5 f6"))

        mode.end = ScriptedMode.End(Outcome.agreement, after = 2)
        delay(30)
        assertNull("the reply is still on its way", controller.game.outcome)
        wait { controller.game.outcome != null }

        assertEquals(Outcome.agreement, controller.game.outcome)
        assertEquals(listOf(1, 2, 2), reaction.heard.map { it.moves })
    }

    @Test
    fun testLookingBackIsPutAwayWhenThePlayersEndTheGame() = onMain {
        val mode = ScriptedMode(players = Players(white = Players.Player.person, black = Players.Player.person))
        val (controller, _) = controller(mode)
        controller.start()
        for (move in listOf("f5 f6", "e7 e6")) controller.play(glinski.move(move))
        controller.show(ply = 0)

        mode.end = ScriptedMode.End(Outcome.agreement, after = 2)
        wait { controller.game.outcome != null }

        assertEquals(2, controller.shownPly)
        controller.step(by = -1)
        assertEquals("a finished game can still be looked back through", 1, controller.shownPly)
    }

    /// The buttons under the board ask the controller, which asks the mode only while the game
    /// goes on and the mode allows it.
    @Test
    fun testResigningAndOfferingADrawGoToTheModeOnlyWhenItAllows() = onMain {
        val mode = ScriptedMode(players = Players(white = Players.Player.person, black = Players.Player.remote))
        mode.thinkingTime = 10.seconds
        val (controller, _) = controller(mode)
        controller.start()

        controller.resign()
        controller.offerDraw()
        controller.answerDraw(accepting = true)
        assertEquals("not allowed yet", listOf(0, 0, 0), listOf(mode.resignations, mode.offers, mode.answers.size))

        mode.canResign = true
        mode.canOfferDraw = true
        assertTrue(controller.canResign && controller.canOfferDraw)
        controller.offerDraw()
        controller.resign()
        assertEquals(listOf(1, 1), listOf(mode.resignations, mode.offers))

        mode.drawOffer = DrawOffer.ours
        controller.answerDraw(accepting = true)
        assertEquals("one's own offer is not one's to answer", emptyList<Boolean>(), mode.answers)
        mode.drawOffer = DrawOffer.theirs
        assertEquals(DrawOffer.theirs, controller.drawOffer)
        controller.answerDraw(accepting = false)
        assertEquals(listOf(false), mode.answers)

        mode.end = ScriptedMode.End(Outcome.resignation(winner = Side.black), after = 0)
        wait { controller.game.outcome != null }
        assertFalse("nothing is left to give up", controller.canResign || controller.canOfferDraw)
        assertNull(controller.drawOffer)
        controller.resign()
        assertEquals(1, mode.resignations)
    }

    /// Which buttons a game shows is its mode's to say. Where everyone is on this device, or is
    /// the CPU, a move can be taken back (`UndoTests`). The CPU can be resigned to as well
    /// (`CPUModeTests`); in pass and play there is nobody to resign to.
    @Test
    fun testAGameOnOneDeviceOffersUndoAndAgainstTheCPUResigning() = onMain {
        assertEquals(listOf(GameAction.undo), PassAndPlayMode().actions)
        assertEquals(
            listOf(GameAction.undo, GameAction.resign),
            CPUMode(person = Side.white, level = CPULevel.easy, variant = Variant.glinski).actions,
        )
    }

    // MARK: - Looking back

    @Test
    fun testSteppingBackShowsEarlierPositionsAndLeavesTheGameAlone() = onMain {
        val (controller, reaction) = controller(PassAndPlayMode())
        for (move in listOf("f5 f6", "e7 e6", "e4 e5")) controller.play(glinski.move(move))
        val heard = reaction.heard.size

        controller.step(by = -1)
        assertEquals(2, controller.shownPly)
        assertEquals(2, controller.shownGame.moves.size)
        assertEquals("the game itself is as it was", 3, controller.game.moves.size)
        assertTrue("nothing moves on an earlier position", controller.movableSides.isEmpty())

        controller.show(ply = 0)
        assertEquals(Game(Variant.glinski).position, controller.shownGame.position)
        controller.step(by = -1)
        assertEquals("there is nothing before the start", 0, controller.shownPly)

        controller.show(ply = 99)
        assertEquals(3, controller.shownPly)
        assertEquals(controller.game.position, controller.shownGame.position)
        assertFalse("back at the newest move, the game goes on", controller.movableSides.isEmpty())
        assertEquals("looking back is no event of the game", heard, reaction.heard.size)
    }

    @Test
    fun testAMoveArrivingWhileLookingBackShowsTheGameAsItStands() = onMain {
        val mode = ScriptedMode(players = personAgainstCPU, replies = listOf(glinski.move("e7 e6")))
        mode.thinkingTime = 50.milliseconds
        val (controller, _) = controller(mode)

        controller.play(glinski.move("f5 f6"))
        controller.show(ply = 0)
        assertEquals(0, controller.shownPly)
        wait { controller.game.moves.size == 2 }

        assertEquals(2, controller.game.moves.size)
        assertEquals(2, controller.shownPly)
    }
}
