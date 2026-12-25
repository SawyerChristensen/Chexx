package com.owlorchard.hexchess

import java.io.File
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// 2.0's achievement conditions, held to what 1.x awarded in 200 recorded games, and to the rules
/// about who may earn what.
class EarnedAchievementsTests {
  private val glinski = Variant.glinski
  private val passAndPlay = Players(white = Players.Player.person, black = Players.Player.person)
  private val againstCPU = Players(white = Players.Player.person, black = Players.Player.cpu)

  // MARK: - The 200 games 1.x recorded

  /// What phase 0 recorded from 1.x for each game, playing both sides as the person here.
  private class V1Game(
    val hexPgn: List<Int>,
    val status: String,
    val winner: String?,
    val openings: List<String>,
    /// By ply.
    val earnedDuring: Map<Int, Set<String>>,
    val earnedAtEnd: List<String>,
  )

  private fun repository(): File =
    System.getProperty("hexchess.repo")?.let { File(it) }?.takeIf { File(it, "Package.swift").exists() }
      ?: generateSequence(File("").absoluteFile) { it.parentFile }.first { File(it, "Package.swift").exists() }

  private val v1Games: List<V1Game> by lazy {
    val text = File(repository(), "Tests/Support/Fixtures/v1-games.json").readText()
    Json.parseToJsonElement(text).jsonArray.map { element ->
      val game = element.jsonObject
      V1Game(
        hexPgn = game.getValue("hexPgn").jsonArray.map { it.jsonPrimitive.int },
        status = game.getValue("status").jsonPrimitive.content,
        winner = game["winner"]?.jsonPrimitive?.takeIf { it.isString }?.content,
        openings = game.getValue("openings").jsonArray.map { it.jsonPrimitive.content },
        earnedDuring = game.getValue("earnedDuring").jsonArray.associate { earned ->
          earned.jsonObject.getValue("ply").jsonPrimitive.int to
            earned.jsonObject.getValue("earned").jsonArray.map { it.jsonPrimitive.content }.toSet()
        },
        earnedAtEnd = game.getValue("earnedAtEnd").jsonArray.map { it.jsonPrimitive.content },
      )
    }
  }

  /// The game after each move. 1.x played on past some draws, and allowed some en passant
  /// captures 2.0 does not, so those moves are taken on trust.
  private fun positions(of: List<Move>): List<Game> {
    val games = mutableListOf<Game>()
    var game = Game(glinski)
    for ((ply, move) in of.withIndex()) {
      game = try {
        game.playing(move).game
      } catch (_: Exception) {
        Game(glinski, trusting = of.subList(0, ply + 1))
      }
      games.add(game)
    }
    return games
  }

  @Test fun testEveryMoveOf200GamesEarnsWhat1xAwarded() {
    // Unlocked when the piece is chosen, outside the rules 1.x recorded, or new in 2.0.
    val notRecorded = setOf(
      AchievementID.hextraPower, AchievementID.hexcalibur, AchievementID.hexcuseMe, AchievementID.hexcommunicated,
      AchievementID.hexodus, AchievementID.hexistentialCrisis,
    )
    var compared = 0

    for ((number, v1) in v1Games.withIndex()) {
      val moves = HexPgnV1.moves(from = v1.hexPgn)
      for ((index, game) in positions(of = moves).withIndex()) {
        val earned = EarnedAchievements.afterMove(game.lastMove!!, game, players = passAndPlay)
        val ids = (earned.toSet() - notRecorded).map { it.rawValue }.toSet()
        assertEquals("game $number, move ${index + 1}", v1.earnedDuring[index + 1] ?: emptySet<String>(), ids)
        compared += 1
      }
    }
    assertTrue(compared > 20_000)
  }

  @Test fun testEveryEndingOf200GamesEarnsWhat1xAwarded() {
    var compared = 0
    for ((number, v1) in v1Games.withIndex()) {
      val game = positions(of = HexPgnV1.moves(from = v1.hexPgn)).last()
      // Only where both versions agree on how the game ended: see bug 8 in the plan.
      val outcome = game.outcome
      if (outcome == null || outcome != expectedOutcome(v1)) continue

      val earned = EarnedAchievements.atEnd(outcome, game, players = passAndPlay)
      assertEquals("game $number", v1.earnedAtEnd.toSet(), earned.map { it.rawValue }.toSet())
      compared += 1
    }
    assertTrue(compared > 100)
  }

