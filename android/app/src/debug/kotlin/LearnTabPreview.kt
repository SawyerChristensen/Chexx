package com.owlorchard.hexchess

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp

// The Learn tab, to look at beside the iPhone's (`ios-learn.png`):
// `tools/preview.sh LearnTabPreviewKt.LearnTabPreview /tmp/learn.png`.

@Composable
private fun Page(shape: WindowShape, content: @Composable () -> Unit) {
  // A preview has no application: the pieces' pictures are read through its own context.
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  HexChessTheme {
    CompositionLocalProvider(LocalWindowShape provides shape) {
      Box(modifier = Modifier.fillMaxSize()) {
        MenuBackground()
        content()
      }
    }
  }
}

/// The column from a page on: the rook's, the first with a board.
@Composable
private fun RulesPages(shape: WindowShape, from: RulesPage) = Page(shape) {
  val bookmark = remember { mutableIntStateOf(0) }
  val request = remember { mutableStateOf<RulesPage?>(from) }
  ScrollReader(readableWidth = 540.0, bookmark = bookmark, request = request)
}

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun LearnTabPreview() = Page(WindowShape(widthDp = 411f, heightDp = 923f)) { LearnTab() }

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun LearnTabDarkPreview() = Page(WindowShape(widthDp = 411f, heightDp = 923f)) { LearnTab() }

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun RulesPagePreview() = RulesPages(WindowShape(widthDp = 411f, heightDp = 923f), from = RulesPage.rook)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun RulesPageDarkPreview() = RulesPages(WindowShape(widthDp = 411f, heightDp = 923f), from = RulesPage.pawn)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun RulesPageDifferencesPreview() = RulesPages(WindowShape(widthDp = 411f, heightDp = 923f), from = RulesPage.differences)

/// The table of contents, as its menu lists it.
@Preview(widthDp = 290, heightDp = 480)
@Composable
fun LearnContentsPreview() = Page(WindowShape(widthDp = 411f, heightDp = 923f)) {
  Box(Modifier.padding(20.dp).background(MenuBackground.raised(dark = isSystemInDarkTheme()))) {
    LearnContentsList(onTurn = {})
  }
}

/// The book: a foldable open like a book, a page each side of its fold.
private val openFoldable = WindowShape(
  widthDp = 840f, heightDp = 900f,
  fold = Fold(isVertical = true, isHalfOpen = false, boundsDp = Rect(420f, 0f, 420f, 900f)),
)

@Preview(widthDp = 840, heightDp = 900)
@Composable
fun LearnBookPreview() = Page(openFoldable) { LearnTab() }

@Preview(widthDp = 840, heightDp = 900, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun LearnBookDarkPreview() = Page(openFoldable) { LearnTab() }

/// A tablet on its side: two facing pages, the rook's and the bishop's.
@Preview(widthDp = 1280, heightDp = 800)
@Composable
fun LearnBookWidePreview() = Page(WindowShape(widthDp = 1280f, heightDp = 800f)) {
  val bookmark = remember { mutableIntStateOf(2) }
  val request = remember { mutableStateOf<RulesPage?>(null) }
  val geometry = BookGeometry(arrangement = BookArrangement.spread, size = CGSize(1280.0, 800.0), readableWidth = 603.0, pictureHeight = 440.0)
  BookReader(geometry = geometry, bookmark = bookmark, request = request)
  TurnButtons(geometry = geometry, bookmark = bookmark.intValue) { request.value = it }
}

/// A phone on its side: one page each side, short.
@Preview(widthDp = 843, heightDp = 411)
@Composable
fun LearnBookShortPreview() = Page(WindowShape(widthDp = 923f, heightDp = 411f)) { LearnTab() }

/// The book opened at a page the contents asked for, far off: the pawn's, with the differences.
@Preview(widthDp = 1280, heightDp = 800)
@Composable
fun LearnBookAskedPreview() = Page(WindowShape(widthDp = 1280f, heightDp = 800f)) {
  val bookmark = remember { mutableIntStateOf(0) }
  val request = remember { mutableStateOf<RulesPage?>(RulesPage.pawn) }
  val geometry = BookGeometry(arrangement = BookArrangement.spread, size = CGSize(1280.0, 800.0), readableWidth = 603.0, pictureHeight = 440.0)
  BookReader(geometry = geometry, bookmark = bookmark, request = request)
  TurnButtons(geometry = geometry, bookmark = bookmark.intValue) { request.value = it }
}

/// A fold off the middle of the book's space, as beside a tab rail, and the book's last pages.
@Preview(widthDp = 760, heightDp = 844)
@Composable
fun LearnBookBesideRailPreview() = Page(openFoldable) {
  val bookmark = remember { mutableIntStateOf(8) }
  val request = remember { mutableStateOf<RulesPage?>(null) }
  val size = CGSize(760.0, 844.0)
  val band = CGRect(x = 340.0, y = 0.0, width = 0.0, height = 844.0)
  val geometry = BookGeometry(arrangement = BookArrangement(size = size, fold = band), size = size, readableWidth = 603.0, pictureHeight = 300.0)
  BookReader(geometry = geometry, bookmark = bookmark, request = request)
  TurnButtons(geometry = geometry, bookmark = bookmark.intValue) { request.value = it }
}

/// A phone on its side, at the rook's page: all of its board in the window at once.
@Preview(widthDp = 843, heightDp = 355)
@Composable
fun RulesPageShortPreview() = RulesPages(WindowShape(widthDp = 923f, heightDp = 411f), from = RulesPage.bishop)
