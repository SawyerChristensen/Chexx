package com.owlorchard.hexchess

import kotlin.math.max
import kotlin.math.min

/// How the Learn tab lays out the rules (`RulesPage`): as Apple's Books lays out a book, a page at
/// a time, turned like a book's.
///
/// - On a phone, a foldable closed or a tablet held upright, one page; and since the space stands
///   upright, the pages scroll in one column instead (`BookGeometry.scrolls`).
/// - Where the space is wide (a tablet on its side, a phone on its side), two facing pages.
/// - On a foldable open like a book, half way or flat, two facing pages, one each side of the
///   fold, and nothing on it: the same pages in the same places however far it is open
///   (`fold(shape:origin:size:)`). Held like a laptop, one page, across the fold, as when it lies
///   flat that way.
sealed interface BookArrangement {
  /// One page at a time.
  data object page : BookArrangement

  /// Two facing pages.
  data object spread : BookArrangement

  /// Two facing pages, either side of the fold: the band to keep clear, in the tab's space.
  data class folded(val band: CGRect) : BookArrangement

  /// How many pages a screen shows.
  val pagesPerScreen: Int
    get() = when (this) {
      page -> 1
      spread, is folded -> 2
    }

  companion object {
    /// The narrowest each of two facing pages can be.
    const val narrowestFacingPage: Double = 330.0

    /// The arrangement for a space of `size`, given the band where its screen folds, if it does
    /// (`fold(shape:origin:size:)`).
    operator fun invoke(size: CGSize, fold: CGRect?): BookArrangement {
      val band = fold
      return if (band != null && MenuFold.of(band = band, `in` = size)?.isVertical == true) {
        folded(band = band)
      } else if (
        size.width > size.height &&
        size.width >= 2 * (narrowestFacingPage + BookGeometry.margin) + BookGeometry.gutter
      ) {
        spread
      } else {
        page
      }
    }

    /// The band where the window folds, in the coordinates of a space of `size` whose top left
    /// corner is at `origin` in the window (dp), whether the device is partly open or flat: lying
    /// flat, a foldable still has its hinge there, and the pages keep their places as it opens
    /// and closes. `MenuFold.band` asks only while it is partly open, as the Play tab parts only
    /// then.
    fun fold(shape: WindowShape, origin: CGPoint, size: CGSize): CGRect? {
      val fold = shape.fold?.boundsDp ?: return null
      val band = CGRect(
        x = fold.left - origin.x, y = fold.top - origin.y,
        width = (fold.right - fold.left).toDouble(), height = (fold.bottom - fold.top).toDouble(),
      )
      // A fold with no hinge to see has no width, and still crosses the space.
      val crosses = band.maxX >= 0 && band.minX <= size.width && band.maxY >= 0 && band.minY <= size.height
      return if (crosses) band else null
    }
  }
}