  @Test fun testOpeningsAreNamedAs1xNamedThem() {
    for (v1 in v1Games) {
      val game = positions(of = HexPgnV1.moves(from = v1.hexPgn)).last()
      val keys = Side.entries.mapNotNull { EarnedAchievements.openingKey(of = it, game) }
      assertEquals(v1.openings, keys)
    }
  }

  /// 1.x gave Hexterminator and Hextreme Measures to whoever was on the board, so the CPU mating
  /// you with its king earned you Hextreme Measures. 2.0 gives them only to a winner here, as
  /// every newer achievement for mating: each 1.x game that earned one is played again with the
  /// winner here and the CPU or someone online losing, then the other way round.
  @Test fun testMatingAchievementsGoOnlyToAWinnerHere() {
    val mating = setOf(AchievementID.hexecutioner.rawValue, AchievementID.hextremeMeasures.rawValue)
    var compared = 0
    for ((number, v1) in v1Games.withIndex()) {
      if (mating.none { it in v1.earnedAtEnd }) continue
      val game = positions(of = HexPgnV1.moves(from = v1.hexPgn)).last()
      val outcome = game.outcome
      if (outcome == null || outcome != expectedOutcome(v1)) continue
      val winner = outcome.winner ?: continue
      val expected = mating.intersect(v1.earnedAtEnd.toSet())

      for (other in listOf(Players.Player.cpu, Players.Player.remote)) {
        val person = Players.Player.person
        val winnerHere = if (winner == Side.white) Players(white = person, black = other) else Players(white = other, black = person)
        val loserHere = if (winner == Side.white) Players(white = other, black = person) else Players(white = person, black = other)
        val won = EarnedAchievements.atEnd(outcome, game, players = winnerHere).map { it.rawValue }.toSet()
        val lost = EarnedAchievements.atEnd(outcome, game, players = loserHere).map { it.rawValue }.toSet()
        assertEquals("game $number, winning against $other", expected, won.intersect(mating))
        assertEquals("game $number, mated by $other", emptySet<String>(), lost)
      }
      compared += 1
    }
    assertTrue(compared > 0)
  }

  private fun expectedOutcome(v1: V1Game): Outcome? {
    val winner: Side? = v1.winner?.let { if (it == "white") Side.white else Side.black }
    return when {
      v1.status == "checkmate" && winner != null -> Outcome.checkmate(winner = winner)
      v1.status == "stalemate" && winner != null -> Outcome.stalemate(by = winner)
      v1.status == "threefold" -> Outcome.repetition
      v1.status == "fiftyMove" -> Outcome.quietMoveLimit
      else -> null
    }
  }

  // MARK: - Who may earn what

  private fun afterMove(moves: String, from: Position? = null, players: Players): List<AchievementID> {
    var game = from?.let { Game(glinski, from = it) } ?: Game(glinski)
    for (move in glinski.moves(moves)) game = game.playing(move).game
    return EarnedAchievements.afterMove(game.lastMove!!, game, players = players)
  }

  private val cpuAsWhite = Players(white = Players.Player.cpu, black = Players.Player.person)

  @Test fun testOpeningWithTheKingEarnsHexpectTheUnexpectedForAPersonOnly() {
    // The pawn on b1 stays home, so that moving the rest is not Hexodus.
    val start = Position(glinski, white = "Kg1 Pf5 Pb1", black = "Kg10 Pf7")
    assertEquals(listOf(AchievementID.hexpectTheUnexpected), afterMove("g1 g2", from = start, againstCPU))
    assertEquals("the CPU's opening", emptyList<AchievementID>(), afterMove("g1 g2, g10 g9", from = start, againstCPU))
    assertEquals("not the first move", emptyList<AchievementID>(), afterMove("f5 f6, g10 g9, g1 g2", from = start, againstCPU))
  }

  @Test fun testPromotingEarnsHextraPowerAndAKnightHexcaliburToo() {
    val promoting = Position(glinski, white = "Kg1 Pf10", black = "Kb4")
    assertEquals(listOf(AchievementID.hextraPower), afterMove("f10 f11=5", from = promoting, againstCPU))
    assertEquals(listOf(AchievementID.hextraPower, AchievementID.hexcalibur), afterMove("f10 f11=2", from = promoting, againstCPU))
    assertEquals(emptyList<AchievementID>(), afterMove("f10 f11=2", from = promoting, cpuAsWhite))
  }

