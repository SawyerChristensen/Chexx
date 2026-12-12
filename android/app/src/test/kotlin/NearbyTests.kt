package com.owlorchard.hexchess

import java.awt.Color
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import javax.imageio.ImageIO
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.withTimeout
import kotlinx.coroutines.yield
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

/// Finding someone nearby and playing them, in a room in memory (`NearbyAir`) where Bluetooth
/// would be: who pairs with whom, the sides and variant they agree on, the moves between them, and
/// what happens when a link drops or someone leaves.
///
/// On this Mac's JVM, with one thread standing in for the main thread (`TestMain`), as the
/// Swift's tests are `@MainActor`.
class NearbyTests {
    /// Where the rooms deliver and the matches wait out their goodbyes; gone with the test.
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() {
        scope.cancel()
    }

    /// The test's body, on the tests' main thread (`TestMain`), given up on after a while.
    private fun test(body: suspend CoroutineScope.() -> Unit) = onMain { withTimeout(20_000) { body() } }

    // MARK: - Pairing

    @Test fun testTwoDevicesPairOnOppositeSidesInTheVariantWhiteChose() = test {
        val air = NearbyAir(scope)
        val (white, _) = device("0000000000000001", name = "Ada", variant = Variant.mccooey, air = air)
        val (black, _) = device("0000000000000002", name = null, variant = Variant.glinski, air = air)

        air.settle()

        assertTrue(white.isPaired)
        assertTrue(black.isPaired)
        assertEquals("the lower token plays White", Side.white, white.side)
        assertEquals(Side.black, black.side)
        // While switching variants is off, nobody takes up another (`NearbyMatch.playable`).
        assertEquals(Variant.glinski.id, white.variant.id)
        assertEquals(Variant.glinski.id, black.variant.id)
        // assertEquals("White's choice, which Black can play", Variant.mccooey.id, white.variant.id)
        // assertEquals(Variant.mccooey.id, black.variant.id)
        assertEquals("Ada", black.opponentName)
        assertNull("Black goes by no name", white.opponentName)
    }

    @Test fun testALoneDeviceKeepsLooking() = test {
        val air = NearbyAir(scope)
        val (alone, _) = device("0000000000000001", air = air)

        air.settle()

        assertFalse(alone.isPaired)
    }

    /// Three at once: two pair, and the third, chosen by nobody, goes on looking rather than
    /// breaking up the pair.
    @Test fun testAThirdDeviceDoesNotBreakAPair() = test {
        val air = NearbyAir(scope)
        val (a, _) = device("0000000000000001", air = air)
        val (b, _) = device("0000000000000002", air = air)
        val (c, _) = device("0000000000000003", air = air)

        air.settle()

        assertEquals("exactly one pair", 2, listOf(a, b, c).count { it.isPaired })
        val pair = listOf(a, b, c).filter { it.isPaired }
        assertNotEquals(pair[0].side, pair[1].side)
    }

    /// Someone who stops looking before anyone pairs with them is forgotten.
    @Test fun testADeviceThatLeavesBeforePairingIsForgotten() = test {
        val air = NearbyAir(scope)
        val (gone, _) = device("0000000000000001", air = air)
        gone.leave()
        air.settle()
        val (a, _) = device("0000000000000002", air = air)
        val (b, _) = device("0000000000000003", air = air)

        air.settle()

        assertTrue(a.isPaired)
        assertTrue(b.isPaired)
        assertEquals(Side.white, a.side)
    }

    // MARK: - Photos

    @Test fun testEachSeesTheOthersPhoto() = test {
        val air = NearbyAir(scope)
        val (ada, bo) = Pair(picture(Color.RED), picture(Color.BLUE))
        val (white, _) = device("0000000000000001", name = "Ada", photo = ada, air = air)
        val (black, _) = device("0000000000000002", name = "Bo", photo = bo, air = air)

        air.settle()

        assertArrayEquals(bo, white.opponentPhoto)
        assertArrayEquals(ada, black.opponentPhoto)
    }

    @Test fun testAPlayerWithNoPhotoStillSeesTheOthers() = test {
        val air = NearbyAir(scope)
        val ada = picture(Color.RED)
        val (white, _) = device("0000000000000001", name = "Ada", photo = ada, air = air)
        val (black, _) = device("0000000000000002", air = air)

        air.settle()

        assertNull(white.opponentPhoto)
        assertArrayEquals(ada, black.opponentPhoto)
    }

    @Test fun testAPhotoLostWithItsLinkIsSentAgain() = test {
        val air = NearbyAir(scope)
        val ada = picture(Color.RED)
        val (white, _) = device("0000000000000001", photo = ada, air = air)
        val (black, blackLink) = device("0000000000000002", air = air)
        val hear = blackLink.onReceive
        blackLink.onReceive = { if (NearbyMessage(it)?.kind != NearbyMessage.Kind.photo) hear?.invoke(it) }
        air.settle()
        assertTrue(white.isPaired)
        assertTrue(black.isPaired)
        assertNull("lost on the way", black.opponentPhoto)

        blackLink.onReceive = hear
        blackLink.stop()
        blackLink.start()
        air.settle()

        assertArrayEquals(ada, black.opponentPhoto)
    }

