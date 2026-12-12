package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// A finished game opened from its link (`GameReplay`, `GameSetup.replay`): a game to look at.
/// Nobody plays it, nothing reacts to it, and its players are who the link says, or who the server
/// says they are now.
///
/// The Swift's `testWithNobodySignedInNobodyIsLookedUp` is a test of `OnlineLobby`, and is with the
/// online tests; `testThePlayersAreAsTheServerKnowsThemNow` asks a server made here, of one
/// closure, in place of `InMemoryServer` behind a lobby.
class GameReplayTests {
    private fun shared(
        white: SharedGame.Player = SharedGame.Player(), black: SharedGame.Player = SharedGame.Player(),
    ): SharedGame {
        val mate = Game(Variant.glinski, trusting = TestGames.whiteMatesInNine)
        return SharedGame(mate, white = white, black = black)!!
    }

    private fun replay(shared: SharedGame): GameReplay = GameReplay(shared) { null }!!

    /// Saved nowhere real: the Swift's tests leave `saves` to its default, which here needs the
    /// phone's own folder.
    private fun controller(replay: GameReplay, services: GameServices = GameServices.disconnected, saves: SavedGames): GameController =
        GameSetup.replay(replay).makeController(services = services, saves = saves, chosen = TestGames.choices())

    private fun inFolder(test: suspend (SavedGames) -> Unit) {
        val folder = TestGames.folder()
        try {
            onMain { test(SavedGames(directory = folder)) }
        } finally {
            folder.deleteRecursively()
        }
    }

    // MARK: - A game to look at

    @Test
    fun testAReplayIsOverAndTakesNoMoves() = inFolder { saves ->
        val controller = controller(replay(shared()), saves = saves)
        controller.start()

        assertEquals(Outcome.checkmate(winner = Side.white), controller.game.outcome)
        assertEquals(TestGames.whiteMatesInNine, controller.game.moves)
        assertEquals(Side.white, controller.orientation)
        assertEquals(emptySet<Side>(), controller.movableSides)
        assertEquals(emptyList<GameAction>(), controller.mode.actions)
        assertFalse(controller.canUndo)
        assertFalse(controller.canResign)
        assertFalse(controller.canOfferDraw)
        assertFalse(controller.isWaitingForOpponent)
    }

    @Test
    fun testAReplayIsSteppedThrough() = inFolder { saves ->
        val controller = controller(replay(shared()), saves = saves)
        controller.start()

        controller.show(ply = 0)
        assertEquals(0, controller.shownPly)
        assertEquals("the start of a finished game takes no move either", emptySet<Side>(), controller.movableSides)
        controller.play(TestGames.whiteMatesInNine[0])
        assertEquals("a move on the board changes nothing", 17, controller.game.moves.size)

        controller.step(by = 1)
        assertEquals("e5", controller.shownGame.lastMove?.notation)
        controller.show(ply = 17)
        assertNull("back at the newest move", controller.reviewed)
    }

    /// No file, no achievement, no win counted: the game was played somewhere else, by someone else.
    @Test
    fun testNothingIsSavedEarnedOrCounted() = inFolder { saves ->
        val achievements = SpyAchievementService()
        val reviews = SpyReviewPrompting()

        val controller = controller(
            replay(shared()), services = GameServices(achievements = achievements, reviews = reviews), saves = saves,
        )
        controller.start()
        controller.show(ply = 3)
        controller.stop()

        assertEquals(emptyList<AchievementID>(), achievements.unlocked)
        assertEquals(0, achievements.recordedWins.size)
        assertEquals(0, reviews.requests)
        assertEquals(emptyList<String>(), saves.directory.list()?.toList())
    }

    @Test
    fun testALinkThatIsNoWholeGameIsNotShown() = onMain {
        val going = SharedGame(variant = Variant.ID("glinski"), moves = TestGames.whiteMatesInNine.take(5))
        assertNull(GameReplay(going) { null })
        assertNull(GameReplay(SharedGame(variant = Variant.ID("shogi"), moves = emptyList())) { null })
    }

    // MARK: - Who played

    @Test
    fun testWithNothingInTheLinkThePlayersAreTheirColours() = onMain {
        val seats = GameSeats(replay = replay(shared()))

        assertEquals(GameSeats.name(of = Side.white), seats.white.name)
        assertEquals(GameSeats.name(of = Side.black), seats.black.name)
        assertTrue(seats.white.isNameless && seats.black.isNameless)
        assertNull(seats.white.photo)
    }

    /// With no network the lookup finds nobody, and the link's names stand.
    @Test
    fun testThePlayersAreNamedAsTheLinkNamesThem() = onMain {
        val asked = mutableListOf<String>()
        val shared = shared(
            white = SharedGame.Player(name = "Sam", id = "sam1"), black = SharedGame.Player(name = "CPU (Hard)"),
        )
        val replay = GameReplay(shared) { id ->
            asked.add(id)
            null
        }!!

        replay.begin()
        wait { asked.isNotEmpty() }
        replay.begin()

        val seats = GameSeats(replay = replay)
        assertEquals("Sam", seats.white.name)
        assertEquals("sam1", seats.white.playerID)
        assertEquals("CPU (Hard)", seats.black.name)
        assertFalse(seats.white.isNameless || seats.black.isNameless)
        assertEquals("once, and only for a player with an id", listOf("sam1"), asked)
    }

    /// Where the server knows a player, their name and picture are theirs as they are now.
    @Test
    fun testThePlayersAreAsTheServerKnowsThemNow() = inFolder { saves ->
        val photo = PlayerPhoto.jpeg(byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte()))
        val shared = shared(
            white = SharedGame.Player(name = "Sam", id = "sam1"), black = SharedGame.Player(name = "Ada", id = "nobody"),
        )
        val replay = GameReplay(shared) { id ->
            if (id == "sam1") PlayerProfile(name = "Samantha", country = "NZ", photo = photo) else null
        }!!
        assertEquals("until the server answers", "Sam", GameSeats(replay = replay).white.name)

        controller(replay, saves = saves)
        wait { replay.profiles[Side.white] != null }

        val seats = GameSeats(replay = replay)
        assertEquals("with the flag the server has for them", "Samantha 🇳🇿", seats.white.name)
        assertEquals(photo, seats.white.photo)
        assertEquals("nobody of that id: the link's name stands", "Ada", seats.black.name)
        assertNull(seats.black.photo)
    }

    /// Shared again from the replay, the game's link still says who played.
    @Test
    fun testAReplaySharedAgainIsTheSameLink() = onMain {
        val shared = shared(
            white = SharedGame.Player(name = "Sam", id = "sam1"), black = SharedGame.Player(name = "CPU (Hard)"),
        )
        val replay = replay(shared)

        val transcript = GameTranscript(replay.game, seats = GameSeats(replay = replay), result = "")

        assertEquals(shared.url(), transcript.link)
        assertEquals(2, transcript.players.size)
    }
}
