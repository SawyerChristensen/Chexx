package com.owlorchard.hexchess

import com.owlorchard.hexchess.FormatsFixtures.move
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Test

/// A finished game's link (`SharedGame`): what Share sends, and what the app makes of whatever
/// link it is handed. Anyone can write one, so most of this is what is refused.
class SharedGameTests {
  companion object {
    /// e5 Ng9 Nf4 Rh8 d5 Rd8 i4 Re8 g5 g6 Bxk7 Ri5 Bxh8+ Bxh8 Nxg6 Rh6 Nxi7#: White mates in nine.
    val mate: List<Move> = listOf(
      "e4 e5", "d9 g9", "h1 f4", "i8 h8", "d3 d5", "c8 d8", "i2 i4", "d8 e8", "g4 g5", "g7 g6", "f3 k7",
      "e8 i5", "k7 h8", "f9 h8", "f4 g6", "i5 h6", "g6 i7",
    ).map { Variant.glinski.move(it) }

    /// The mate's link, as it was first written. If this changes, every link already sent has
    /// stopped opening: a variant's tiles and the order of its pieces are for good.
    const val mateLink =
      "https://owlorchard.com/hexchess/game?g=glinski&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw"

    /// One of each piece a pawn may become, as a link first wrote them. With `mateLink`, what the
    /// server's reading of a link is checked against (`Backend/cloudflare/test/unit/share.test.ts`).
    const val promotionsLink = "https://owlorchard.com/hexchess/game?g=glinski&m=10W20b2La3BH&e=d"

    val glinski = Variant.ID(rawValue = "glinski")
    val shogi = Variant.ID(rawValue = "shogi")
  }

  fun mate(plies: Int = mate.size): Game = Game(Variant.glinski, replaying = mate.take(plies))

  fun link(query: String): String = "https://owlorchard.com/hexchess/game?$query"

  /// What the Swift's test writes an id with: everything but letters and digits as `%` and two digits.
  private fun escaped(text: String): String = buildString {
    for (letter in text) {
      if (letter.isLetterOrDigit()) append(letter)
      else letter.toString().toByteArray(Charsets.UTF_8).forEach { append("%%%02X".format(it.toInt() and 0xFF)) }
    }
  }

  // MARK: - Writing and reading

  @Test fun aLinkIsWrittenAsItAlwaysWas() {
    val shared = SharedGame(mate())!!
    assertEquals(mateLink, shared.url())
    assertEquals(shared, SharedGame(url = mateLink))
  }

  @Test fun aPromotionIsWrittenAsItAlwaysWas() {
    val moves = listOf("b1 b2 queen", "b7 b6 rook", "c2 c3 bishop", "c7 c6 knight").map { Variant.glinski.move(it) }
    val shared = SharedGame(variant = glinski, moves = moves, ending = Outcome.agreement)
    assertEquals(promotionsLink, shared.url())
    assertEquals(shared, SharedGame(url = promotionsLink))
  }

  @Test fun aFinishedGameIsPlayedAgainFromItsLink() {
    val game = SharedGame(url = SharedGame(mate())!!.url()).game()
    assertEquals(mate, game.moves)
    assertEquals(Outcome.checkmate(winner = Side.white), game.outcome)
    assertEquals("Nxi7#", game.lastMove?.notation)
  }

  /// Promotions among them, and captures en passant 2.0 would not allow.
  @Test fun everyRecordedGamesMovesComeBackOutOfItsLink() {
    for (v1 in FormatsFixtures.v1Games) {
      val shared = SharedGame(variant = glinski, moves = v1.moves)
      assertEquals(shared, SharedGame(url = shared.url()))
    }
  }

  /// Three characters a move, and some forty for the rest.
  @Test fun aLinkIsShortEnoughToSend() {
    val longest = FormatsFixtures.v1Games.maxBy { it.moves.size }
    val link = SharedGame(variant = glinski, moves = longest.moves).url()
    assertEquals("https://owlorchard.com/hexchess/game?g=glinski&m=".length + 3 * longest.moves.size, link.length)
    assertTrue(link.last().isLetterOrDigit())
  }

