package com.owlorchard.hexchess

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PageSize
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlinx.coroutines.launch

/// The rules where the window is wide: one page, or two facing pages, slid sideways a page at a
/// time by a swipe or a tap towards either side (the arrows at the foot of the pages are
/// `TurnButtons`'), so that two pages on screen move on to show the second and the next. A screen
/// at a time, a swipe sideways had to carry the reader past a whole page they had not read. In a
/// window taller than it is wide, the pages scroll instead (`ScrollReader`).
///
/// ANDROID: the Mac's reader, for every window whose pages turn. On an iPad and an iPhone Duo a
/// leaf curls over (`CurlReader`), which nothing on Android does: a slide is the platform's own.
///
/// Each page is a leaf of the pager's row, and the system slides the row a leaf at a time however
/// hard the swipe, with its own feel for a flick.
///
/// The reader keeps its place (`bookmark`, the first page on screen) as the window is resized: the
/// same pages move to their new places, and the screen that shows the bookmark comes up.
@Composable
fun BookReader(
  geometry: BookGeometry,
  /// The first page on screen: where the reader is, kept once the pages come to rest. While they
  /// slide to a page the reader turned to, that page.
  bookmark: MutableState<Int>,
  /// A page the table of contents asks for; the reader turns to it and clears it.
  request: MutableState<RulesPage?>,
  modifier: Modifier = Modifier,
) {
  val pages = RulesPage.allCases
  val scope = rememberCoroutineScope()
  val pager = rememberPagerState(initialPage = geometry.shownFirst(bookmark.value)) { pages.size }
  /// How many times each page has left the screen (`LocalPageVisit`).
  val visits = remember { mutableStateMapOf<Int, Int>() }
  /// In Arabic and Hebrew the book opens from the right, and its pages turn the other way: the
  /// pager's row runs that way by itself.
  val isRightToLeft = LocalLayoutDirection.current == LayoutDirection.Rtl
  val leaf = geometry.leafSize
  val book = geometry.bookFrame

  /// Brings page `index` up first on screen, or near the end the book's last pages.
  fun show(index: Int, animated: Boolean) {
    bookmark.value = index
    val first = geometry.shownFirst(index)
    scope.launch {
      if (animated) pager.animateScrollToPage(first, animationSpec = Animation.smooth.spec()) else pager.scrollToPage(first)
    }
  }

  /// Slides `count` pages on, or back if negative; ignored at either end of the book.
  fun turn(count: Int) {
    val page = geometry.firstPage(sliding = count, from = bookmark.value) ?: return
    show(page, animated = true)
  }

  Box(
    modifier = modifier.fillMaxSize().pointerInput(geometry, isRightToLeft) {
      // A tap in the side of the window towards which the reader wants to go: the leading part
      // goes back, the trailing part on, and the middle does nothing. A board takes its own.
      detectTapGestures { location ->
        if (size.width <= 0) return@detectTapGestures
        // The tap's place is measured from the left whatever the language.
        val fromLeft = location.x / size.width
        val across = if (isRightToLeft) 1 - fromLeft else fromLeft
        if (across < 0.4) turn(-1) else if (across > 0.6) turn(1)
      }
    },
  ) {
    // Only the book is seen: where a fold is not in the middle of the space, the book is the
    // narrower, and the leaf after its second page stays out of sight.
    HorizontalPager(
      state = pager,
      pageSize = PageSize.Fixed(leaf.width.dp),
      // Every page stays built, its board as the reader left it until it is out of sight.
      beyondViewportPageCount = pages.size,
      verticalAlignment = Alignment.Top,
      key = { it },
      modifier = Modifier.offset(x = book.minX.dp).requiredWidth(book.width.dp).fillMaxHeight(),
    ) { index ->
      Leaf(page = pages[index], geometry = geometry, visit = visits[index] ?: 0)
    }
  }

  // From one page to two and back, or a window resized: the page that was up.
  LaunchedEffect(geometry) {
    pager.scrollToPage(geometry.shownFirst(bookmark.value))
  }
  LaunchedEffect(request.value) {
    val asked = request.value ?: return@LaunchedEffect
    request.value = null
    // A page a turn away slides on, as the arrows turn it; one further off comes up at once, as
    // the column jumps: pages rushing past unread were too much to watch (Sawyer, December 2026).
    val isNear = abs(asked.rawValue - bookmark.value) <= geometry.arrangement.pagesPerScreen
    show(asked.rawValue, animated = isNear)
  }
  LaunchedEffect(pager, geometry) {
    var seen: List<Int>? = null
    snapshotFlow { geometry.pages(seenAt = pager.offset(geometry)) }.collect { now ->
      // A page wholly out of sight starts again: slid back to, its pieces are where they started.
      for (page in seen.orEmpty()) if (page !in now) visits[page] = (visits[page] ?: 0) + 1
      seen = now
    }
  }
  LaunchedEffect(pager, geometry) {
    snapshotFlow { pager.isScrollInProgress }.collect { isSliding ->
      // Once the reader stops sliding: the first page now on screen. At the end of the book,
      // where a bookmark on the last page shows it second, the bookmark stays, so that going from
      // two pages to one and back returns to the same page.
      if (!isSliding) {
        val first = geometry.firstPage(at = pager.offset(geometry))
        if (geometry.shownFirst(bookmark.value) != first) bookmark.value = first
      }
    }
  }
}

