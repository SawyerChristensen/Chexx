package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag

/// The board, with what the game says around it, laid out as chess.com lays out a game: the moves
/// in a bar across the top (`MoveHistoryStrip`), the opponent's bar against the top of the board
/// and the player's against its foot (`PlayerBar`), and under that the buttons that step back and
/// forward through the game (`GameControls`). The board is in the middle of the screen, the moves
/// half way between the top bar's buttons and the opponent's bar, and the step buttons half way
/// between the player's bar and the tab bar (`BoardPageLayout`). Where the space is wide, or
/// folded with its halves side by side, all but the board are a panel beside it as tall as it, as
/// a desktop chess app has: the opponent's bar at its top, the moves listed down the middle
/// (`MoveList`), and at its foot the step buttons over the player's bar: a size larger than a
/// phone's where there is room (a tablet on its side), at the column's sizes where there is not (a
/// foldable open; `BoardPageArrangement.panel`, `narrowPanel`). Folded like a laptop, they are a
/// column under the board (`BoardPage`).
///
/// The two sides are alike: the moves and the opponent's bar are the page's `above` and heading,
/// the player's bar and the step buttons its footer and `below`, each the same view wherever the
/// page puts it.
///
/// Whose move it is, check, the CPU thinking and the score at the end are said in the bars, at
/// their right, where chess.com has the clocks (`PlayerNote`), or beside a long name in the corner
/// the hexagon leaves empty between the bar and the board (`PlayerBarLayout`). In a game passed
/// between two people the board turns to whoever is to move, and the bars change places with it.
///
/// - `nearby`: The game with someone nearby, who may leave it.
/// - `showResult`: Brings the game-over card back over the board, once the game is over.
@Composable
fun GameTable(controller: GameController, seats: GameSeats, nearby: NearbyMatch? = null, showResult: () -> Unit, modifier: Modifier = Modifier) {
  val highlightEnabled by rememberSetting(SharedSetting.highlightEnabled)
  val coordinatesEnabled by rememberSetting(SharedSetting.coordinatesEnabled)
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)

  // The game as it stands, which the bars speak of.
  val game = controller.game
  val shown = controller.shownGame
  // What was taken as of the move on the board, so that stepping back gives the pieces back.
  val material = remember(shown) { GameMaterial(shown) }
  val table = GameTableNotes(controller, seats, nearby)
  val orientation = controller.orientation

  /// `side`'s bar, with the board on its `boardEdge`.
  @Composable
  fun bar(side: Side, boardEdge: Edge) {
    // A game passed between two people: the bars change places as the board turns.
    key(side) {
      PlayerBar(
        seat = seats[side], variant = game.variant, taken = material.taken(by = side), lead = material.lead(of = side),
        note = table.note(side), turnNote = table.turnNote(side), laterNotes = table.laterNotes(side), boardEdge = boardEdge)
    }
  }

  BoardPage(
    shape = game.board, aboveHeight = MoveHistoryStrip.height, hugsBoard = true, modifier = modifier,
    board = {
      BoardView(
        game = shown, orientation = orientation, movable = controller.movableSides,
        showsLegalMoves = highlightEnabled, showsCoordinates = coordinatesEnabled, lowMotion = lowMotionEnabled,
        onPickUp = { controller.pickedUp(it) }, onMove = { controller.play(it) }, modifier = Modifier.testTag(A11y.Game.board))
    },
    above = {
      Moves(moves = game.records.map { it.notation }, shownPly = controller.shownPly, show = { controller.show(ply = it) })
    },
    heading = { bar(orientation.opponent, Edge.bottom) },
    footer = { bar(orientation, Edge.top) },
    below = { GameControls(controller = controller, showResult = showResult) },
  )
}

/// What a game says of each side, in its bar (`PlayerNote.Kind`).
private class GameTableNotes(val controller: GameController, val seats: GameSeats, val nearby: NearbyMatch?) {
  private val game: Game get() = controller.game