  @Test fun theLinkSaysHowThePlayersEndedIt() {
    val cases = listOf(
      Triple(Outcome.resignation(winner = Side.black), 4, "e=rw"),
      Triple(Outcome.resignation(winner = Side.white), 5, "e=rb"),
      Triple(Outcome.agreement, 7, "e=d"),
      // Given up before the first move: no moves to write.
      Triple(Outcome.resignation(winner = Side.black), 0, "g=glinski&e=rw"),
    )
    for ((outcome, plies, ending) in cases) {
      val ended = mate(plies = plies).ended(outcome)!!.game
      val url = SharedGame(ended)!!.url()
      assertTrue(url, url.endsWith(ending))

      val game = SharedGame(url = url).game()
      assertEquals(outcome, game.outcome)
      assertEquals(plies, game.moves.size)
    }
  }

  @Test fun aGameStillGoingHasNoLink() {
    assertNull(SharedGame(mate(plies = 5)))
    assertNull(SharedGame.of(mate(plies = 5)))
    assertEquals(SharedGame(mate()), SharedGame.of(mate()))
  }

  // MARK: - Who played

  @Test fun theLinkCarriesWhoPlayed() {
    val sam = SharedGame.Player(name = "Sam", id = "Xk3v9QpL2mN8aB5cD7eF1gH4jK6r")
    val cpu = SharedGame.Player(name = "CPU (Hard)")
    val shared = SharedGame(mate(), white = sam, black = cpu)!!

    val url = shared.url()

    // No space or bracket for a message app to end the link at.
    assertTrue(url, url.contains("&w=Sam&wi=Xk3v9QpL2mN8aB5cD7eF1gH4jK6r&b=CPU%20%28Hard%29&m="))
    val read = SharedGame(url = url)
    assertEquals(shared, read)
    assertTrue(read[Side.white] == sam && read[Side.black] == cpu)
  }

  @Test fun anyNameComesBackAsItWas() {
    for (name in listOf("Zoë & Ünal = #1?", "你好 +1", "a/b\\c%20d", "🦉 Owl", "x=y&m=000")) {
      val shared = SharedGame(mate(), white = SharedGame.Player(name = name), black = SharedGame.Player(name = name))!!
      val read = SharedGame(url = shared.url())
      assertTrue(name, read.white.name == name && read.black.name == name)
      assertEquals(mate, read.moves)
    }
  }

  @Test fun aNameIsOneShortLine() {
    assertEquals("Sam the Rook", SharedGame.Player(name = "  Sam\nthe\tRook \u0000").name)
    assertNull(SharedGame.Player(name = " \n ").name)
    assertEquals(SharedGame.Player.longestName, SharedGame.Player(name = "a".repeat(300)).name?.length)
    // As the Swift counts a name's characters: a flag is one of the forty, and is kept whole.
    assertEquals("a".repeat(39) + "🇳🇱", SharedGame.Player(name = "a".repeat(39) + "🇳🇱b").name)
  }

  /// An id goes in an address the app asks the server at, so only a real one's characters do.
  @Test fun anIDThatIsNotOneOfTheServersIsDropped() {
    for (id in listOf("../me", "abc/def", "a b", "a?b=c", "", "é", "a".repeat(129))) {
      assertNull(SharedGame.Player(name = "Sam", id = id).id)
      val read = SharedGame(url = link("g=glinski&w=Sam&wi=${escaped(id)}&e=rw"))
      assertEquals(SharedGame.Player(name = "Sam"), read.white)
    }
  }

  // MARK: - What is refused

  @Test fun anItemItDoesNotKnowIsPassedOver() {
    val url = mateLink.replace("?g=", "?later=1&g=") + "&also"
    assertEquals(Outcome.checkmate(winner = Side.white), SharedGame(url = url).game().outcome)
  }

  /// Whatever is lost from its end, a link is never taken for a shorter game.
  @Test fun aLinkCutShortIsRefused() {
    val resigned = mate(plies = 6).ended(Outcome.resignation(winner = Side.white))!!.game
    val named = SharedGame(
      resigned, white = SharedGame.Player(name = "Sam", id = "abc"), black = SharedGame.Player(name = "Ada"))!!
    for (whole in listOf(mateLink, named.url())) {
      for (length in SharedGame.home.length until whole.length) {
        val cut = whole.take(length)
        assertThrows("cut to $cut", FormatError::class.java) { SharedGame(url = cut).game() }
      }
    }
  }

