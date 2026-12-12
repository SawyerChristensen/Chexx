package com.owlorchard.hexchess

import com.owlorchard.hexchess.FormatsFixtures.move
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Test

/// ANDROID: the Swift's tests of 1.x's files are left out with their readers; what 2.0 writes, and
/// reads back, is all here.
class SavedGameTests {
  val cpu = SavedGame.Opponent.cpu(side = Side.black, level = "extraHard")
  val glinski = Variant.ID(rawValue = "glinski")

  // MARK: - 1.x files

  /// ANDROID: 1.x was never on Android, so a file of its is no saved game here.
  @Test fun aFileOf1xIsRefused() {
    for (name in listOf("v1.3.2-singlePlayer", "v1.5-singlePlayer-cpuWhite", "v1.5-passAndPlay", "v1.5-noMoves")) {
      assertEquals(
        name, FormatError.notASavedGame,
        assertThrows(FormatError::class.java) { SavedGame(data = FormatsFixtures.data("saves/$name.json"), legacyOpponent = cpu) })
    }
  }

  /// Resuming in 1.x forgot en passant rights, the 50-move count, repetitions and the tallies.
  /// All of them come from the moves, so a save gets them back.
  ///
  /// ANDROID: the Swift reads a file of 1.x's here; this saves 1.x's game as 2.0 does, and opens that.
  @Test fun resumingLosesNothing() {
    val v1 = FormatsFixtures.v1Games.first { it.halfmoveClock > 20 && it.timesInCheck != listOf(0, 0) }
    val saved = SavedGame(
      variant = glinski, rulesRevision = 1, moves = v1.moves, opponent = SavedGame.Opponent.passAndPlay,
      savedAt = 1_800_000_000.0)
    val game = SavedGame(data = saved.data(), legacyOpponent = SavedGame.Opponent.passAndPlay).game()
    assertEquals(v1.halfmoveClock, game.position.quietPlies)
    assertEquals(v1.timesInCheck, Side.entries.map { game.tally.timesInCheck(it) })
    assertEquals(v1.visitedTiles, game.tally.visited.size)
  }

  /// A game begun under older rules, as one that came from an iPhone may have been, is trusted.
  @Test fun aSaveWithALateEnPassantCaptureStillOpens() {
    val moves = listOf("b1 b2", "f7 f6", "e4 e6", "b7 b5", "c2 c3", "f6 e5").map { Variant.glinski.move(it) }
    var saved = SavedGame(
      variant = glinski, rulesRevision = 1, moves = moves, opponent = SavedGame.Opponent.passAndPlay,
      savedAt = 1_800_000_000.0)
    assertEquals(6, saved.game().moves.size)
    assertThrows(Game.IllegalMove::class.java) { saved.copy(rulesRevision = 2).game() }

    // Continued under 2.0's rules and saved again, it still opens.
    saved = saved.copy(moves = saved.moves + Variant.glinski.move("c3 c4"))
    val again = SavedGame(data = saved.data(), legacyOpponent = SavedGame.Opponent.passAndPlay)
    assertEquals(7, again.game().moves.size)
  }

  // MARK: - Version 2

  @Test fun roundTrips() {
    for (v1 in FormatsFixtures.v1Games) {
      val saved = SavedGame(
        variant = glinski, rulesRevision = 1, moves = v1.moves,
        opponent = SavedGame.Opponent.cpu(side = Side.white, level = "hard"), savedAt = 1_800_000_000.0)
      assertEquals(saved, SavedGame(data = saved.data(), legacyOpponent = SavedGame.Opponent.passAndPlay))
    }
  }

  /// If this fails, files people already have would stop opening. Add a format 3 instead.
  @Test fun formatTwoIsFrozen() {
    val saved = SavedGame(
      variant = glinski, rulesRevision = 2,
      moves = listOf("e4 e6", "g7 g6").map { Variant.glinski.move(it) } + Variant.glinski.move("g9 g10 queen"),
      opponent = cpu, savedAt = 1_800_000_000.0)
    val text = """{"cpu":{"level":"extraHard","side":"black"},"format":2,"moves":["e4-e6","g7-g6","g9-g10=queen"],"rules":2,"savedAt":"2027-01-15T08:00:00Z","variant":"glinski"}"""
    assertEquals(text, String(saved.data(), Charsets.UTF_8))
    assertEquals(saved, SavedGame(data = text.toByteArray(), legacyOpponent = SavedGame.Opponent.passAndPlay))
  }

  /// ANDROID: not in the Swift's tests. Two people sharing a device have no `cpu` in the file, and
  /// a date is written in whole seconds, as the iPhone writes it.
  @Test fun passAndPlayIsWrittenAsTheIPhoneWritesIt() {
    val saved = SavedGame(
      variant = glinski, rulesRevision = 2, moves = emptyList(), opponent = SavedGame.Opponent.passAndPlay,
      savedAt = 1_800_000_000.7)
    val text = """{"format":2,"moves":[],"rules":2,"savedAt":"2027-01-15T08:00:00Z","variant":"glinski"}"""
    assertEquals(text, String(saved.data(), Charsets.UTF_8))
    assertEquals(saved.copy(savedAt = 1_800_000_000.0), SavedGame(data = text.toByteArray()))
    // The dates the iPhone reads: an hour from Greenwich, and finer than a second.
    val elsewhere = text.replace("08:00:00Z", "09:00:00.5+01:00")
    assertEquals(1_800_000_000.5, SavedGame(data = elsewhere.toByteArray()).savedAt, 0.0)
  }

  @Test fun aNewGameIsCheckedWhenItIsOpened() {
    val saved = SavedGame(
      variant = glinski, rulesRevision = 2, moves = listOf(Variant.glinski.move("e4 e7")),
      opponent = SavedGame.Opponent.passAndPlay, savedAt = System.currentTimeMillis() / 1000.0)
    assertThrows(Game.IllegalMove::class.java) { saved.game() }
  }

  @Test fun badFilesSayWhatIsWrong() {
    val cases = listOf(
      "" to FormatError.notASavedGame,
      "[]" to FormatError.notASavedGame,
      """{"hexPgn":[0]}""" to FormatError.notASavedGame,
      """{"format":3}""" to FormatError.newerFormat(3),
      """{"format":2,"variant":"chess","rules":1,"moves":[],"savedAt":"2027-01-15T08:00:00Z"}""" to FormatError.unknownVariant("chess"),
      """{"format":2,"variant":"glinski","rules":2,"moves":["e4-j5"],"savedAt":"2027-01-15T08:00:00Z"}""" to FormatError.unreadableMove("e4-j5"),
      """{"format":2,"variant":"glinski","rules":2,"moves":["e4"],"savedAt":"2027-01-15T08:00:00Z"}""" to FormatError.unreadableMove("e4"),
      """{"format":2,"variant":"glinski","rules":2,"moves":["e4-e5=rock"],"savedAt":"2027-01-15T08:00:00Z"}""" to FormatError.unreadableMove("e4-e5=rock"),
      // ANDROID: not in the Swift's list: a date that is none, and a file with its date missing.
      """{"format":2,"variant":"glinski","rules":2,"moves":[],"savedAt":"2027-01-15 08:00"}""" to FormatError.notASavedGame,
      """{"format":2,"variant":"glinski","rules":2,"moves":[]}""" to FormatError.notASavedGame,
    )
    for ((text, error) in cases) {
      assertEquals(
        text, error,
        assertThrows(FormatError::class.java) { SavedGame(data = text.toByteArray(), legacyOpponent = SavedGame.Opponent.passAndPlay) })
    }
  }
}
