package com.owlorchard.hexchess

import android.util.Log
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.WifiOff
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.ModalBottomSheetProperties
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.RectangleShape
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.layout.boundsInWindow
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/// The best-rated players, best first: the top three on a podium, everyone else in one card below
/// it. The player's own place says so, and while it is out of sight it stays pinned along the
/// bottom, where a tap scrolls to it.
///
// ANDROID: the iPhone's full-screen cover is the system's sheet here, as tall and as wide as the
// window, with no handle and nothing to drag: it comes up from the bottom over the whole screen,
// as the cover does. This puts it up itself: whoever shows the leaderboard composes it while it
// is wanted and takes it away at `dismiss` (the Swift's `@Environment(\.dismiss)`), called once
// the page has gone, by its close button or the system's back. The lobby is `LocalOnlineLobby`.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LeaderboardView(dismiss: () -> Unit, modifier: Modifier = Modifier) {
  val lobby = LocalOnlineLobby.current
  val dark = isSystemInDarkTheme()
  var board by remember { mutableStateOf<LeaderboardBoard>(LeaderboardBoard.loading) }
  /// Whether the player's own place, on the podium or in the list, is in sight.
  val ownPlaceIsVisible = remember { mutableStateOf(true) }
  var attempt by remember { mutableIntStateOf(0) }

  LaunchedEffect(attempt) {
    if (board == LeaderboardBoard.failed) board = LeaderboardBoard.loading
    board = try {
      LeaderboardBoard.loaded(lobby.leaderboard())
    } catch (error: CancellationException) {
      throw error
    } catch (error: Exception) {
      Log.w("LeaderboardView", "Error loading leaderboard: ${error.message}")
      LeaderboardBoard.failed
    }
  }
  val sheet = rememberModalBottomSheetState(skipPartiallyExpanded = true)
  val scope = rememberCoroutineScope()
  ModalBottomSheet(
    onDismissRequest = dismiss,
    modifier = modifier,
    sheetState = sheet,
    sheetMaxWidth = Dp.Unspecified,
    sheetGesturesEnabled = false,
    shape = RectangleShape,
    containerColor = MenuBackground.color(dark = dark),
    tonalElevation = 0.dp,
    dragHandle = null,
    // The page keeps clear of the system's bars itself, so that its list runs on under the one
    // along the bottom.
    contentWindowInsets = { WindowInsets(0, 0, 0, 0) },
    properties = ModalBottomSheetProperties(isAppearanceLightStatusBars = !dark, isAppearanceLightNavigationBars = !dark),
  ) {
    LeaderboardPage(
      board = board, playerID = lobby.playerID, ownPlaceIsVisible = ownPlaceIsVisible,
      // The page slides away, and is then taken down.
      dismiss = { scope.launch { sheet.hide() }.invokeOnCompletion { dismiss() } },
    ) {
      attempt += 1
    }
  }
}

object LeaderboardView {
  /// The leaderboard's symbol, on the main menu's button.
  const val symbol = "trophy.fill"

  /// The widest the podium and the list get, on a tablet.
  const val width: Double = 560.0
}

/// The page itself, showing `board`: what `LeaderboardView`'s sheet holds, and a preview draws
/// alone. `tryAgain` asks again, after a board that could not be loaded.
@Composable
internal fun LeaderboardPage(
  board: LeaderboardBoard, playerID: String?, ownPlaceIsVisible: MutableState<Boolean>, dismiss: () -> Unit,
  modifier: Modifier = Modifier, tryAgain: () -> Unit,
) {
  val dark = isSystemInDarkTheme()
  // The title and the standings: across the window, or where it is held open like a book, on
  // the page after the fold, leaving the one before it empty rather than running across the fold.
  val window = LocalWindowShape.current
  val before = if (window.foldSplitsSideBySide) window.foldBand?.right?.dp ?: 0.dp else 0.dp
  Column(
    modifier
      .fillMaxSize()
      .background(MenuBackground.color(dark = dark))
      .windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))
      .padding(start = before),
  ) {
    Header(dismiss)
    Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
      when (val shown = board) {
        // The shape of the board, greyed out, until the real one arrives.
        LeaderboardBoard.loading ->
          Standings(LeaderboardPlaceholders, playerID = null, ownPlaceIsVisible = ownPlaceIsVisible, isPlaceholder = true)
        LeaderboardBoard.failed ->
          Message(L("Couldn't load the leaderboard."), symbol = "wifi.exclamationmark") {
            MenuButton(
              L("Try again"), modifier = Modifier.width(220.dp),
              size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined, action = tryAgain,
            )
          }
        is LeaderboardBoard.loaded ->
          if (shown.entries.isEmpty()) {
            Message(L("No one is on the leaderboard yet."), symbol = LeaderboardView.symbol) {}
          } else {
            Standings(shown.entries, playerID = playerID, ownPlaceIsVisible = ownPlaceIsVisible)
          }
      }
    }
  }
}

