package com.owlorchard.hexchess

import android.view.Window
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.MutableTransitionState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionOnScreen
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.toSize
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.DialogWindowProvider
import androidx.core.view.WindowCompat
import kotlinx.coroutines.delay

/// A game being played in the Play tab: how it began, and the controller playing it. Kept by the
/// home screen, as the puzzle is, so that another tab and back finds the game as it was, still
/// going: the CPU still thinking, the online game still listening. It stops only when the player
/// leaves it (`PlayTab`).
data class PlayingGame(val setup: GameSetup, val controller: GameController) {
  /// ANDROID: what the iPhone's `GameScreen` keeps in its own `@State`. There the Play tab's views
  /// live on while another tab is shown; here only the chosen tab is composed, so what the screen
  /// must remember goes with the game: coming back from another tab made the card, already put
  /// away, come up again.
  val screen = Screen(before = controller.game.outcome)

  class Screen(
    /// The outcome the card was last decided for.
    var before: Outcome?,
  ) {
    /// The game-over card is up.
    var showsResult by mutableStateOf(false)

    /// The screen has appeared, and decided whether to show the card.
    var isDecided = false
  }
}

/// A game, drawn as the Puzzles tab is: the board on the home screen's background, in the Play tab
/// in the menu's place, under the tab's own top bar, whose corner button is then the way out of
/// the game (`PlayTab`). The tab bar stays. The board and what goes with it are a `BoardPage`
/// (`GameTable`): the moves across the top, a bar for each player against the board. When the game
/// ends, a card over it says how (`GameOverCard`); put away, it comes back at the checkered flag
/// under the board. A game opened from its link (`GameReplay`) is there to be looked at: the board
/// is not covered, and its card waits at the flag.
///
/// ANDROID: the system's back gesture leaves the game, as the corner's chevron does, and puts the
/// card away while that is up. There is no SharePlay, so a game nearby has no rematch.
///
/// - `leave`: Out of the game, back to the menu page it was started from.
@Composable
fun GameScreen(game: PlayingGame, leave: () -> Unit, modifier: Modifier = Modifier) {
  val controller = game.controller
  val setup = game.setup
  val account = LocalAccount.current
  val screen = game.screen
  var showsResult by screen::showsResult

  val replay = setup.replay
  val seats = if (replay != null) GameSeats(replay = replay) else GameSeats(
    controller = controller, match = setup.match, nearby = setup.nearbyMatch, account = account)

  SystemBack(onBack = leave)

  // Initially too: a resumed game that turns out to be over says so at once.
  val outcome = controller.game.outcome
  LaunchedEffect(controller, outcome) {
    // Back from another tab, with nothing new: the card is where it was left.
    if (screen.isDecided && screen.before == outcome) return@LaunchedEffect
    val was = screen.before
    val shows = outcome != null && replay == null
    // A mate made just now is seen first: its king hops, lands on its side and its tile turns
    // red, where the card would cover it.
    if (shows && outcome is Outcome.checkmate && was == null) {
      delay(BoardView.checkmateTime)
      showsResult = controller.game.outcome != null
    } else {
      showsResult = shows
    }
    // Only now: a wait cut short by another tab is waited again.
    screen.before = outcome
    screen.isDecided = true
  }

  // Where on the screen the game is: the card stands in the middle of it.
  var place by remember { mutableStateOf<Rect?>(null) }
  Box(modifier.fillMaxSize().onGloballyPositioned { place = it.onScreen() }) {
    GameTable(controller = controller, seats = seats, nearby = setup.nearbyMatch, showResult = { showsResult = true })
  }

  // Online and nearby the players are named, and there is no rematch, and online the change to
  // the player's rating appears once the server has it. A game opened from its link is theirs too.
  val isElsewhere = setup.match != null || setup.nearbyMatch != null || replay != null
  // What the card says, kept while it fades away over a rematch already begun.
  val said = remember(controller) { arrayOfNulls<GameResult>(1) }
  if (outcome != null) {
    val variant = controller.game.variant
    val text = outcome.resultText(variant, naming = if (isElsewhere) seats else null)
    val transcript = GameTranscript(controller.game, seats = seats, result = text)
    said[0] = GameResult(
      text = text, variant = variant, winner = variant.winner(of = outcome),
      share = transcript.link?.let { GameShare(link = it.toString(), subject = transcript.title) })
  }
  val result = said[0] ?: return
  OverWindow(isShown = showsResult && outcome != null, place = place, close = { showsResult = false }) { area ->
    GameOverCard(
      result = result.text, seats = seats, variant = result.variant, winner = result.winner,
      rating = setup.match?.rating?.text ?: "",
      share = result.share,
      // Where the same players can start again: at this device.
      rematch = if (isElsewhere) null else ({ controller.rematch() }),
      // ANDROID: the card is over the whole window, not in the game's page, so it does not leave
      // with the page: it fades away as the menu comes back under it.
      newGame = {
        showsResult = false
        leave()
      },
      close = { showsResult = false },
      area = area,
    )
  }
}

