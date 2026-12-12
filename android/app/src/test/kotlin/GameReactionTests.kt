package com.owlorchard.hexchess

import kotlin.time.Duration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/// What the reactions ask of the services, played through a real game.
class GameReactionTests {
    private val againstCPU = Players(white = Players.Player.person, black = Players.Player.cpu)

    /// Plays `moves` and hands every event to `reaction`.
    private fun play(moves: List<Move>, to: GameReaction) {
        var game = Game(Variant.glinski)
        for (move in moves) {
            val (next, events) = game.playing(move)
            game = next
            for (event in events) to.handle(event, next)
        }
    }

    @Test
    fun testBeatingTheCPUUnlocksAndCountsTheWinOnce() {
        val achievements = SpyAchievementService()

        play(TestGames.whiteMatesInNine, to = AchievementReaction(players = againstCPU, achievements = achievements))

        assertTrue(achievements.unlocked.contains(AchievementID.hexceptionalWin))
        assertTrue(achievements.unlocked.contains(AchievementID.hexMachina))
        // e4-e5: tiles 33 and 34 in 1.x's numbering.
        assertEquals(listOf<String?>("33-34"), achievements.recordedWins)
    }

    @Test
    fun testLosingToTheCPUCountsNothing() {
        val achievements = SpyAchievementService()

        val cpuWins = Players(white = Players.Player.cpu, black = Players.Player.person)
        play(TestGames.whiteMatesInNine, to = AchievementReaction(players = cpuWins, achievements = achievements))

        assertEquals(emptyList<AchievementID>(), achievements.unlocked)
        assertEquals(emptyList<String?>(), achievements.recordedWins)
    }

    @Test
    fun testBeatingTheCPUOrSomeoneElsewhereAsksForAReview() {
        fun requests(players: Players): Int {
            val reviews = SpyReviewPrompting()
            play(TestGames.whiteMatesInNine, to = ReviewReaction(players = players, reviews = reviews))
            return reviews.requests
        }
        val person = Players.Player.person
        assertEquals(1, requests(againstCPU))
        assertEquals(1, requests(Players(white = person, black = Players.Player.remote)))
        assertEquals("the CPU won", 0, requests(Players(white = Players.Player.cpu, black = person)))
        assertEquals("the opponent won", 0, requests(Players(white = Players.Player.remote, black = person)))
        assertEquals("pass and play", 0, requests(Players(white = person, black = person)))
    }

    @Test
    fun testAReviewAfterAMateWaitsForTheKingToFall() {
        val reviews = SpyReviewPrompting()
        val reaction = ReviewReaction(players = againstCPU, reviews = reviews)

        play(TestGames.whiteMatesInNine, to = reaction)
        reaction.handle(GameEvent.ended(Outcome.resignation(winner = Side.white)), Game(Variant.glinski))

        assertEquals("a resignation has nothing to watch", listOf(BoardView.checkmateTime, Duration.ZERO), reviews.waits)
    }
}