  @Test fun testAKingReachingTheOtherKingsStartEarnsHexpeditionForAnyoneButTheCPU() {
    // A pawn moves first each time, so the king's step is not also its side's opening, and
    // another stays home, so that it is not Hexodus either.
    val marching = Position(glinski, white = "Kg9 Pb1 Pc2", black = "Ka6 Pk7")
    assertEquals(listOf(AchievementID.hexpedition), afterMove("b1 b2, k7 k6, g9 g10", from = marching, passAndPlay))
    assertEquals(emptyList<AchievementID>(), afterMove("b1 b2, k7 k6, g9 g10", from = marching, cpuAsWhite))

    val black = Position(glinski, white = "Ka1 Pk1", black = "Kg2 Pb7 Pc7", sideToMove = Side.black)
    assertEquals(listOf(AchievementID.hexpedition), afterMove("b7 b6, k1 k2, g2 g1", from = black, passAndPlay))
  }

  @Test fun testCapturingEnPassantEarnsHexcuseMe() {
    val start = Position(glinski, white = "Ka1 Pf5", black = "Kl6 Pg6")
    assertEquals(listOf(AchievementID.hexcuseMe), afterMove("f5 f7, g6 f6", from = start, passAndPlay))
    assertEquals("the CPU's capture", emptyList<AchievementID>(), afterMove("f5 f7, g6 f6", from = start, againstCPU))
    assertEquals("a push", emptyList<AchievementID>(), afterMove("f5 f7, g6 g5", from = start, passAndPlay))
  }

  @Test fun testTakingTheLastBishopEarnsHexcommunicated() {
    val lastBishop = Position(glinski, white = "Ka1 Rf3", black = "Kl6 Bf8")
    assertEquals(listOf(AchievementID.hexcommunicated), afterMove("f3 f8", from = lastBishop, againstCPU))
    assertEquals(emptyList<AchievementID>(), afterMove("f3 f8", from = lastBishop, cpuAsWhite))

    val oneLeft = Position(glinski, white = "Ka1 Rf3", black = "Kl6 Bf8 Bf9")
    assertEquals("a bishop still on the board", emptyList<AchievementID>(), afterMove("f3 f8", from = oneLeft, againstCPU))
  }

  @Test fun testMovingEveryPieceFromHomeEarnsHexodus() {
    val start = Position(glinski, white = "Ka1 Pf5", black = "Kl6 Pk7")
    assertEquals(listOf(AchievementID.hexodus), afterMove("f5 f6, k7 k6, a1 a2", from = start, againstCPU))
    assertEquals("Black's king is still home", emptyList<AchievementID>(), afterMove("f5 f6, k7 k6", from = start, passAndPlay))
    assertEquals(emptyList<AchievementID>(), afterMove("f5 f6, k7 k6, a1 a2", from = start, cpuAsWhite))

    // A piece taken before it ever moved never leaves home.
    var game = Game(glinski, from = Position(glinski, white = "Ka1 Pf5", black = "Kl6 Qf9"))
    for (move in glinski.moves("a1 a2, f9 f5")) game = game.playing(move).game
    assertFalse(EarnedAchievements.hasMovedEveryPieceFromHome(Side.white, game))
  }

  @Test fun testTakingTheLastPieceButTheKingsEarnsHexistentialCrisisWhoeverTookIt() {
    val start = Position(glinski, white = "Kf3", black = "Kl6 Pf4")
    assertEquals("the CPU took it", listOf(AchievementID.hexistentialCrisis), afterMove("f3 f4", from = start, cpuAsWhite))
    assertTrue(afterMove("f3 f4", from = start, passAndPlay).contains(AchievementID.hexistentialCrisis))
    assertFalse(afterMove("f3 f2", from = start, passAndPlay).contains(AchievementID.hexistentialCrisis))
  }

  @Test fun testWinningOverBluetoothEarnsCloseHexcounters() {
    val nearby = Players(white = Players.Player.person, black = Players.Player.remote)
    assertEquals(listOf(AchievementID.closeHexcounters),
                 EarnedAchievements.forWinningNearby(Outcome.checkmate(winner = Side.white), glinski, players = nearby))
    assertEquals(listOf(AchievementID.closeHexcounters),
                 EarnedAchievements.forWinningNearby(Outcome.resignation(winner = Side.white), glinski, players = nearby))
    assertEquals(emptyList<AchievementID>(),
                 EarnedAchievements.forWinningNearby(Outcome.checkmate(winner = Side.black), glinski, players = nearby))
    assertEquals(emptyList<AchievementID>(), EarnedAchievements.forWinningNearby(Outcome.repetition, glinski, players = nearby))
  }

  @Test fun testSixDaysOfPuzzlesInARowEarnSixthSense() {
    assertEquals(emptyList<AchievementID>(), EarnedAchievements.forPuzzleStreak(5))
    assertEquals(listOf(AchievementID.sixthSense), EarnedAchievements.forPuzzleStreak(6))
    assertEquals(listOf(AchievementID.sixthSense), EarnedAchievements.forPuzzleStreak(40))
  }