    @Test fun testWhatIsNoPictureOrTooWideIsNotShown() = test {
        val wide = picture(Color.RED, side = NearbyPhoto.widest + 1)
        assertTrue("refused for its width alone", wide.size <= NearbyMessage.photoLimit)
        for (sent in listOf("not a picture".toByteArray(), wide, ByteArray(NearbyMessage.photoLimit + 1))) {
            val air = NearbyAir(scope)
            val (white, _) = device("0000000000000001", photo = sent, air = air)
            val (black, _) = device("0000000000000002", air = air)

            air.settle()

            assertTrue(white.isPaired)
            assertTrue(black.isPaired)
            assertNull(black.opponentPhoto)
        }
    }

    @Test fun testTheLobbySendsThePlayersPhoto() = test {
        val air = NearbyAir(scope)
        val ada = picture(Color.RED)
        val lobby = NearbyLobby(makeLink = { air.link() }, name = { "Ada" }, photo = { ada })
        val first = lobby.search()
        val second = NearbyLobby(makeLink = { air.link() }, name = { null }).search()

        air.settle()

        assertArrayEquals(ada, second.opponentPhoto)
        assertNull(first.opponentPhoto)
    }

    // ANDROID: the Swift's `testAPhotoIsMadeSmallEnoughToSend` makes a photo small with
    // `NearbyPhoto.jpeg(from:)`, which here is Android's `Bitmap`: there is none on a Mac's JVM.
    // What can be asked here is that a picture's size is read as `accepts` reads it.
    @Test fun testAPicturesSizeIsReadFromItsFirstBytes() {
        assertEquals(Pair(16, 16), NearbyPhoto.size(picture(Color.GREEN)))
        assertEquals(Pair(513, 513), NearbyPhoto.size(picture(Color.GREEN, side = 513)))
        assertEquals(Pair(112, 40), NearbyPhoto.size(picture(Color.GREEN, side = 112, height = 40, format = "png")))
        assertTrue(NearbyPhoto.accepts(picture(Color.GREEN, side = NearbyPhoto.side)))
        assertTrue(NearbyPhoto.accepts(picture(Color.GREEN, side = NearbyPhoto.widest)))
        assertNull(NearbyPhoto.size(ByteArray(64)))
        assertNull("cut off before it says", NearbyPhoto.size(picture(Color.GREEN).copyOf(12)))
    }

    // MARK: - Playing

    @Test fun testMovesCrossBetweenThePair() = test {
        val air = NearbyAir(scope)
        val (white, _) = device("0000000000000001", air = air)
        val (black, _) = device("0000000000000002", air = air)
        air.settle()
        val (first, second) = twoMoves()

        white.send(listOf(first))
        val heardByBlack = black.move(after = emptyList())
        black.send(listOf(first, second))
        val heardByWhite = white.move(after = listOf(first))

        assertEquals(first, heardByBlack)
        assertEquals(second, heardByWhite)
    }

    /// A move sent while the other device was out of reach reaches it when it is back.
    @Test fun testADeviceBackInReachCatchesUp() = test {
        val air = NearbyAir(scope)
        val (white, _) = device("0000000000000001", air = air)
        val (black, blackLink) = device("0000000000000002", air = air)
        air.settle()
        val (first, _) = twoMoves()

        blackLink.stop()
        white.send(listOf(first))
        air.settle()
        assertEquals("out of reach", emptyList<Move>(), black.moves)

        blackLink.start()
        air.settle()

        assertEquals(listOf(first), black.moves)
    }

    @Test fun testLeavingTellsTheOpponent() = test {
        val air = NearbyAir(scope)
        val (white, _) = device("0000000000000001", air = air)
        val (black, _) = device("0000000000000002", air = air)
        air.settle()

        white.leave()
        air.settle()

        assertTrue(black.opponentLeft)
        assertFalse(white.opponentLeft)
    }

    @Test fun testWaitingForAMoveEndsWhenThisDeviceLeaves() = test {
        val air = NearbyAir(scope)
        val (white, _) = device("0000000000000001", air = air)
        device("0000000000000002", air = air)
        air.settle()

        val waiting = async { white.move(after = emptyList()) }
        yield()
        white.leave()

        assertNull(waiting.await())
    }

    // MARK: - Giving the game up