  @Test fun aVariantItDoesNotKnowIsRefused() {
    val unknown = FormatError.unknownVariant("shogi")
    assertEquals(unknown, assertThrows(FormatError::class.java) { SharedGame(url = link("g=shogi&m=000")) })
    assertEquals(unknown, assertThrows(FormatError::class.java) { SharedGame(variant = shogi, moves = emptyList()).url() })
    assertEquals(unknown, assertThrows(FormatError::class.java) { SharedGame(variant = shogi, moves = emptyList()).game() })
  }

  /// Not the link's digits; half a move; a number past the board's last tile.
  @Test fun movesThatCannotBeReadAreRefused() {
    for (moves in listOf("!!!", "3N", "3Nv9", "zzz", "é00", "%20%20%20")) {
      assertThrows(moves, FormatError.unreadableMove::class.java) { SharedGame(url = link("g=glinski&m=$moves")) }
    }
  }

  /// Read, but not a game: a move from an empty tile, and one by the side whose turn it is not.
  @Test fun movesNobodyCouldBeginAreRefused() {
    for (move in listOf("f6 f7", "e7 e6")) {
      val shared = SharedGame(variant = glinski, moves = listOf(Variant.glinski.move(move)), ending = Outcome.agreement)
      val read = SharedGame(url = shared.url())
      assertEquals(shared, read)
      assertEquals(
        FormatError.unreadableMove(move.replace(" ", "-")), assertThrows(FormatError::class.java) { read.game() })
    }
  }

  @Test fun movesOffTheBoardAreRefused() {
    val off = Move(from = Cell(index = 200), to = Cell(index = 3))
    assertThrows(FormatError::class.java) { SharedGame(variant = glinski, moves = listOf(off)).url() }
    assertThrows(FormatError::class.java) { SharedGame(variant = glinski, moves = listOf(off)).game() }
    val unknown = Move(from = Cell(index = 1), to = Cell(index = 3), promotion = PieceKind.ID(rawValue = 14))
    assertThrows(FormatError::class.java) { SharedGame(variant = glinski, moves = listOf(unknown)).url() }
    assertThrows(FormatError::class.java) { SharedGame(variant = glinski, moves = listOf(unknown)).game() }
  }

  @Test fun aGameThatIsNotOverIsRefused() {
    val going = SharedGame(variant = glinski, moves = mate.take(5))
    assertEquals(FormatError.unfinishedGame, assertThrows(FormatError::class.java) { SharedGame(url = going.url()).game() })
    assertEquals(FormatError.unfinishedGame, assertThrows(FormatError::class.java) { SharedGame(url = link("g=glinski")).game() })
  }

  /// The board ended the game; its players cannot have ended it too. And only they resign.
  @Test fun anEndingThatCannotBeIsRefused() {
    val mated = SharedGame(variant = glinski, moves = mate, ending = Outcome.agreement)
    assertEquals(FormatError.notASharedGame, assertThrows(FormatError::class.java) { SharedGame(url = mated.url()).game() })
    val onTheBoard = SharedGame(variant = glinski, moves = emptyList(), ending = Outcome.checkmate(winner = Side.white))
    assertThrows(FormatError::class.java) { onTheBoard.game() }
    assertEquals(FormatError.notASharedGame, assertThrows(FormatError::class.java) { SharedGame(url = link("g=glinski&e=won")) })
  }

  @Test fun aGameLongerThanAnyIsRefused() {
    val moves = "000".repeat(SharedGame.longestGame + 1)
    assertEquals(FormatError.notASharedGame, assertThrows(FormatError::class.java) { SharedGame(url = link("g=glinski&m=$moves")) })
  }

