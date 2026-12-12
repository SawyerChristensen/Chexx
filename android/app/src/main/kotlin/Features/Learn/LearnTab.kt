package com.owlorchard.hexchess

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp

/// The Learn tab: the rules of Gliński's game, read like a book in Apple's Books.
///
/// Where the space stands upright, a phone or a tablet held upright, the pages scroll in one
/// column (`ScrollReader`). Elsewhere they are turned a page at a time, two facing pages, or on a
/// foldable open like a book one each side of the fold (`BookArrangement`, `BookReader`). The top
/// bar has only the table of contents: the book's title page names it, and a tab's name there
/// would cost the pages a line. The contents are where the Play tab has the leaderboard's trophy,
/// at the top bar's start (`HomeTopBar`).
@Composable
fun LearnTab(modifier: Modifier = Modifier) {
  /// A page the table of contents asks for, until the reader turns to it.
  val request = remember { mutableStateOf<RulesPage?>(null) }

  Column(modifier = modifier.fillMaxSize()) {
    HomeTopBar(leadingButtons = { LearnContents(request = request) })
    WideScreenTextBump {
      LearnBook(request = request, modifier = Modifier.weight(1f))
    }
  }
}

object LearnTab {
  /// The table of contents' icon.
  const val contentsSymbol = "list.bullet"
}

/// Text styles are a phone's sizes, and look small in a wide window: there the book is set a size
/// larger, as the iPhone's Dynamic Type one step up (a body of 19 for 17), still following the
/// player's own text size. The Swift's `wideScreenTextBump()`.
// ANDROID: a phone on its side is wide and still a phone, which an iPhone never is.
@Composable
private fun WideScreenTextBump(content: @Composable () -> Unit) {
  val density = LocalDensity.current
  val shape = LocalWindowShape.current
  if (shape.widthClass == WindowClass.compact || shape.heightClass == WindowClass.compact) {
    content()
  } else {
    val bumped = remember(density) { Density(density = density.density, fontScale = density.fontScale * 19f / 17f) }
    CompositionLocalProvider(LocalDensity provides bumped, content = content)
  }
}

/// The parts of the rules, and in part 2 each piece, to turn to: an icon at the top bar's start, in
/// the Play tab's trophy's place, which opens them in a menu under it, as the iPhone's does.
@Composable
private fun LearnContents(request: MutableState<RulesPage?>) {
  var isShowing by remember { mutableStateOf(false) }
  val dark = isSystemInDarkTheme()

  val label = L("Contents")
  Box {
    IconButton(
      onClick = { isShowing = true },
      modifier = Modifier.testTag(A11y.Learn.contents).semantics { contentDescription = label },
    ) {
      TopCornerIcon(tab = HomeTab.learn, systemName = LearnTab.contentsSymbol)
    }
    // ANDROID: the iPhone's menu is the system's own, in glass; here the same list stands on the
    // raised colour, with a hairline round it and a soft shadow under it.
    DropdownMenu(
      expanded = isShowing, onDismissRequest = { isShowing = false },
      shape = RoundedCornerShape(LearnContentsList.cornerRadius.dp),
      containerColor = MenuBackground.raised(dark = dark),
      tonalElevation = 0.dp, shadowElevation = 12.dp,
      border = BorderStroke((1 / LocalDensity.current.density).dp, SystemColors.separator(dark)),
    ) {
      LearnContentsList(
        onTurn = { page ->
          isShowing = false
          request.value = page
        },
      )
    }
  }
}

/// The contents as the menu lists them: from 1 at the top, as a book's contents read, part 2's
/// pieces under its name. A menu's words are the phone's own face, as the iPhone's menus are.
@Composable
internal fun LearnContentsList(onTurn: (RulesPage) -> Unit, modifier: Modifier = Modifier) {
  val dark = isSystemInDarkTheme()
  Column(modifier = modifier.width(LearnContentsList.width.dp)) {
    ContentsEntry(RulesPage.introduction, onTurn = onTurn)
    RulesDivider()
    PhoneWords(
      text = L("2. Piece Movement"), type = PhoneType.footnote, color = SystemColors.secondaryLabel(dark),
      design = Font.Design.default, alignment = TextAlign.Start,
      modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 12.dp, bottom = 4.dp).semantics { heading() },
    )
    for (page in RulesPage.pieces) ContentsEntry(page, onTurn = onTurn)
    RulesDivider()
    ContentsEntry(RulesPage.differences, onTurn = onTurn)
    ContentsEntry(RulesPage.acknowledgements, onTurn = onTurn)
  }
}