    /// One player gives the game up: both boards end, won by the other, after the moves made.
    @Test fun testResigningEndsTheGameOnBothDevices() = test {
        val air = NearbyAir(scope)
        val (white, _) = device("0000000000000001", air = air)
        val (black, _) = device("0000000000000002", air = air)
        air.settle()
        val (first, _) = twoMoves()
        val whiteBoard = board(white)
        val blackBoard = board(black)
        assertEquals("no draw by agreement nearby", listOf(GameAction.resign), blackBoard.mode.actions)
        assertFalse(blackBoard.canOfferDraw)

        whiteBoard.play(first)
        waitFor("the move to cross") { blackBoard.game.moves == listOf(first) }
        assertTrue(blackBoard.canResign)
        blackBoard.resign()

        waitFor("both boards to end") { whiteBoard.game.outcome != null && blackBoard.game.outcome != null }
        assertEquals(Outcome.resignation(winner = Side.white), whiteBoard.game.outcome)
        assertEquals(Outcome.resignation(winner = Side.white), blackBoard.game.outcome)
        assertEquals(listOf(first), whiteBoard.game.moves)
        assertEquals(Side.black, white.resigned)
        assertEquals(Side.black, black.resigned)
        assertFalse("a game that is over has nothing left to give up", whiteBoard.canResign)
        assertEquals(emptySet<Side>(), whiteBoard.movableSides)
    }

    /// The resignation carries the game, so a last move the other device missed comes with it,
    /// and is on the board before the game ends.
    @Test fun testAResignationBringsTheMovesTheOtherDeviceMissed() = test {
        val air = NearbyAir(scope)
        val (white, _) = device("0000000000000001", air = air)
        val (black, blackLink) = device("0000000000000002", air = air)
        air.settle()
        val (first, _) = twoMoves()
        val blackBoard = board(black)

        blackLink.stop()
        white.send(listOf(first))
        white.resign()
        air.settle()
        assertNull("out of reach", black.resigned)

        blackLink.start()
        waitFor("the game to end") { blackBoard.game.outcome != null }

        assertEquals(listOf(first), blackBoard.game.moves)
        assertEquals(Outcome.resignation(winner = Side.black), blackBoard.game.outcome)
    }

    // MARK: - Giving up, between the matches alone

    @Test fun testNobodyResignsBeforeTheyArePairedOrTwice() = test {
        val air = NearbyAir(scope)
        val (alone, _) = device("0000000000000001", air = air)
        air.settle()

        alone.resign()
        assertNull(alone.resigned)

        val (other, _) = device("0000000000000002", air = air)
        air.settle()
        alone.resign()
        air.settle()
        other.resign()
        air.settle()

        assertEquals("whoever resigned first", alone.side, alone.resigned)
        assertEquals("a game given up cannot be given up again", alone.side, other.resigned)
    }

    // MARK: -

    /// The game screen for `match`, without the sound and the rest: its moves go to the other
    /// device, and the other's come from there.
    private fun board(match: NearbyMatch): GameController {
        val mode = NearbyMode(match = match)
        val reaction = NearbyReaction(match = match, players = mode.players, achievements = SpyAchievementService())
        val controller = GameController(game = Game(match.variant), mode = mode, reactions = listOf(reaction))
        controller.start()
        return controller
    }

    private fun device(
        token: String, name: String? = null, photo: ByteArray? = null, variant: Variant = Variant.glinski, air: NearbyAir,
    ): Pair<NearbyMatch, AirLink> {
        val link = air.link()
        val match = NearbyMatch(token = token, name = name, photo = photo, variant = variant, link = link, scope = scope)
        match.start()
        return Pair(match, link)
    }

    /// A picture of one colour, `side` pixels square unless it is given a height; a JPEG unless
    /// told otherwise.
    private fun picture(color: Color, side: Int = 16, height: Int = side, format: String = "jpg"): ByteArray {
        val image = BufferedImage(side, height, BufferedImage.TYPE_INT_RGB)
        val graphics = image.createGraphics()
        graphics.color = color
        graphics.fillRect(0, 0, side, height)
        graphics.dispose()
        val data = ByteArrayOutputStream()
        assertTrue(ImageIO.write(image, format, data))
        return data.toByteArray()
    }

    /// White's first legal move in Gliński's, and Black's first legal reply.
    private fun twoMoves(): Pair<Move, Move> {
        val start = Game(Variant.glinski)
        val first = start.position.legalMoves().first()
        val next = start.playing(first).game
        val second = next.position.legalMoves().first()
        return Pair(first, second)
    }

    private suspend fun waitFor(what: String, condition: () -> Boolean) {
        val deadline = System.currentTimeMillis() + 10_000
        while (!condition()) {
            if (System.currentTimeMillis() > deadline) fail("Timed out waiting for $what")
            delay(5)
        }
    }

    private companion object {
        init {
            // The pictures are drawn with the JVM's own: with no window, and no icon in the Dock.
            System.setProperty("java.awt.headless", "true")
        }
    }
}
