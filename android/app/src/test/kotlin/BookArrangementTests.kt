package com.owlorchard.hexchess

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// How the Learn tab lays out the rules: one page, two facing pages where there is room, and on a
/// foldable open like a book a page each side of the fold (`BookArrangement`, `BookGeometry`).
class BookArrangementTests {
  // The iPhone Duo's inner display less its bars, held like a book and like a laptop.
  private val book = CGSize(width = 866.0, height = 610.0)
  private val laptop = CGSize(width = 669.0, height = 756.0)
  private val readable = 540.0
  private val close = 0.001

  @Test fun anUprightSpaceShowsOnePage() {
    assertEquals(BookArrangement.page, BookArrangement(size = CGSize(402.0, 700.0), fold = null))
    assertEquals(BookArrangement.page, BookArrangement(size = CGSize(834.0, 1100.0), fold = null))
    assertEquals(BookArrangement.page, BookArrangement(size = CGSize(420.0, 700.0), fold = null))
    // Wide, but not wide enough for two pages of any width.
    assertEquals(BookArrangement.page, BookArrangement(size = CGSize(740.0, 700.0), fold = null))
  }

  @Test fun aWideSpaceShowsTwoFacingPages() {
    assertEquals(BookArrangement.spread, BookArrangement(size = CGSize(1194.0, 740.0), fold = null))
    assertEquals(BookArrangement.spread, BookArrangement(size = book, fold = null))
    // A phone on its side, as Books shows a book there.
    assertEquals(BookArrangement.spread, BookArrangement(size = CGSize(874.0, 330.0), fold = null))
  }

  @Test fun onlyAnUprightPageScrolls() {
    fun geometry(size: CGSize) = BookGeometry(arrangement = BookArrangement(size = size, fold = null), size = size, readableWidth = readable)
    assertTrue(geometry(CGSize(402.0, 700.0)).scrolls)
    assertTrue(!geometry(CGSize(740.0, 700.0)).scrolls)
    assertTrue(!geometry(book).scrolls)
    // A phone on its side: too short for a page to hold a board.
    assertTrue(geometry(CGSize(874.0, 330.0)).scrolls)
  }

  @Test fun facingPagesMirrorEachOtherNoWiderThanALine() {
    val size = CGSize(width = 1366.0, height = 940.0)
    val geometry = BookGeometry(arrangement = BookArrangement.spread, size = size, readableWidth = readable)
    val slots = geometry.slots
    assertEquals(CGRect(origin = CGPoint.zero, size = size), geometry.bookFrame)
    assertEquals(2, slots.size)
    assertEquals(readable, slots[0].width, close)
    assertEquals(readable, slots[1].width, close)
    assertTrue(slots[1].minX - slots[0].maxX >= BookGeometry.gutter)
    // Each page's text in the middle of its half, the two alike about the spine.
    assertEquals(size.width / 4, slots[0].midX, close)
    assertEquals(size.width * 3 / 4, slots[1].midX, close)
  }

  @Test fun aFoldDownTheMiddleShowsAPageEachSideAndNothingOnIt() {
    // A hinge that hides a strip of the window, and a fold with no width at all.
    for (band in listOf(CGRect(x = 455.0, y = -60.0, width = 40.0, height = 730.0), CGRect(x = 475.0, y = -60.0, width = 0.0, height = 730.0))) {
      val arrangement = BookArrangement(size = book, fold = band)
      assertEquals(BookArrangement.folded(band = band), arrangement)

      val geometry = BookGeometry(arrangement = arrangement, size = book, readableWidth = readable)
      val slots = geometry.slots
      assertEquals(2, slots.size)
      assertTrue("the left page is on the fold", slots[0].maxX <= band.minX - BookGeometry.foldMargin + close)
      assertTrue("the right page is on the fold", slots[1].minX >= band.maxX + BookGeometry.foldMargin - close)
      assertTrue(slots[0].minX >= 0)
      assertTrue(slots[1].maxX <= book.width)
      // The book is as wide either side of the fold, so the two pages are alike.
      assertEquals(band.midX, geometry.bookFrame.midX, close)
      assertEquals(slots[0].width, slots[1].width, close)
      assertEquals(band.midX - slots[0].maxX, slots[1].minX - band.midX, close)
      // The next pair of pages lies a screen further on, in the same places.
      assertEquals(slots[1].offsetBy(dx = book.width, dy = 0.0), geometry.frame(ofPage = 3))
    }
  }