/// What the game-over card says of a finished game.
private class GameResult(val text: String, val variant: Variant, val winner: Side?, val share: GameShare?)

/// Where something is on the screen, in pixels.
private fun LayoutCoordinates.onScreen(): Rect = Rect(positionOnScreen(), size.toSize())

/// `content` over the whole window, the top bar and the tab bar too, fading in and out over a
/// quarter of a second, as the card does on the iPhone (`.animation(.easeInOut(duration: 0.25))`),
/// where the card's dimming ignores the safe area and so covers the bars.
///
/// - `place`: Where on the screen the game is. `content` is handed how far in from the window's
///   edges that is.
/// - `close`: The system's back gesture, which puts `content` away before anything else.
// ANDROID: no Swift original. The game is drawn inside the Play tab, under the top bar and over
// the tab bar, so nothing in it can cover them: this is a window of its own over the app's, as
// large, which dims nothing and animates nothing itself.
@Composable
private fun OverWindow(isShown: Boolean, place: Rect?, close: () -> Unit, content: @Composable (PaddingValues) -> Unit) {
  val shown = remember { MutableTransitionState(false) }
  shown.targetState = isShown
  // There until it has faded away.
  if (!shown.currentState && !shown.targetState) return
  Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)) {
    val window = (LocalView.current.parent as? DialogWindowProvider)?.window
    val isDark = GameColors.isDark()
    DisposableEffect(window, isDark) {
      if (window != null) clear(window, isDark)
      onDispose {}
    }
    var whole by remember { mutableStateOf<Rect?>(null) }
    val area = with(LocalDensity.current) {
      val inner = place
      val outer = whole
      if (inner == null || outer == null) PaddingValues() else PaddingValues.Absolute(
        left = (inner.left - outer.left).coerceAtLeast(0f).toDp(), top = (inner.top - outer.top).coerceAtLeast(0f).toDp(),
        right = (outer.right - inner.right).coerceAtLeast(0f).toDp(), bottom = (outer.bottom - inner.bottom).coerceAtLeast(0f).toDp())
    }
    Box(Modifier.fillMaxSize().onGloballyPositioned { whole = it.onScreen() }) {
      AnimatedVisibility(visibleState = shown, enter = fadeIn(tween(250)), exit = fadeOut(tween(250))) { content(area) }
    }
  }
}

/// A dialog's window with nothing of its own in it: no dimming, no animation, and no colour
/// under the status bar or the gesture bar, whose clock and battery stay as they are over the
/// app's own window.
@Suppress("DEPRECATION")
private fun clear(window: Window, isDark: Boolean) {
  window.setDimAmount(0f)
  window.setWindowAnimations(0)
  window.statusBarColor = android.graphics.Color.TRANSPARENT
  window.navigationBarColor = android.graphics.Color.TRANSPARENT
  window.isStatusBarContrastEnforced = false
  window.isNavigationBarContrastEnforced = false
  val bars = WindowCompat.getInsetsController(window, window.decorView)
  bars.isAppearanceLightStatusBars = !isDark
  bars.isAppearanceLightNavigationBars = !isDark
}

/// The online game, if this is one.
val GameSetup.match: OnlineMatch? get() = (this as? GameSetup.online)?.match

/// The game with someone nearby, if this is one.
val GameSetup.nearbyMatch: NearbyMatch? get() = (this as? GameSetup.nearby)?.match

/// The finished game opened from its link, if this is one.
val GameSetup.replay: GameReplay? get() = (this as? GameSetup.replay)?.replay
