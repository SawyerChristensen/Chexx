package com.owlorchard.hexchess

/// Which achievements a move or an ending earns, worked out from the game alone. 2.0's version of
/// `AchievementRules`, which read 1.x's position.
///
/// Pure functions, so every condition is testable without playing a game that earns it.
///
/// The Swift's `in:` label is a word Kotlin keeps: pass the game (or the variant) by position.
object EarnedAchievements {
  /// Achievements earned by the move just played.
  ///
  /// - `in`: the game after the move.
  /// - `players`: who plays each side. Achievements go to the people here, never to the CPU.
  fun afterMove(record: MoveRecord, `in`: Game, players: Players): List<AchievementID> {
    val game = `in`
    val mover = record.piece.side
    val isRoyal = game.variant.kind(withID = record.piece.kind)?.isRoyal == true
    val earned = mutableListOf<AchievementID>()

    if (players[mover] == Players.Player.person) {
      if (isRoyal && game.records.count { it.piece.side == mover } == 1) {
        earned.add(AchievementID.hexpectTheUnexpected)
      }
      val promotion = record.move.promotion
      if (promotion != null) {
        earned.add(AchievementID.hextraPower)
        if (promotion == PieceKind.ID.knight) earned.add(AchievementID.hexcalibur)
      }
      if (game.tally.promotions(by = mover) >= 3) earned.add(AchievementID.hexceptionalMorale)
      // Every tile landed on at least once, by either side.
      if (game.tally.visited.size == game.board.cellCount) earned.add(AchievementID.hexplorer)
      // Fifty moves each.
      if (game.records.size > 100) earned.add(AchievementID.hexhausted)
      if (record.isEnPassant) earned.add(AchievementID.hexcuseMe)
      // The last of the other side's bishops: three in Gliński's game, one on each colour.
      if (record.captured?.kind == PieceKind.ID.bishop &&
        game.position.pieces(of = mover.opponent).none { it.piece.kind == PieceKind.ID.bishop }
      ) {
        earned.add(AchievementID.hexcommunicated)
      }
      if (hasMovedEveryPieceFromHome(mover, game)) earned.add(AchievementID.hexodus)
    }

    // Down to the two kings, whoever took the last piece: for everyone playing here.
    if (record.captured != null && game.position.pieces.size == 2 && players.localSides.isNotEmpty()) {
      earned.add(AchievementID.hexistentialCrisis)
    }

    // The king all the way to where the other king started. Anyone's but the CPU's, so either
    // player of a pass-and-play game can earn it.
    if (players[mover] != Players.Player.cpu && isRoyal &&
      record.move.to == Position(game.variant).royalCell(of = mover.opponent)
    ) {
      earned.add(AchievementID.hexpedition)
    }
    return earned
  }

  /// Achievements earned by how the game ended, for the board alone. Those that depend on who
  /// was playing are `forWinning`.
  fun atEnd(outcome: Outcome, `in`: Game, players: Players): List<AchievementID> {
    val game = `in`
    val winner = outcome.winner ?: return emptyList()
    val loser = winner.opponent
    val position = game.position
    val localUserWon = players[winner] == Players.Player.person
    val earned = mutableListOf<AchievementID>()

    when (outcome) {
      is Outcome.checkmate -> {
        // Every one of these is for mating, so only for a winner here: the CPU or someone on
        // another device mating you earns you nothing (Sawyer, December 2026; 1.x gave
        // Hexterminator and Hextreme Measures to whoever was on the board).
        if (localUserWon) {
          // The loser down to a bare king.
          if (position.pieces(of = loser).size == 1) earned.add(AchievementID.hexecutioner)

          // The kings finished one tile from facing each other: there is a tile both could
          // step to, were it not for check.
          val winnerReach = kingReach(of = winner, position)
          val loserReach = kingReach(of = loser, position)
          if (winnerReach.any { it in loserReach }) earned.add(AchievementID.hextremeMeasures)

          // Put in check three times along the way. Checkmate is not counted.
          if (game.tally.timesInCheck(winner) >= 3) earned.add(AchievementID.greatHexcape)
          // Every piece the winner started with is still on the board.
          if (position.pieces(of = winner).size == Position(game.variant).pieces(of = winner).size) {
            earned.add(AchievementID.tacticalHexcellence)
          }
        }
      }

      is Outcome.stalemate -> {
        // For delivering it, whether the variant scores it as a win (Gliński's, at three
        // quarters) or a draw.
        if (localUserWon) earned.add(AchievementID.unHexcitingFinish)
      }

      // Nothing for how a game given up stood on the board: the winner did not finish it.
      else -> Unit
    }
    return earned
  }