internal sealed class LeaderboardBoard {
  data object loading : LeaderboardBoard()
  data class loaded(val entries: List<LeaderboardEntry>) : LeaderboardBoard()
  data object failed : LeaderboardBoard()
}

// MARK: - Header

/// The title where every tab's bar has its own, and the close button where the settings are: a
/// row as tall as the iPhone's bar.
@Composable
private fun Header(dismiss: () -> Unit) {
  Box(Modifier.fillMaxWidth().height(57.dp).padding(horizontal = 16.dp)) {
    // `TopBarTitle`.
    ProfileText(
      L("Leaderboard"), Font.system(26.0, Font.Weight.semibold, Font.Design.serif),
      modifier = Modifier.align(Alignment.TopStart).padding(top = 6.dp, end = 60.dp), lineLimit = 1, minimumScaleFactor = 0.6,
    )
    CloseButton(dismiss, Modifier.align(Alignment.TopEnd))
  }
}

/// The iPhone's close button, which its bar draws round in glass: a cross in the accent on a
/// circle that stands off the page, the raised colour inside a hairline, on a soft shadow.
@Composable
private fun CloseButton(action: () -> Unit, modifier: Modifier = Modifier) {
  val dark = isSystemInDarkTheme()
  val accent = LocalAppTheme.current.accent
  val label = L("Close")
  Box(
    modifier
      .size(44.dp)
      .shadow(color = Color.Black.opacity(if (dark) 0.24 else 0.08), radius = 8.0, y = 2.0)
      .clip(CircleShape)
      .background(MenuBackground.raised(dark = dark))
      .border(Dp.Hairline, SystemColors.separator(dark), CircleShape)
      .clickable(role = Role.Button, onClick = action)
      .semantics { contentDescription = label }
      .testTag(A11y.Leaderboard.close),
    contentAlignment = Alignment.Center,
  ) {
    InkedSymbol("xmark", reach = 14.0, color = accent)
  }
}

// MARK: - Content

@Composable
private fun Standings(
  entries: List<LeaderboardEntry>, playerID: String?, ownPlaceIsVisible: MutableState<Boolean>, isPlaceholder: Boolean = false,
) {
  val ownRank = entries.indexOfFirst { it.id == playerID }.takeIf { playerID != null && it >= 0 }?.let { it + 1 }
  val ownRow = remember { BringIntoViewRequester() }
  val scroll = rememberScrollState()
  val scope = rememberCoroutineScope()
  val page = MenuBackground.color(dark = isSystemInDarkTheme())
  /// The system's bar along the bottom, which the list runs on under.
  val underBar = WindowInsets.safeDrawing.asPaddingValues().calculateBottomPadding()
  Box(Modifier.fillMaxSize().then(if (isPlaceholder) Modifier.clearAndSetSemantics {} else Modifier)) {
    Column(
      Modifier.fillMaxSize().verticalScroll(scroll, enabled = !isPlaceholder),
      horizontalAlignment = Alignment.CenterHorizontally,
    ) {
      Column(
        Modifier.widthIn(max = LeaderboardView.width.dp).padding(start = 16.dp, end = 16.dp, top = 16.dp, bottom = 24.dp),
        verticalArrangement = Arrangement.spacedBy(28.dp),
      ) {
        LeaderboardPodium(
          entries = entries.take(3), playerID = playerID, ownPlaceIsVisible = ownPlaceIsVisible, isPlaceholder = isPlaceholder,
        )
        if (entries.size > 3) {
          LeaderboardList(
            entries = entries, playerID = playerID, ownPlaceIsVisible = ownPlaceIsVisible, ownRow = ownRow,
            isPlaceholder = isPlaceholder,
          )
        }
      }
      // Room for the pinned place, so the last rows can be scrolled clear of it.
      Spacer(Modifier.height(underBar + if (ownRank != null && ownRank > 3) 60.dp else 0.dp))
    }
    // What scrolls up under the title fades out rather than stopping at a line.
    Box(Modifier.fillMaxWidth().height(16.dp).background(Brush.verticalGradient(listOf(page, page.opacity(0.0)))))
    // The player's own row, over the bottom of the list, which fades out under it rather than
    // stopping at a line.
    AnimatedVisibility(
      visible = ownRank != null && !ownPlaceIsVisible.value,
      modifier = Modifier.align(Alignment.BottomCenter),
      enter = slideInVertically(tween(250)) { it } + fadeIn(tween(250)),
      exit = slideOutVertically(tween(250)) { it } + fadeOut(tween(250)),
    ) {
      val rank = ownRank ?: return@AnimatedVisibility
      Box(
        Modifier
          .fillMaxWidth()
          .background(Brush.verticalGradient(0f to page.opacity(0.0), 0.45f to page))
          .padding(start = 16.dp, end = 16.dp, top = 20.dp, bottom = 8.dp + underBar),
        contentAlignment = Alignment.Center,
      ) {
        PinnedOwnPlace(rank = rank, entry = entries[rank - 1]) { scope.launch { ownRow.bringIntoView() } }
      }
    }
  }
}