internal object LearnContentsList {
  /// A menu's width and a row's height on an iPhone.
  const val width = 250.0
  const val rowHeight = 44.0
  const val cornerRadius = 16.0
}

/// A line of the contents, which turns to its page.
@Composable
private fun ContentsEntry(page: RulesPage, onTurn: (RulesPage) -> Unit) {
  Box(
    modifier = Modifier
      .fillMaxWidth()
      .heightIn(min = LearnContentsList.rowHeight.dp)
      .clickable(role = Role.Button) { onTurn(page) }
      .testTag(A11y.Learn.entry(page.number))
      .padding(horizontal = 16.dp, vertical = 8.dp),
    contentAlignment = Alignment.CenterStart,
  ) {
    PhoneWords(
      text = page.title, type = PhoneType.body, design = Font.Design.default, alignment = TextAlign.Start,
      modifier = Modifier.wrapContentHeight(),
    )
  }
}

/// The book in the space under the top bar, arranged for it.
@Composable
private fun LearnBook(request: MutableState<RulesPage?>, modifier: Modifier = Modifier) {
  /// The first page on screen, kept as the book is made anew for one page or two.
  val bookmark = rememberSaveable { mutableIntStateOf(0) }
  /// The widest a page is drawn, a readable line, which grows with the text.
  val readableWidth = LearnBook.readableWidth * LocalDensity.current.fontScale
  /// How tall the longest of the pieces' pages is without its diagram, at a page's width: what
  /// sizes every piece's diagram (`BookGeometry.pictureHeight`).
  var tallestPieceText by remember { mutableDoubleStateOf(0.0) }

  val shape = LocalWindowShape.current
  val density = LocalDensity.current
  /// Where the book's space is in the window, in dp, to find the fold in it.
  var origin by remember { mutableStateOf(CGPoint.zero) }
  BoxWithConstraints(
    modifier = modifier.fillMaxSize().onGloballyPositioned { place ->
      val at = place.positionInWindow()
      val found = CGPoint(x = (at.x / density.density).toDouble(), y = (at.y / density.density).toDouble())
      if (found != origin) origin = found
    },
  ) {
    val size = CGSize(width = maxWidth.value.toDouble(), height = maxHeight.value.toDouble())
    val arrangement = BookArrangement(size = size, fold = BookArrangement.fold(shape = shape, origin = origin, size = size))
    val unmeasured = BookGeometry(arrangement = arrangement, size = size, readableWidth = readableWidth)
    val geometry = unmeasured.copy(pictureHeight = unmeasured.pictureHeight(belowText = tallestPieceText))

    // Upright, the pages scroll; otherwise they slide, a page at a time.
    // ANDROID: the one takes the other's place at once, under the system's own turning of the
    // window.
    if (!geometry.isLaidOut) {
      // Nothing until the space has a size.
    } else if (geometry.scrolls) {
      ScrollReader(readableWidth = readableWidth, bookmark = bookmark, request = request)
    } else {
      PieceTextMeasure(width = geometry.column(onLeaf = 0).width) { tallestPieceText = it }
      BookReader(geometry = geometry, bookmark = bookmark, request = request)
      TurnButtons(geometry = geometry, bookmark = bookmark.intValue) { request.value = it }
    }
  }
}

private object LearnBook {
  /// The widest a page is drawn at the usual text size.
  const val readableWidth = 540.0
}

/// The pieces' pages without their diagrams, laid out unseen at a page's width, to find how much
/// room the longest of them leaves for one: the diagrams are all drawn that size, so that they
/// match from page to page.
@Composable
private fun PieceTextMeasure(width: Double, onMeasured: (Double) -> Unit) {
  Layout(
    content = { for (page in RulesPage.pieces) RulesPageText(page = page) },
    modifier = Modifier.clearAndSetSemantics {},
  ) { pages, _ ->
    val wide = Constraints.fixedWidth(width.dp.roundToPx())
    val tallest = pages.maxOfOrNull { it.measure(wide).height } ?: 0
    onMeasured(tallest.toDp().value.toDouble())
    // Measured, and never placed: nothing of them is drawn.
    layout(0, 0) {}
  }
}