  /// Achievements for winning at all, which depend on who lost. A stalemate is a win where the
  /// variant scores it as one.
  fun forWinning(outcome: Outcome, `in`: Variant, players: Players): List<AchievementID> {
    val winner = `in`.winner(of = outcome) ?: return emptyList()
    if (players[winner] != Players.Player.person) return emptyList()
    val earned = mutableListOf(AchievementID.hexceptionalWin)
    when (players[winner.opponent]) {
      Players.Player.cpu -> if (outcome is Outcome.checkmate) earned.add(AchievementID.hexMachina)
      // Online, whoever joins a game plays White and whoever made it Black: "Win a joined
      // game", or a game someone joined, which earns Friendly Hexchange when they join.
      Players.Player.remote ->
        earned.add(if (winner == Side.white) AchievementID.hexceededHexpectations else AchievementID.friendlyHexchange)
      Players.Player.person -> Unit
    }
    return earned
  }

  /// Achievements for winning a game against someone nearby, over Bluetooth, beyond those for
  /// winning at all.
  fun forWinningNearby(outcome: Outcome, `in`: Variant, players: Players): List<AchievementID> {
    val winner = `in`.winner(of = outcome) ?: return emptyList()
    if (players[winner] != Players.Player.person) return emptyList()
    return listOf(AchievementID.closeHexcounters)
  }

  /// Days in a row the daily puzzle has been solved, today's included.
  const val sixthSenseStreak = 6

  /// Achievements for a streak of daily puzzles, as the day's is solved.
  fun forPuzzleStreak(days: Int): List<AchievementID> =
    if (days >= sixthSenseStreak) listOf(AchievementID.sixthSense) else emptyList()

  /// Hexodus: every piece `side` began with has stepped off the tile it began on, none of them
  /// taken there first.
  fun hasMovedEveryPieceFromHome(side: Side, `in`: Game): Boolean {
    val game = `in`
    val home = startingTiles(of = side, game)
    for (record in game.records) {
      if (record.piece.side == side) {
        home.remove(record.move.from)
      } else {
        val taken = record.capturedOn
        if (taken != null && home.contains(taken)) return false
      }
    }
    return home.isEmpty()
  }

  /// Where `side`'s pieces stood as the game began, worked back from where they stand now, so
  /// that a game begun from any position is read right.
  private fun startingTiles(of: Side, game: Game): MutableSet<Cell> {
    val tiles = game.position.pieces(of = of).map { it.cell }.toMutableSet()
    for (record in game.records.asReversed()) {
      if (record.piece.side == of) {
        tiles.remove(record.move.to)
        tiles.add(record.move.from)
      } else {
        record.capturedOn?.let { tiles.add(it) }
      }
    }
    return tiles
  }

  /// Names a side's first move, for Hexperimenter's count of different winning openings. The tile
  /// numbers are 1.x's, so openings counted by 1.x and by 2.0 are counted once.
  fun openingKey(of: Side, `in`: Game): String? {
    val first = `in`.records.firstOrNull { it.piece.side == of } ?: return null
    return "${first.move.from.index}-${first.move.to.index}"
  }

  /// Where a side's king could step, were check no matter. Tiles its own pieces hold are not
  /// among them.
  private fun kingReach(of: Side, position: Position): Set<Cell> {
    val king = position.royalCell(of = of) ?: return emptySet()
    return position.reach(from = king).toSet()
  }
}