  @Test fun otherAddressesAreNotGames() {
    val addresses = listOf(
      "https://owlorchard.com/hexchess/game",
      "https://owlorchard.com/hexchess/game?",
      "https://owlorchard.com/hexchess/game?m=000",
      // After a `#`, where the game was before any link was sent: the server never saw it there.
      "https://owlorchard.com/hexchess/game#g=glinski&e=rw",
      "https://owlorchard.com/hexchess/game/more?g=glinski&e=rw",
      "https://owlorchard.com/hexchess/join/QWERTY",
      "https://owlorchard.com/hexchess?g=glinski&e=rw",
      "http://owlorchard.com/hexchess/game?g=glinski&e=rw",
      "https://hexchess.owlorchard.com/hexchess/game?g=glinski&e=rw",
      "https://example.com/?g=glinski&e=rw",
      "com.googleusercontent.apps.123:/oauth2redirect",
      // ANDROID: a link is a `String` here, so what is no address at all is asked too.
      "", "?g=glinski&e=rw", "https:", "https://", "owlorchard.com/hexchess/game?g=glinski&e=rw",
      "https://owlorchard.com.example.com/hexchess/game?g=glinski&e=rw",
      "https://example.com/@owlorchard.com/hexchess/game?g=glinski&e=rw",
    )
    for (address in addresses) {
      assertEquals(address, FormatError.notASharedGame, assertThrows(FormatError::class.java) { SharedGame(url = address) })
    }
  }

  /// Passed on by hand, a link may come with its host in capitals, or a slash before the `?`.
  @Test fun aLinkIsReadWithItsHostInAnyCase() {
    val addresses = listOf(
      "https://OwlOrchard.com/hexchess/game?g=glinski&e=rw", "https://owlorchard.com/hexchess/game/?g=glinski&e=rw",
      // ANDROID: as Foundation's `URL` reads these too (asked of it, December 2026).
      "HTTPS://owlorchard.com:443/hexchess//game?g=glinski&e=rw#later", "https://owlorchard.com/hexchess/%67ame?g=glinski&e=rw",
    )
    for (address in addresses) {
      assertEquals(address, Outcome.resignation(winner = Side.black), SharedGame(url = address).game().outcome)
      assertEquals(Outcome.resignation(winner = Side.black), SharedGame(url = java.net.URI(address)).game().outcome)
    }
  }

  /// ANDROID: not in the Swift's tests, where Foundation's `URL` does this. An item whose `%` is
  /// followed by bytes that are no text is passed over; a query not written as an address's is, is
  /// read as it stands.
  @Test fun anItemIsReadAsFoundationReadsIt() {
    assertEquals("a+b c", SharedGame(url = link("g=glinski&w=a+b%20c&e=rw")).white.name)
    assertNull(SharedGame(url = link("g=glinski&w=%ff&e=rw")).white.name)
    assertEquals("CPU%20%2", SharedGame(url = link("g=glinski&e=rw&w=CPU%20%2")).white.name)
    assertEquals("Ada", SharedGame(url = link("g=glinski&w=Sam&w=Ada&e=rw")).white.name)
    assertEquals("Zo%C3%AB", SharedGame(url = link("g=glinski&w=Zo%C3%AB&b=é&e=rw")).white.name)
    assertEquals("a%20b", SharedGame(url = link("g=glinski&w=a%20b&b=c d&e=rw")).white.name)
  }

  /// Moves no game has, each from a piece of the side to move, as the reader insists, and to
  /// anywhere at all: its own pieces, the kings, a promotion in the middle of the board. Shown
  /// or refused, never trapped on.
  @Test fun movesNoGameHasAreNeverTrappedOn() {
    val kinds = Variant.glinski.pieces.map { it.id }
    for (seed in 1..300) {
      val random = SeededGenerator(seed = seed.toULong())
      var game = Game(Variant.glinski)
      val moves = mutableListOf<Move>()
      for (turn in 0 until 80) {
        val from = game.position.pieces(of = game.sideToMove).randomElement(using = random)?.cell ?: break
        val move = Move(
          from = from, to = Cell(index = Int.random(`in` = 0 until 91, using = random)),
          promotion = if (Int.random(`in` = 0 until 6, using = random) == 0) kinds.randomElement(using = random) else null)
        game = try {
          game.playing(trusting = move).game
        } catch (_: Game.IllegalMove) {
          break
        }
        moves.add(move)
      }
      val shared = SharedGame(variant = glinski, moves = moves, ending = if (game.outcome == null) Outcome.agreement else null)
      val read = SharedGame(url = shared.url())
      assertEquals(shared, read)
      try {
        read.game()
      } catch (_: FormatError) {
      }
    }
  }
}