  @Test fun aFoldAcrossShowsOnePageAsWhenFlat() {
    val band = CGRect(x = 0.0, y = 343.0, width = 669.0, height = 40.0)
    assertEquals(BookArrangement.page, BookArrangement(size = laptop, fold = band))
  }

  @Test fun aFoldNearAnEdgeIsIgnored() {
    val band = CGRect(x = 120.0, y = 0.0, width = 40.0, height = 610.0)
    assertEquals(BookArrangement.spread, BookArrangement(size = book, fold = band))
  }

  @Test fun screensHoldOneOrTwoPages() {
    val pages = RulesPage.allCases.size
    val spread = BookGeometry(arrangement = BookArrangement.spread, size = book, readableWidth = readable)
    assertEquals(5, spread.screens(`for` = pages))
    assertEquals(2, spread.screen(of = 5))
    assertEquals(4, spread.firstPage(on = 2))
    assertEquals(4, spread.firstPage(at = 2 * book.width + 30))
    assertEquals(4, spread.firstPage(turning = 1, from = 3))
    assertEquals(0, spread.firstPage(turning = -1, from = 3))
    assertNull("nothing before the first pages", spread.firstPage(turning = -1, from = 1))
    assertNull("nothing after the last page", spread.firstPage(turning = 1, from = 8))

    val page = BookGeometry(arrangement = BookArrangement.page, size = book, readableWidth = readable)
    assertEquals(pages, page.screens(`for` = pages))
    assertEquals(5, page.screen(of = 5))
    assertEquals(8, page.firstPage(turning = 1, from = 7))
    assertNull(page.firstPage(turning = 1, from = 8))
    assertEquals(readable, page.slots[0].width, close)
    assertEquals(book.width / 2, page.slots[0].midX, close)
  }

  /// Each page lies on a leaf of its own, a leaf's width from the last, with its text where a page
  /// at its place on a screen has it (`BookReader`): the row comes to rest with a leaf's edge at
  /// the window's, and two pages on screen sit as a screen's two would.
  @Test fun eachPageLiesOnALeafOfItsOwn() {
    for (geometry in listOf(
      BookGeometry(arrangement = BookArrangement.spread, size = book, readableWidth = readable),
      BookGeometry(arrangement = BookArrangement.page, size = CGSize(700.0, 600.0), readableWidth = readable),
    )) {
      val leaf = geometry.leafSize.width
      for (page in RulesPage.allCases.indices) {
        val column = geometry.column(onLeaf = page % geometry.arrangement.pagesPerScreen)
        assertEquals(page * leaf + column.minX, geometry.frame(ofPage = page).minX, close)
        assertEquals(column.width, geometry.frame(ofPage = page).width, close)
      }
    }
  }

  /// The reader slides a page at a time: two pages on screen move on to show the second and the
  /// next, and the book's last page is never first of two.
  @Test fun theReaderSlidesAPageAtATime() {
    val spread = BookGeometry(arrangement = BookArrangement.spread, size = book, readableWidth = readable)
    val leaf = spread.leafSize.width
    assertEquals(7, spread.lastFirstPage)
    assertEquals(4, spread.firstPage(sliding = 1, from = 3))
    assertEquals(6, spread.firstPage(sliding = -1, from = 8))
    assertNull(spread.firstPage(sliding = 1, from = 7))
    assertNull(spread.firstPage(sliding = -1, from = 0))
    assertEquals(7 * leaf, spread.offset(ofFirstPage = 8), close)
    assertEquals(listOf(3, 4), spread.pages(seenAt = 3 * leaf))
    assertEquals(listOf(3, 4, 5), spread.pages(seenAt = 3.5 * leaf))
    assertEquals(4, spread.firstPage(at = 3.6 * leaf))

    // A fold off the middle of the space, beside the tab rail: the book is the narrower, and the
    // leaf after its second page is out of sight.
    val band = CGRect(x = 393.0, y = 0.0, width = 0.0, height = 610.0)
    val folded = BookGeometry(arrangement = BookArrangement(size = book, fold = band), size = book, readableWidth = readable)
    assertEquals(786.0, folded.bookFrame.width, close)
    assertEquals(listOf(0, 1), folded.pages(seenAt = 0.0))
  }
}