/// Where each page of the rules goes, for an arrangement and a space.
///
/// The book (`bookFrame`) is one page, or two facing pages that mirror each other about the spine
/// between them: the middle of the space, or the fold. A page's text sits in its half, clear of the
/// spine and the space's edges, no wider than a readable line. Slid sideways a screen at a time,
/// the screens lie in a row, each as wide as the space, from its top leading corner: screen *n*
/// holds page *n*, or pages 2*n* and 2*n* + 1 facing each other.
data class BookGeometry(
  val arrangement: BookArrangement,
  /// The Learn tab's space, under its top bar.
  val size: CGSize,
  /// The widest a page's text is drawn: a readable line at the reader's text size.
  val readableWidth: Double,
  /// How tall each piece's diagram is drawn on its page, the same on all six, so that they match
  /// from page to page (`pictureHeight(belowText:)`); nil until the pages are measured.
  val pictureHeight: Double? = null,
) {
  /// The height for the pieces' diagrams, given how tall the longest of the pieces' pages is
  /// without its diagram, its number included: what that leaves of a page, no taller than a page
  /// is wide (a diagram is about as wide as it is tall). Nil if nothing is measured yet.
  fun pictureHeight(belowText: Double): Double? {
    val tallest = belowText
    if (tallest <= 0) return null
    val column = column(onLeaf = 0)
    // A point to spare, so that the longest text still fits beside its diagram once laid out.
    return min(max(column.height - tallest - 1, 0.0), column.width)
  }

  /// Whether the space has a size yet.
  val isLaidOut: Boolean get() = size.width > 0 && size.height > 0

  /// Whether the pages scroll in one column (`ScrollReader`) rather than turn: where the space
  /// stands upright with room for one page, as Books, set to Scroll, shows a book on a phone.
  // ANDROID: and where the space is too short for a page to hold a piece's text and its board, a
  // phone on its side, which an iPhone never is.
  val scrolls: Boolean
    get() = (arrangement == BookArrangement.page && size.height > size.width) || size.height < shortestPage

  /// Where two facing pages meet, across the space, and how wide the strip down it that has
  /// nothing on it is: the middle where the screen does not fold, the fold where it does. Nil for
  /// a page alone.
  val spine: Spine?
    get() = when (arrangement) {
      BookArrangement.page -> null
      BookArrangement.spread -> Spine(x = size.width / 2, clear = gutter)
      is BookArrangement.folded -> Spine(x = arrangement.band.midX, clear = arrangement.band.width + 2 * foldMargin)
    }

  data class Spine(val x: Double, val clear: Double)

  /// The book in the space: all of it for a page alone; for facing pages, as far either side of
  /// the spine as the nearer edge allows, so that the two are alike.
  val bookFrame: CGRect
    get() {
      val spine = spine ?: return CGRect(origin = CGPoint.zero, size = size)
      val half = max(min(spine.x, size.width - spine.x), 0.0)
      return CGRect(x = spine.x - half, y = 0.0, width = 2 * half, height = size.height)
    }

  /// One page of the book: the leaf that turns.
  val leafSize: CGSize
    get() = CGSize(width = bookFrame.width / arrangement.pagesPerScreen, height = size.height)

  /// Where the text goes on the leaf at `position` on a screen (0 for the first, 1 for the page
  /// facing it), from the leaf's top leading corner: clear of the space's edge and the spine, as
  /// wide as a readable line at most, in the middle of what is left.
  fun column(onLeaf: Int): CGRect {
    val position = onLeaf
    val leaf = leafSize
    var leading = margin
    var trailing = margin
    spine?.let { spine ->
      if (position == 0) trailing = spine.clear / 2 else leading = spine.clear / 2
    }
    val room = max(leaf.width - leading - trailing, 0.0)
    val width = min(room, readableWidth)
    val height = max(leaf.height - topMargin - bottomMargin, 0.0)
    return CGRect(x = leading + (room - width) / 2, y = topMargin, width = width, height = height)
  }

  /// The text of the pages on one screen, in the space: one, or two facing.
  val slots: List<CGRect>
    get() = (0 until arrangement.pagesPerScreen).map { position ->
      column(onLeaf = position).offsetBy(dx = bookFrame.minX + position * leafSize.width, dy = 0.0)
    }

  /// The screen that shows page `index`.
  fun screen(of: Int): Int = of / arrangement.pagesPerScreen

  /// The first page that screen `screen` shows.
  fun firstPage(on: Int): Int = on * arrangement.pagesPerScreen

  /// The first page of the screen `count` screens on from the one that shows page `index`, or
  /// back if `count` is negative; nil past either end of the book.
  fun firstPage(turning: Int, from: Int): Int? {
    val count = turning
    val screen = screen(of = from) + count
    if (count == 0 || screen < 0 || screen >= screens(`for` = RulesPage.allCases.size)) return null
    return firstPage(on = screen)
  }

  /// How many screens hold `pageCount` pages.
  fun screens(`for`: Int): Int {
    val perScreen = arrangement.pagesPerScreen
    return (`for` + perScreen - 1) / perScreen
  }

  /// How far along the row screen `screen` starts.
  fun offset(of: Int): Double = of * size.width

  /// Page `index`'s frame in the row of screens.
  fun frame(ofPage: Int): CGRect {
    val slots = slots
    return slots[ofPage % slots.size].offsetBy(dx = offset(of = screen(of = ofPage)), dy = 0.0)
  }

  companion object {
    /// Between a page's text and the space's leading or trailing edge.
    const val margin: Double = 24.0

    /// Down the spine of two facing pages where the screen does not fold: half on each page.
    const val gutter: Double = 48.0

    /// Between a page's text and the fold's band, which brings margins of its own.
    // ANDROID: a fold here brings none, and is often no wider than a line; the same margin as at
    // the space's edges, so that the facing pages are set alike.
    const val foldMargin: Double = 24.0

    /// Above and below a page's text.
    const val topMargin: Double = 8.0
    const val bottomMargin: Double = 4.0

    /// The shortest space whose pages turn: under it a window is a phone on its side
    /// (`WindowClass.ofHeight`, less the top bar).
    const val shortestPage: Double = 424.0

    /// Between the column and the space's edges, where the pages scroll.
    const val columnMargin: Double = 16.0
  }
}