/// Page `page` on its leaf, its text where it goes on a leaf at its place on a screen: the whole
/// leaf is the pager's page, so that the row comes to rest with a leaf's edge, not the text's, at
/// the edge of the book.
@Composable
private fun Leaf(page: RulesPage, geometry: BookGeometry, visit: Int) {
  val column = geometry.column(onLeaf = page.rawValue % geometry.arrangement.pagesPerScreen)
  val leaf = geometry.leafSize
  Box(modifier = Modifier.size(width = leaf.width.dp, height = leaf.height.dp)) {
    CompositionLocalProvider(LocalPageVisit provides visit, LocalBookPictureHeight provides geometry.pictureHeight) {
      RulesPageView(
        page = page, isPaged = true,
        modifier = Modifier.offset(x = column.minX.dp, y = column.minY.dp).size(width = column.width.dp, height = column.height.dp),
      )
    }
  }
}

/// How far the row of leaves is slid: a scroll view's `contentOffset.x`. Counted in the pager's own
/// leaves, which may for a frame be those of the geometry before, and given in this geometry's.
private fun PagerState.offset(geometry: BookGeometry): Double {
  val leaf = layoutInfo.pageSize
  val first = layoutInfo.visiblePagesInfo.firstOrNull()
  val leaves = if (leaf > 0 && first != null) first.index - first.offset.toDouble() / leaf else currentPage.toDouble()
  return leaves * geometry.leafSize.width
}

// The pages in a row of leaves, each a page wide, which the reader slides a leaf at a time, whether
// one page is on screen or two. Facing pages have the same margins either side of the spine
// (`BookGeometry.gutter` is twice `margin`), so a page looks the same on either side.

/// The last page that can be first on screen: the one that brings the book's last page to the end
/// of the screen.
val BookGeometry.lastFirstPage: Int
  get() = max(RulesPage.allCases.size - arrangement.pagesPerScreen, 0)

/// The page first on screen where page `index` is asked for: itself, or no further than
/// `lastFirstPage`.
fun BookGeometry.shownFirst(index: Int): Int = min(max(index, 0), lastFirstPage)

/// How far the row is slid to show page `index` first, or no further than `lastFirstPage`.
fun BookGeometry.offset(ofFirstPage: Int): Double = shownFirst(ofFirstPage) * leafSize.width

/// The pages any part of which is on screen with the row slid to `offset`.
// ANDROID: counted along the row of leaves and across the book, which are `frame(ofPage:)`'s
// screens and the space except where a fold stands off the middle (beside the tab rail).
fun BookGeometry.pages(seenAt: Double): List<Int> {
  val offset = seenAt
  val perScreen = arrangement.pagesPerScreen
  return RulesPage.allCases.indices.filter { index ->
    val page = column(onLeaf = index % perScreen).offsetBy(dx = index * leafSize.width, dy = 0.0)
    page.maxX > offset + 1 && page.minX < offset + bookFrame.width - 1
  }
}

/// The first page on screen with the row slid to `offset`.
fun BookGeometry.firstPage(at: Double): Int {
  if (leafSize.width <= 0) return 0
  return min(max((at / leafSize.width).roundToInt(), 0), lastFirstPage)
}

/// The first page on screen `count` pages on from where the reader is, page `index` first, or back
/// if `count` is negative; nil past either end of the book.
fun BookGeometry.firstPage(sliding: Int, from: Int): Int? {
  val count = sliding
  val page = shownFirst(from) + count
  if (count == 0 || page < 0 || page > lastFirstPage) return null
  return page
}
