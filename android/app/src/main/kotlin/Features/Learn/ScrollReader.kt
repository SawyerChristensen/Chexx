package com.owlorchard.hexchess

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.layout.onPlaced
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.positionInParent
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.filterNotNull
import kotlinx.coroutines.flow.first

/// The rules in one column that scrolls, as Apple's Books shows a book in Scroll (in its Themes &
/// Settings). Each page follows the one before under a rule, as the rules always looked.
///
/// Where the window is wide the column is a readable line wide (`readableWidth`), in the middle.
///
/// The reader keeps its place (`bookmark`, the page at the top); the table of contents jumps
/// straight to a page, at once. A page scrolled wholly out of sight starts again
/// (`LocalPageVisit`): scrolled back to, its pieces are where they started.
@Composable
fun ScrollReader(
  /// The widest the column is drawn, a readable line.
  readableWidth: Double,
  /// The first page on screen: where the reader is.
  bookmark: MutableState<Int>,
  /// A page the table of contents asks for; the reader jumps to it and clears it.
  request: MutableState<RulesPage?>,
  modifier: Modifier = Modifier,
) {
  val scroll = rememberScrollState()
  /// How many times each page has left the screen (`LocalPageVisit`).
  val visits = remember { mutableStateMapOf<Int, Int>() }
  /// Where each page is in the column, from its top, and how tall, in pixels.
  val frames = remember { mutableStateMapOf<Int, IntRange>() }
  var viewport by remember { mutableIntStateOf(0) }
  /// The page that was up when the column was made: the book's, turned upright.
  val opened = remember { bookmark.value }

  BoxWithConstraints(modifier = modifier.fillMaxSize().onSizeChanged { viewport = it.height }.softTopEdge()) {
    /// The tallest a board is drawn: what is seen of the column at once, known before anything is
    /// laid out, so that no page moves once it is.
    val tallestPicture = if (constraints.hasBoundedHeight) maxHeight.value - 2.0 * ScrollReader.columnMargin else null
    Column(
      modifier = Modifier.fillMaxSize().verticalScroll(scroll).padding(horizontal = ScrollReader.columnMargin.dp),
      horizontalAlignment = Alignment.CenterHorizontally,
    ) {
      Spacer(modifier = Modifier.height(ScrollReader.columnMargin.dp))
      for (page in RulesPage.entries) {
        key(page) {
          CompositionLocalProvider(
            LocalPageVisit provides (visits[page.rawValue] ?: 0),
            LocalColumnPictureHeight provides tallestPicture,
          ) {
            RulesPageView(
              page = page, isPaged = false,
              modifier = Modifier
                .widthIn(max = readableWidth.dp)
                .fillMaxWidth()
                .onPlaced { placed ->
                  val top = placed.positionInParent().y.toInt()
                  val frame = top until top + placed.size.height
                  if (frames[page.rawValue] != frame) frames[page.rawValue] = frame
                },
            )
          }
        }
      }
      Spacer(modifier = Modifier.height(ScrollReader.columnMargin.dp))
    }
  }

  // Which pages are in sight, and the one at the top, as the column scrolls and is laid out.
  LaunchedEffect(scroll) {
    var seen = emptySet<Int>()
    snapshotFlow { ScrollReader.inSight(frames.toMap(), from = scroll.value, height = viewport) }.collect { now ->
      // Out of sight: its board starts again.
      for (page in seen - now) visits[page] = (visits[page] ?: 0) + 1
      seen = now
      now.minOrNull()?.let { if (bookmark.value != it) bookmark.value = it }
    }
  }
  // From a window made again, or a book turned upright, the page that was up.
  LaunchedEffect(Unit) {
    val page = opened
    if (page > 0 && scroll.value == 0) {
      val frame = snapshotFlow { frames[page] }.filterNotNull().first()
      scroll.scrollTo(frame.first)
    }
  }
  LaunchedEffect(request.value) {
    val asked = request.value ?: return@LaunchedEffect
    // At once, not scrolled to: a column rushing past at speed was too much to watch
    // (Sawyer, December 2026). Once the page has been laid out, if it has not been yet.
    val top = if (asked == RulesPage.introduction) 0 else snapshotFlow { frames[asked.rawValue] }.filterNotNull().first().first
    scroll.scrollTo(top)
    request.value = null
  }
}

object ScrollReader {
  /// Between the column and the space's edges (`BookGeometry.columnMargin`).
  const val columnMargin = 16.0

  /// The pages seen in a window `height` tall scrolled `from` the column's top. Seen while any of
  /// it is: under a hundredth, it has gone.
  fun inSight(frames: Map<Int, IntRange>, from: Int, height: Int): Set<Int> {
    if (height <= 0) return emptySet()
    return frames.filter { (_, frame) ->
      val tall = frame.last - frame.first + 1
      val shown = minOf(frame.last + 1, from + height) - maxOf(frame.first, from)
      tall > 0 && shown >= tall * 0.01
    }.keys
  }
}

/// A page that scrolls under the tabs' bare top bar (`HomeTopBar`): what scrolls up under the bar
/// fades into the page over a few points, rather than being cut off at a line.
private fun Modifier.softTopEdge(): Modifier = composed {
  // The page's own colour over the edge (`MenuBackground`), which costs no layer of its own.
  val page = MaterialTheme.colorScheme.background
  drawWithContent {
    drawContent()
    val fade = 14.dp.toPx()
    drawRect(
      brush = Brush.verticalGradient(0f to page, 1f to page.copy(alpha = 0f), startY = 0f, endY = fade),
      size = size.copy(height = fade),
    )
  }
}