/// The player's own row, in the menu's outlined button shape.
@Composable
private fun PinnedOwnPlace(rank: Int, entry: LeaderboardEntry, action: () -> Unit) {
  val dark = isSystemInDarkTheme()
  val page = MenuBackground.color(dark = dark)
  val accent = LocalAppTheme.current.accent
  val shape = HexagonEdgeRectangleShape()
  Box(
    Modifier
      .widthIn(max = LeaderboardView.width.dp)
      // Fainter than it was (Sawyer, December 2026: button shadows were too dark).
      .shadow(color = Color.Black.opacity(if (dark) 0.24 else 0.06), radius = 8.0, y = 2.0)
      .clip(shape)
      .drawBehind {
        drawOutline(shape.createOutline(size, layoutDirection, this), page)
        // Two points wide and wholly inside the shape: drawn a point in.
        val inset = 1.dp.toPx()
        translate(left = inset, top = inset) {
          val inner = Size(size.width - 2 * inset, size.height - 2 * inset)
          drawOutline(shape.createOutline(inner, layoutDirection, this), accent, style = Stroke(width = 2.dp.toPx()))
        }
      }
      .clickable(role = Role.Button, onClick = action)
      .testTag(A11y.Leaderboard.ownPlace)
      // Clear of the pointed ends.
      .padding(horizontal = 10.dp),
  ) {
    LeaderboardRow(rank = rank, entry = entry, isYou = true)
  }
}

@Composable
private fun Message(text: String, symbol: String, action: @Composable () -> Unit) {
  val dark = isSystemInDarkTheme()
  val accent = LocalAppTheme.current.accent
  Column(
    Modifier.padding(32.dp).padding(bottom = 60.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
    verticalArrangement = Arrangement.spacedBy(20.dp),
  ) {
    if (symbol == "wifi.exclamationmark") {
      // SF's is the fan of a signal beside an exclamation mark; Material's is the fan struck out.
      Icon(Icons.Rounded.WifiOff, contentDescription = null, modifier = Modifier.size(52.dp), tint = accent)
    } else {
      Symbol(symbol, size = 44.0, color = accent, weight = Font.Weight.medium)
    }
    ProfileText(text, Font.title3, design = Font.Design.serif, color = SystemColors.secondaryLabel(dark), alignment = TextAlign.Center)
    action()
  }
}

/// Stand-ins, drawn greyed out while the real board loads: the Swift's
/// `LeaderboardEntry.placeholders`.
val LeaderboardPlaceholders: List<LeaderboardEntry> = (0 until 12).map { index ->
  LeaderboardEntry(id = "placeholder$index", name = "W".repeat(5 + index * 7 % 6), country = "", elo = 1000, photo = null)
}

/// Keeps `isVisible`, when given, saying whether most of this view is inside the scroll view
/// that holds it.
fun Modifier.tracksVisibility(isVisible: MutableState<Boolean>?): Modifier {
  isVisible ?: return this
  return onGloballyPositioned { place ->
    // What of it is in sight, the scroll view's edge having cut the rest off.
    val shown = place.boundsInWindow()
    val visible = place.size.height == 0 || shown.height >= place.size.height / 2f
    if (isVisible.value != visible) isVisible.value = visible
  }
}
