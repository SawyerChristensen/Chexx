package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.layoutId
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.max
import kotlin.math.roundToInt

/// A page of the rules, in a column or on its own.
///
/// In a column it is as tall as it needs, under a rule if another page comes before it, as the
/// rules always looked. On its own (`isPaged`) it fills the frame it is given, its number at its
/// foot like a book's, and never scrolls: a page is a page. A piece's diagram is drawn the same
/// size as the other pieces' (`LocalBookPictureHeight`), any other as large as the text leaves room
/// for; where the text needs more, the diagram gives up its room first.
@Composable
fun RulesPageView(page: RulesPage, isPaged: Boolean = false, modifier: Modifier = Modifier) {
  val tagged = modifier.testTag(A11y.Learn.page(page.number))
  if (isPaged) Paged(page, tagged) else InColumn(page, tagged)
}

object RulesPageView {
  /// Between a page's headings, paragraphs and diagrams.
  const val spacing = 10.0

  /// Between a page and its number.
  const val numberSpacing = 8.0
}

@Composable
private fun InColumn(page: RulesPage, modifier: Modifier) {
  Column(
    modifier = modifier.fillMaxWidth(),
    verticalArrangement = Arrangement.spacedBy(RulesPageView.spacing.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    if (page != RulesPage.introduction) {
      RulesDivider(modifier = Modifier.padding(10.dp))
    }
    RulesPageContent(page = page)
  }
}

@Composable
private fun Paged(page: RulesPage, modifier: Modifier) {
  val pictureHeight = LocalBookPictureHeight.current
  Column(
    modifier = modifier.fillMaxSize(),
    verticalArrangement = Arrangement.spacedBy(RulesPageView.numberSpacing.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    // A page without a picture would be text at the top and a blank below it: a little above the
    // middle, where a book sets a short page. With as much space above as below, text looks low.
    Box(Modifier.weight(1f).fillMaxWidth()) {
      CompositionLocalProvider(
        LocalIsBookPage provides true,
        LocalBookPictureHeight provides (if (page.sharesPictureSize) pictureHeight else null),
      ) {
        PageStack(opticalMiddle = if (page.hasPicture) null else 0.42) { RulesPageContent(page = page) }
      }
    }
    PageNumber(page)
  }
}

/// A page of the rules on its own without its diagrams, only as tall as the rest needs at the width
/// it is given, its number included: measured, unseen, for the room it leaves its diagram
/// (`BookGeometry.pictureHeight(belowText:)`).
@Composable
fun RulesPageText(page: RulesPage, modifier: Modifier = Modifier) {
  Column(
    modifier = modifier,
    verticalArrangement = Arrangement.spacedBy(RulesPageView.numberSpacing.dp),
    horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    CompositionLocalProvider(LocalIsBookPage provides true, LocalOmitsPictures provides true) {
      Column(
        verticalArrangement = Arrangement.spacedBy(RulesPageView.spacing.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
      ) {
        RulesPageContent(page = page)
      }
    }
    PageNumber(page)
  }
}

/// A page's number, at its foot like a book's.
@Composable
private fun PageNumber(page: RulesPage) {
  PhoneWords(
    text = L("%lld", page.number), type = PhoneType.footnote,
    color = SystemColors.secondaryLabel(isSystemInDarkTheme()), monospacedDigit = true,
  )
}

/// A page's parts one under the other, `RulesPageView.spacing` apart, in the room the page has: the
/// SwiftUI `VStack` of a page on its own, in which the text takes the room it needs and a diagram
/// (a part that says `Modifier.givesWay()`) what is left, shrinking before any text is cut.
/// `opticalMiddle`: with nothing to fill the page, how far down the parts' own height sits at the
/// middle of the page; nil for the top.
@Composable
private fun PageStack(opticalMiddle: Double?, content: @Composable () -> Unit) {
  Layout(content = content, modifier = Modifier.fillMaxSize()) { measurables, constraints ->
    val spacing = RulesPageView.spacing.dp.roundToPx()
    val width = constraints.maxWidth
    val wide = Constraints(maxWidth = width)
    val givesWay = measurables.map { it.layoutId == GivesWay }
    // The text first, at the height it needs; then what gives way shares what is left.
    val placed = arrayOfNulls<Placeable>(measurables.size)
    var taken = spacing * max(measurables.size - 1, 0)
    measurables.forEachIndexed { index, part ->
      if (!givesWay[index]) placed[index] = part.measure(wide).also { taken += it.height }
    }
    var yielding = givesWay.count { it }
    measurables.forEachIndexed { index, part ->
      if (givesWay[index]) {
        val room = max(0, (constraints.maxHeight - taken) / max(yielding, 1))
        placed[index] = part.measure(Constraints(maxWidth = width, maxHeight = room)).also { taken += it.height }
        yielding -= 1
      }
    }
    val top = if (opticalMiddle == null) 0 else max(0, (constraints.maxHeight / 2.0 - taken * opticalMiddle).roundToInt())
    layout(width, constraints.maxHeight) {
      var y = top
      for (part in placed) {
        part ?: continue
        part.place((width - part.width) / 2, y)
        y += part.height + spacing
      }
    }
  }
}

/// What a page's stack shrinks to leave its text room (`PageStack`): the Swift's
/// `layoutPriority(-1)`.
internal object GivesWay

// MARK: - Lettering

/// A text style at the size and leading a phone gives it: the Swift's
/// `Font.phone(_:design:weight:)`. `leading` is from one line's baseline to the next; one line
/// alone stands `line` tall, as on the iPhone.
// ANDROID: `HexChessKit/UI/PhoneFont.swift` has no file of its own here yet; the Puzzles and
// Learn tabs, whose words are all set so, share this one.
internal data class PhoneType(val size: Double, val leading: Double) {
  /// How tall one line stands on an iPhone: the system font's ascent and descent.
  val line: Double get() = size * lineOverSize

  companion object {
    private const val lineOverSize = 1.193

    val largeTitle = PhoneType(34.0, 41.0)
    val title = PhoneType(28.0, 34.0)
    val title2 = PhoneType(22.0, 28.0)
    val title3 = PhoneType(20.0, 25.0)
    val body = PhoneType(17.0, 22.0)
    val callout = PhoneType(16.0, 21.0)
    val subheadline = PhoneType(15.0, 20.0)
    val footnote = PhoneType(13.0, 18.0)
    val caption = PhoneType(12.0, 16.0)

    /// `Font.system(size:)`: no text style, and no more between lines than a line is tall.
    fun system(size: Double) = PhoneType(size, size * lineOverSize)
  }
}

/// Words in one of a phone's text styles, in the serif unless `design` says otherwise: a SwiftUI
/// `Text` with `.font(.phone(.title2, design: .serif, weight: .semibold))`. It stands as tall as
/// on the iPhone: lines `type.leading` apart, the first and last with only a line's own room
/// over and under them, so that what is laid out round it lands where the Swift's does.
@Composable
internal fun PhoneWords(
  text: String,
  type: PhoneType,
  modifier: Modifier = Modifier,
  color: Color = SystemColors.label(isSystemInDarkTheme()),
  weight: FontWeight = FontWeight.Normal,
  italic: Boolean = false,
  design: Font.Design = Font.Design.serif,
  alignment: TextAlign = TextAlign.Center,
  lineLimit: Int = Int.MAX_VALUE,
  minimumScaleFactor: Double = 1.0,
  monospacedDigit: Boolean = false,
) {
  val style = TextStyle(
    color = color, fontSize = type.size.sp, lineHeight = type.leading.sp, fontWeight = weight,
    fontStyle = if (italic) FontStyle.Italic else FontStyle.Normal,
    fontFamily = if (design == Font.Design.serif) FontFamily.Serif else FontFamily.Default,
    fontFeatureSettings = if (monospacedDigit) "tnum" else null, textAlign = alignment,
    lineHeightStyle = LineHeightStyle(alignment = LineHeightStyle.Alignment.Center, trim = LineHeightStyle.Trim.None),
  )
  // Every line is laid `leading` tall; the room that leaves over the first and under the last,
  // more than a line's own, is taken off again.
  val trimmed = modifier.layout { measurable, constraints ->
    val words = measurable.measure(constraints)
    val trim = (type.leading - type.line).sp.roundToPx().coerceIn(0, words.height)
    layout(words.width, words.height - trim) { words.place(0, -trim / 2) }
  }
  BasicText(
    text = text, modifier = trimmed, style = style, maxLines = lineLimit, softWrap = lineLimit != 1,
    overflow = TextOverflow.Ellipsis,
    autoSize = if (minimumScaleFactor < 1.0) {
      TextAutoSize.StepBased(minFontSize = (type.size * minimumScaleFactor).sp, maxFontSize = type.size.sp, stepSize = 0.5.sp)
    } else {
      null
    },
  )
}