  @Test fun testWinningEarnsHexceptionalWinAndBeatingTheCPUByCheckmateHexMachina() {
    assertEquals(listOf(AchievementID.hexceptionalWin, AchievementID.hexMachina),
                 EarnedAchievements.forWinning(Outcome.checkmate(winner = Side.white), glinski, players = againstCPU))
    assertEquals(listOf(AchievementID.hexceptionalWin),
                 EarnedAchievements.forWinning(Outcome.stalemate(by = Side.white), glinski, players = againstCPU))
    assertEquals(listOf(AchievementID.hexceptionalWin),
                 EarnedAchievements.forWinning(Outcome.checkmate(winner = Side.white), glinski, players = passAndPlay))
    assertEquals(emptyList<AchievementID>(),
                 EarnedAchievements.forWinning(Outcome.checkmate(winner = Side.black), glinski, players = againstCPU))
    assertEquals(emptyList<AchievementID>(), EarnedAchievements.forWinning(Outcome.repetition, glinski, players = passAndPlay))
  }

  /// A game the opponent gave up is a win like any other for whoever is left; how it stood on the
  /// board earns nothing, since nobody finished it. A draw agreed earns nobody anything.
  @Test fun testAGameGivenUpIsAWinForTheOtherPlayerAndADrawAgreedIsNobodys() {
    val joinedAsWhite = Players(white = Players.Player.person, black = Players.Player.remote)
    val madeAsBlack = Players(white = Players.Player.remote, black = Players.Player.person)
    val whiteWon = Outcome.resignation(winner = Side.white)
    assertEquals(listOf(AchievementID.hexceptionalWin, AchievementID.hexceededHexpectations),
                 EarnedAchievements.forWinning(whiteWon, glinski, players = joinedAsWhite))
    assertEquals("whoever resigned", emptyList<AchievementID>(), EarnedAchievements.forWinning(whiteWon, glinski, players = madeAsBlack))
    assertEquals(listOf(AchievementID.hexceptionalWin, AchievementID.friendlyHexchange),
                 EarnedAchievements.forWinning(Outcome.resignation(winner = Side.black), glinski, players = madeAsBlack))
    assertEquals(emptyList<AchievementID>(), EarnedAchievements.forWinning(Outcome.agreement, glinski, players = joinedAsWhite))

    val game = Game(glinski).ended(whiteWon)!!.game
    assertEquals(emptyList<AchievementID>(), EarnedAchievements.atEnd(whiteWon, game, players = joinedAsWhite))
    assertEquals(emptyList<AchievementID>(), EarnedAchievements.atEnd(Outcome.agreement, game, players = joinedAsWhite))
  }

  /// Online, whoever made the game plays Black and whoever joined it White, and 1.x awarded each a
  /// different achievement for winning.
  @Test fun testWinningOnlineEarnsWhat1xAwardedEachSeat() {
    val joinedAsWhite = Players(white = Players.Player.person, black = Players.Player.remote)
    val madeAsBlack = Players(white = Players.Player.remote, black = Players.Player.person)
    assertEquals(listOf(AchievementID.hexceptionalWin, AchievementID.hexceededHexpectations),
                 EarnedAchievements.forWinning(Outcome.checkmate(winner = Side.white), glinski, players = joinedAsWhite))
    assertEquals(listOf(AchievementID.hexceptionalWin, AchievementID.friendlyHexchange),
                 EarnedAchievements.forWinning(Outcome.stalemate(by = Side.black), glinski, players = madeAsBlack))
    assertEquals(emptyList<AchievementID>(),
                 EarnedAchievements.forWinning(Outcome.checkmate(winner = Side.white), glinski, players = madeAsBlack))
  }

  // MARK: - Secret ones

  /// The profile hides the ones Play Games does, and only until they are earned.
  @Test fun testSecretAchievementsAreHiddenUntilEarned() {
    val locked = AchievementID.entries.map { Achievement(id = it.rawValue, isUnlocked = false) }
    assertEquals(
      setOf("un_hexciting_finish", "hexpect_the_unexpected", "hexhausted", "hexistential_crisis", "seasoned_hexpert"),
      locked.filter { it.isHidden }.map { it.id }.toSet())
    val earned = AchievementID.entries.map { Achievement(id = it.rawValue, isUnlocked = true) }
    assertFalse(earned.any { it.isHidden })
  }
}
