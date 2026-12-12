package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlin.time.Duration.Companion.seconds
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/// The Puzzles tab: the day's puzzle, the same for everyone, to solve on the board.
///
/// No title in the top bar, as on the Play and Learn tabs: the tab bar names it, and the streak
/// is all the top bar holds, at its start, where the Play tab has its trophy and the Learn tab its
/// contents. Where the tabs run down the side in a rail (a wide window, a foldable open: the
/// iPhone Duo's), the streak stands over the heading instead, in the middle (Sawyer, December
/// 2026): the column beside the rail has no room for it.
///
/// ANDROID: each tab draws its own top row (`HomeTopBar`), so there is no one view over the tabs
/// to tell that the corner is empty (`TopCorner.leavesEmpty`).
@Composable
fun PuzzlesTab(
  /// Kept by the home screen, so that leaving the tab and coming back keeps the player's place.
  session: MutableState<PuzzleSession?>,
  modifier: Modifier = Modifier,
) {
  val services = LocalGameServices.current
  /// The streak stands over the heading, not in the top bar (see `PuzzlesTab`).
  val streakIsOverHeading = LocalWindowShape.current.usesRail
  val current = session.value

  /// A new day brings a new puzzle, even with the app left open.
  fun loadToday() {
    val today = PuzzleSession.today(
      achievements = services.achievements, reviews = services.reviews, sounds = services.sounds,
    ) ?: return
    if (today.day == session.value?.day) return
    session.value = today
  }

  Column(modifier = modifier.fillMaxSize()) {
    HomeTopBar(
      leading = {
        if (current != null && !streakIsOverHeading) {
          TopCornerStreak(count = PuzzlesTab.streakCount(current), isLit = PuzzlesTab.streakIsLit(current))
        }
      },
    )
    if (current != null) {
      // Over and under the board, or a column beside it (`BoardPage`). The status and the
      // buttons keep room for each other under the board, so neither moves the board.
      BoardPage(
        shape = current.game.board,
        board = { PuzzleBoard(current) },
        heading = { PuzzleHeading(current, streakIsOverHeading = streakIsOverHeading) },
        footer = { arrangement -> PuzzleFooter(current, arrangement = arrangement, hasVerticalBar = streakIsOverHeading) },
        modifier = Modifier.weight(1f),
      )
    }
  }

  LaunchedEffect(Unit) {
    // ANDROID: the year's puzzles are read and proved off the main thread the first time, so the
    // tab comes up without a hitch; after that they are kept (`PuzzleSession.shipped`).
    withContext(Dispatchers.Default) { PuzzleSession.shipped() }
    loadToday()
  }
  LaunchedEffect(current?.day) {
    // Midnight, with the tab open: the next puzzle, and the streak as it now stands.
    val midnight = PuzzleSession.nextPuzzleTime()
    delay((midnight - System.currentTimeMillis() / 1000.0 + 1).seconds)
    loadToday()
  }
  val isOver = current?.isOver
  var wasOver by remember { mutableStateOf(isOver) }
  LaunchedEffect(isOver) {
    if (isOver == wasOver) return@LaunchedEffect
    wasOver = isOver
    // Today's done: its reminder goes, and tomorrow's speaks of the streak.
    Platform.scope.launch { PuzzleReminders.refresh() }
  }
}

object PuzzlesTab {
  fun streakCount(session: PuzzleSession): Int = session.streak.count(on = session.day)

  /// Today's puzzle is solved: the streak's badge glows.
  fun streakIsLit(session: PuzzleSession): Boolean = session.streak.result(on = session.day) == PuzzleStreak.Result.solved

  internal const val statusHeight = 32.0
  internal const val statusGap = 8.0
  internal const val buttonGap = 12.0

  /// The help buttons are four fifths of the menu's size, as the game-over card's buttons are.
  internal const val buttonScale = 0.8

  /// What to find. A mate says in how many moves, as a chess problem does: a slower mate is not
  /// the answer, and the player should know it. The moves are those still to make, so a mate in
  /// three reads "Mate in 2" once its first move is made, by the player or for them; a puzzle
  /// that is over is named by its whole length again.
  fun goal(session: PuzzleSession): String {
    val moves = if (session.isOver) session.puzzle.solverMoves else session.movesLeft
    return when (session.puzzle.goal) {
      DailyPuzzle.Goal.mate -> if (moves > 1) L("Mate in %lld", moves) else L("Find the checkmate")
      DailyPuzzle.Goal.material -> L("Win material")
    }
  }
}

