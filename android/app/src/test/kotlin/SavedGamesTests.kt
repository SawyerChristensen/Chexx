package com.owlorchard.hexchess

import java.io.File
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/// Games in progress on disk: what 2.0 writes opens again. (On the iPhone, what 1.x left there
/// still opens too; there was no 1.x on Android.)
class SavedGamesTests {
    private lateinit var saves: SavedGames
    private val cpu = SavedGame.Opponent.cpu(side = Side.black, level = "medium")

    @Before
    fun setUp() {
        saves = SavedGames(directory = TestGames.folder())
    }

    @After
    fun tearDown() {
        saves.directory.deleteRecursively()
    }

    private fun write(json: String, to: SaveSlot) {
        File(saves.directory, to.filename).writeText(json)
    }

    private fun saveReaction(slot: SaveSlot = SaveSlot.passAndPlay, rulesRevision: Int = 2): SaveReaction =
        SaveReaction(
            slot = slot, opponent = if (slot == SaveSlot.passAndPlay) SavedGame.Opponent.passAndPlay else cpu,
            rulesRevision = rulesRevision, saves = saves,
        )

    private fun play(moves: List<Move>, from: Game = Game(Variant.glinski), with: SaveReaction): Game {
        var game = from
        for (move in moves) {
            val (next, events) = game.playing(move)
            game = next
            for (event in events) with.handle(event, next)
        }
        return game
    }

    // MARK: - Reading

    // ANDROID: no `testA1xSinglePlayerGameOpensWithTheCPUsSideFromTheFile` or
    // `testA1xPassAndPlayGameOpens`: there was no 1.x on Android, and `SavedGame` reads no file of
    // its (`SavedGame(data:legacyOpponent:)`).

    @Test
    fun testAMissingOrUnreadableFileIsNoGame() {
        assertNull(saves.load(SaveSlot.passAndPlay, legacyOpponent = SavedGame.Opponent.passAndPlay))
        assertFalse(saves.exists(SaveSlot.passAndPlay))

        write("not a game", to = SaveSlot.passAndPlay)
        assertNull(saves.load(SaveSlot.passAndPlay, legacyOpponent = SavedGame.Opponent.passAndPlay))
    }

    // MARK: - Writing, through the reaction

    @Test
    fun testEachMoveIsSavedInTheNewFormat() {
        val reaction = saveReaction(SaveSlot.singlePlayer)
        play(Variant.glinski.moves("f5 f6, e7 e6"), with = reaction)

        val data = File(saves.directory, "currentSinglePlayer").readText()
        assertTrue(data.contains(""""format":2"""))
        val saved = saves.load(SaveSlot.singlePlayer, legacyOpponent = SavedGame.Opponent.passAndPlay)!!
        assertEquals(Variant.glinski.moves("f5 f6, e7 e6"), saved.moves)
        assertEquals("the file says who the opponent is, not its name", cpu, saved.opponent)
        assertEquals(2, saved.rulesRevision)
    }

    /// The Swift's `testA1xGameContinuedIn2KeepsTheRulesItBeganUnder`, from a file of 2.0's that
    /// says the game began under 1.x's rules, there being no 1.x file to read here.
    @Test
    fun testAGameBegunUnderOlderRulesKeepsThemWhenContinued() {
        saves.save(
            SavedGame(
                variant = Variant.glinski.id, rulesRevision = 1, moves = Variant.glinski.moves("f5 f6, e7 e6"),
                opponent = cpu, savedAt = System.currentTimeMillis() / 1000.0,
            ),
            to = SaveSlot.singlePlayer,
        )
        val resumed = saves.load(SaveSlot.singlePlayer, legacyOpponent = cpu)!!
        val reaction = saveReaction(SaveSlot.singlePlayer, rulesRevision = resumed.rulesRevision)

        play(listOf(Variant.glinski.move("e4 e5")), from = resumed.game(), with = reaction)

        val again = saves.load(SaveSlot.singlePlayer, legacyOpponent = cpu)!!
        assertEquals(1, again.rulesRevision)
        assertEquals(cpu, again.opponent)
        assertEquals(3, again.moves.size)
    }

    @Test
    fun testARematchOfAnOldGameIsSavedUnderTodaysRules() {
        val reaction = saveReaction(rulesRevision = 1)

        play(listOf(Variant.glinski.move("f5 f6")), with = reaction)

        assertEquals(2, saves.load(SaveSlot.passAndPlay, legacyOpponent = SavedGame.Opponent.passAndPlay)?.rulesRevision)
    }

    @Test
    fun testAFinishedGameLeavesNothingToResume() {
        val reaction = saveReaction()
        val moves = TestGames.whiteMatesInNine

        play(moves.dropLast(1), with = reaction)
        assertTrue(saves.exists(SaveSlot.passAndPlay))
        play(listOf(moves.last()), from = Game(Variant.glinski, replaying = moves.dropLast(1)), with = reaction)

        assertFalse(saves.exists(SaveSlot.passAndPlay))
    }

    @Test
    fun testOnlyAModeWithASlotIsSaved() {
        fun hasSaveReaction(mode: GameMode): Boolean =
            GameReactions.all(mode, rulesRevision = 2, services = GameServices.disconnected, saves = saves)
                .any { it is SaveReaction }
        assertTrue(hasSaveReaction(PassAndPlayMode()))
        assertFalse(hasSaveReaction(KeptElsewhere()))
    }
}

/// A mode whose games are kept somewhere other than this device, as an online game's are.
private class KeptElsewhere : GameMode {
    override val players = Players(white = Players.Player.person, black = Players.Player.person)
    override val saveSlot: SaveSlot? = null
    override val savedOpponent: SavedGame.Opponent = SavedGame.Opponent.passAndPlay
    override fun orientation(game: Game): Side = Side.white
}