  /// What the game says of `side`, as it stands: the score once it is over, with how its players
  /// ended it if they did; until then a draw they have offered, or something only of the side
  /// to move.
  fun note(side: Side): PlayerNote.Kind {
    val outcome = game.outcome
    if (outcome != null) {
      val winner = game.variant.winner(of = outcome)
        ?: return PlayerNote.Kind.score("½", won = false, how = if (outcome == Outcome.agreement) PlayerNote.Ending.drawAgreed else null)
      if (outcome is Outcome.resignation && winner != side) return PlayerNote.Kind.score("0", won = false, how = PlayerNote.Ending.resigned)
      return PlayerNote.Kind.score(if (winner == side) "1" else "0", won = winner == side)
    }
    val seat = seats[side]
    if (nearby?.opponentLeft == true && seat.isOpponentElsewhere) return PlayerNote.Kind.left
    val isToMove = game.sideToMove == side && !seat.isEmpty
    if (isToMove && game.position.isInCheck) return PlayerNote.Kind.check
    val offer = controller.drawOffer
    if (offer != null && (offer == DrawOffer.theirs) == seat.isOpponentElsewhere) return PlayerNote.Kind.drawOffered
    if (!isToMove) return PlayerNote.Kind.none
    return turnNote(side)
  }

  /// What else `side`'s bar may come to say in this game, which the large panel keeps room for
  /// from the first move (`PlayerNote`'s `later`): that they resigned, where the mode lets them
  /// and they are not the CPU, which never does; a draw offered and agreed, online; a partner
  /// gone, nearby; and once the game is over, what it says then.
  fun laterNotes(side: Side): List<PlayerNote.Kind> {
    val notes = mutableListOf<PlayerNote.Kind>()
    val actions = controller.mode.actions
    if (GameAction.resign in actions && controller.mode.players[side] != Players.Player.cpu) {
      notes.add(PlayerNote.Kind.score("0", won = false, how = PlayerNote.Ending.resigned))
    }
    if (GameAction.offerDraw in actions) {
      notes.add(PlayerNote.Kind.drawOffered)
      notes.add(PlayerNote.Kind.score("½", won = false, how = PlayerNote.Ending.drawAgreed))
    }
    if (nearby != null && seats[side].isOpponentElsewhere) notes.add(PlayerNote.Kind.left)
    val now = note(side)
    if (game.outcome != null && now !in notes) notes.add(now)
    return notes
  }

  /// What `side`'s bar says at each of its turns: "Your turn" for whoever plays on this device,
  /// "Thinking..." for the CPU and "Waiting..." for someone on another device.
  fun turnNote(side: Side): PlayerNote.Kind = when (controller.mode.players[side]) {
    Players.Player.person -> PlayerNote.Kind.yourTurn
    Players.Player.cpu -> PlayerNote.Kind.thinking
    Players.Player.remote -> PlayerNote.Kind.waiting
  }
}

/// The game's moves (`MoveHistoryStrip`), in the menu's colours: across the screen from edge to
/// edge, and a panel in the column beside a board; listed down a game's panel beside it
/// (`MoveList`).
@Composable
private fun Moves(moves: List<String>, shownPly: Int, show: (Int) -> Unit) {
  val arrangement = LocalBoardPageArrangement.current
  // Every game is Gliński's while switching variants is off (`VariantPicker`). The key misspells
  // Gliński; its English translation does not.
  val title = L("Glińkski's Variant")
  if (arrangement.isPanel) {
    MoveList(
      title = title, moves = moves, shownPly = shownPly, track = GameColors.track(), wordsOnAccent = GameColors.onAccent(),
      isNarrow = arrangement == BoardPageArrangement.narrowPanel, show = show)
  } else {
    MoveHistoryStrip(
      title = title, moves = moves, shownPly = shownPly, track = GameColors.track(), wordsOnAccent = GameColors.onAccent(),
      isPanel = arrangement == BoardPageArrangement.column, show = show)
  }
}

/// The menu's colours as a game's views use them, in the theme and the mode the page is drawn in.
internal object GameColors {
  @Composable
  fun isDark(): Boolean = isSystemInDarkTheme()

  /// The pale accent under what a game's bars and buttons stand on (`MenuBackground.track`).
  @Composable
  fun track(): Color = MenuBackground.track(dark = isDark(), theme = LocalAppTheme.current)

  /// The words on a filled menu button: white, or in dark mode the background's own dark.
  @Composable
  fun onAccent(): Color = if (isDark()) MenuBackground.color(dark = true) else Color.White

  /// The accent's words (`AppTheme.words(in:)`).
  @Composable
  fun words(): Color = LocalAppTheme.current.words(dark = isDark())
}