@Composable
private fun PuzzleBoard(session: PuzzleSession, modifier: Modifier = Modifier) {
  val highlightEnabled by rememberSetting(SharedSetting.highlightEnabled)
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)
  val coordinatesEnabled by rememberSetting(SharedSetting.coordinatesEnabled)

  BoardView(
    game = session.game, orientation = session.puzzle.solver,
    movable = if (session.canMove) setOf(session.puzzle.solver) else emptySet(),
    showsLegalMoves = highlightEnabled, showsCoordinates = coordinatesEnabled,
    lowMotion = lowMotionEnabled, hint = session.hint,
    // Not the tab's own scope: a reply on its way still comes if the player goes to another tab.
    onMove = { move -> Platform.scope.launch { session.play(move) } },
    modifier = modifier.testTag(A11y.Puzzle.board),
  )
}

/// Who is to move and what to find, under the streak where the top bar has no room for it.
@Composable
private fun PuzzleHeading(session: PuzzleSession, streakIsOverHeading: Boolean) {
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)
  val dark = isSystemInDarkTheme()
  Column(
    modifier = Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(14.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    if (streakIsOverHeading) {
      StreakBadge(count = PuzzlesTab.streakCount(session), isLit = PuzzlesTab.streakIsLit(session))
    }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
      PhoneWords(
        text = if (session.puzzle.solver == Side.white) L("White to move") else L("Black to move"),
        type = PhoneType.title2, color = SystemColors.label(dark), weight = FontWeight.SemiBold,
      )
      val goal = PuzzlesTab.goal(session)
      val words: @Composable (String) -> Unit = {
        PhoneWords(
          text = it, type = PhoneType.body, color = SystemColors.secondaryLabel(dark),
          modifier = Modifier.testTag(A11y.Puzzle.goal),
        )
      }
      if (lowMotionEnabled) {
        words(goal)
      } else {
        AnimatedContent(targetState = goal, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "goal") { words(it) }
      }
    }
  }
}

/// The status over the buttons, the same two views under the board and in the column beside it.
///
/// Under the board, as much room is left under the buttons as the status takes over them, so they
/// sit halfway between the board and the tab bar, and neither moves when the status or the
/// buttons change. Once the puzzle is done, the note in the buttons' place may use that room too.
/// Where the tabs run down the side there is no tab bar under it: the room goes, and the page's
/// margins from the screen's edges are even instead (`BoardPage`).
@Composable
private fun PuzzleFooter(session: PuzzleSession, arrangement: BoardPageArrangement, hasVerticalBar: Boolean) {
  val isUnderBoard = arrangement == BoardPageArrangement.stacked
  val keepsRoomUnder = isUnderBoard && !hasVerticalBar
  Column(
    verticalArrangement = Arrangement.spacedBy((if (isUnderBoard) PuzzlesTab.statusGap else BoardPageLayout.spacing).dp),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    Box(
      modifier = if (isUnderBoard) Modifier.fillMaxWidth().height(PuzzlesTab.statusHeight.dp) else Modifier.fillMaxWidth().heightIn(min = 44.dp),
      contentAlignment = Alignment.Center,
    ) {
      PuzzleStatus(session)
    }
    Box(
      modifier = if (isUnderBoard) {
        Modifier.fillMaxWidth().height(
          (MenuButtonLabel.height + (if (keepsRoomUnder) PuzzlesTab.statusHeight + PuzzlesTab.statusGap else 0.0)).dp,
        )
      } else {
        Modifier.fillMaxWidth()
      },
      contentAlignment = if (keepsRoomUnder) Alignment.TopCenter else Alignment.Center,
    ) {
      // The note may be taller than a button's room, and reaches past it rather than being cut.
      Box(
        modifier = Modifier.wrapContentHeight(align = if (keepsRoomUnder) Alignment.Top else Alignment.CenterVertically, unbounded = true),
        contentAlignment = Alignment.Center,
      ) {
        PuzzleActions(session, arrangement = arrangement)
      }
    }
  }
}

@Composable
private fun PuzzleStatus(session: PuzzleSession) {
  val dark = isSystemInDarkTheme()
  val green = SystemColors.green(dark)
  val (words, color) = when {
    // Over is "Checkmate!", whether the player made the mate or was shown it.
    session.isOver -> (if (session.puzzle.goal == DailyPuzzle.Goal.mate) L("Checkmate!") else L("Brilliant!")) to green
    session.feedback == PuzzleSession.Feedback.wrong -> L("Not quite. Try again!") to SystemColors.red(dark)
    session.feedback == PuzzleSession.Feedback.right -> L("Best move!") to green
    else -> "" to Color.Unspecified
  }
  PhoneWords(
    text = words, type = PhoneType.title3, color = color, weight = FontWeight.SemiBold,
    lineLimit = 1, minimumScaleFactor = 0.5,
    modifier = Modifier.fillMaxWidth().testTag(A11y.Puzzle.status),
  )
}

/// Hint and Show next move while there is a move to find; once the last is out, when the next
/// puzzle comes.
///
/// Hint points to the piece to move: it wiggles where it stands, and nothing moves (Sawyer,
/// December 2026). Show next move makes one of the solver's moves, and the reply follows: a
/// mate in three becomes a mate in two to find, and three presses play it all (in place of a
/// Show Solution that played the whole line at once). Side by side under the board, Hint first,
/// the lesser help, and narrower; one over the other in the column beside it, which is narrow.
/// The menu's outlined buttons: asking is not the thing to do here, so neither is filled, and
/// they are four fifths of the menu's size, as the game-over card's buttons are. They keep a
/// full button's room, so nothing else moves.
@Composable
private fun PuzzleActions(session: PuzzleSession, arrangement: BoardPageArrangement) {
  if (session.isOver) {
    PuzzleFinishedNote(isSolved = session.isSolved, streak = session.streak.count(on = session.day))
    return
  }
  val isUnderBoard = arrangement == BoardPageArrangement.stacked
  val hint: @Composable (Modifier) -> Unit = { modifier ->
    HelpButton(
      L("Hint"), width = if (isUnderBoard) 120.0 else 200.0, id = A11y.Puzzle.hint, enabled = session.canMove,
      modifier = modifier, action = { session.showHint() },
    )
  }
  val showNextMove: @Composable (Modifier) -> Unit = { modifier ->
    HelpButton(
      L("Show next move"), width = 200.0, id = A11y.Puzzle.showNextMove, enabled = session.canMove,
      modifier = modifier, action = { Platform.scope.launch { session.showNextMove() } },
    )
  }
  if (isUnderBoard) {
    Row(
      modifier = Modifier.fillMaxWidth(),
      horizontalArrangement = Arrangement.spacedBy(PuzzlesTab.buttonGap.dp, Alignment.CenterHorizontally),
      verticalAlignment = Alignment.CenterVertically,
    ) {
      hint(Modifier)
      // What the row has left, on a narrow phone.
      showNextMove(Modifier.weight(1f, fill = false))
    }
  } else {
    Column(verticalArrangement = Arrangement.spacedBy(PuzzlesTab.buttonGap.dp), horizontalAlignment = Alignment.CenterHorizontally) {
      hint(Modifier)
      showNextMove(Modifier)
    }
  }
}

/// One of the two help buttons: the menu's outlined button, hexagon-ended, in the serif, at four
/// fifths of the menu's size and no wider than `width`, in a full button's room. The Swift's plain
/// button: it knocks at nothing, dims under a finger, and is faded to half while it can do nothing.
@Composable
private fun HelpButton(title: String, width: Double, id: String, enabled: Boolean, modifier: Modifier = Modifier, action: () -> Unit) {
  val interaction = remember { MutableInteractionSource() }
  val isPressed by interaction.collectIsPressedAsState()
  Box(modifier = modifier.height(MenuButtonLabel.height.dp), contentAlignment = Alignment.Center) {
    CompositionLocalProvider(LocalMenuScale provides PuzzlesTab.buttonScale) {
      MenuButtonLabel(
        title, size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined,
        modifier = Modifier
          .widthIn(max = width.dp)
          .testTag(id)
          .alpha(if (!enabled) PlainButtonStyle.disabledOpacity else if (isPressed) 0.6f else 1f)
          .clickable(interactionSource = interaction, indication = null, enabled = enabled, role = Role.Button, onClick = action),
      )
    }
  }
}
