package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.unit.Constraints
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/// Places the Play tab's three parts, in this order: the logo, the page's options (its pickers, if
/// it has any) and its buttons, for the arrangement (`MenuArrangement`).
///
/// The layout fills the Play tab's space from its top leading corner. Flat, the options sit over
/// the buttons, a fixed gap apart, and the logo over or beside the two, as one group in the middle
/// of the space. Half open, each part goes in a half:
///
/// - held like a book, the logo in the middle of the left half, the options and the buttons in the
///   middle of the right;
/// - stood like a laptop, the logo in the middle of the top half with the options beside it, and
///   the buttons alone in the middle of the bottom half, under the thumbs. Where the options would
///   not fit beside the logo, they go over the buttons, as held like a book.
///
/// A part taller than its half starts at the half's top, and the layout grows to hold it, for the
/// page to scroll.
///
/// Up and down, a part is in the optical middle of the screen, not of the space: where the space
/// runs up to a bar at the top or the bottom of the screen, as if it ran on to the screen's edge,
/// though nothing goes under the bar. The eye measures from the screen's edges, and the bars are a
/// few light buttons; in the middle of the space under the top bar, the logo looked low.
///
/// ANDROID: SwiftUI glides each part from its place on the old page to its place on the new one
/// when a page turns. Here the layout works out both, from each part's size on either page
/// (`MenuPartSize`), and puts the part `glide` of the way between them.
@Composable
fun MenuLayout(
  arrangement: MenuArrangement,
  /// The Play tab's space, which the folded arrangement fills.
  size: CGSize,
  /// How far the screen goes on above the space: the top row, and the status bar.
  above: Double,
  /// How far the screen goes on below the space: the tab bar, where it is at the bottom.
  below: Double,
  /// The logo is full size, as on the main menu, with more room around it...
  logoIsFull: Boolean,
  /// ...and was on the page this one is turning in over.
  logoWasFull: Boolean,
  /// How far the turn under way has come, 0 to 1 (`MenuTurn.glide`), read as the parts are placed.
  glide: () -> Float,
  /// The three parts' sizes on either page of a turn, which each part reports as it is measured.
  parts: MenuParts,
  modifier: Modifier = Modifier,
  header: @Composable () -> Unit,
  options: @Composable () -> Unit,
  buttons: @Composable () -> Unit,
) {
  /// `MenuScale`, by which the gaps grow.
  val scale = LocalMenuScale.current
  Layout(contents = listOf(header, options, buttons), modifier = modifier) { measurables, constraints ->
    val places = MenuPlaces(arrangement = arrangement, size = size, above = above, below = below, scale = scale)
    val points = density.toDouble()
    fun measure(part: List<Measurable>, width: Double): Placeable? =
      part.firstOrNull()?.measure(Constraints(maxWidth = (max(width, 0.0) * points).roundToInt()))

    // Each part is offered the width its place has; what it is on either page it then says.
    val logo = measure(measurables[0], places.logoWidth)
    val beside = places.optionsBesideWidth(logo = parts.header.rest)
    val shown = listOf(
      logo,
      measure(measurables[1], beside ?: places.pageWidth(logo = parts.header.rest, logoIsFull = logoIsFull)),
      measure(measurables[2], places.pageWidth(logo = parts.header.rest, logoIsFull = logoIsFull)),
    )
    val rest = places.frames(parts.header.rest, parts.options.rest, parts.buttons.rest, logoIsFull = logoIsFull, beside = beside != null)
    val along = glide().toDouble()
    val frames = if (along == 1.0) rest else {
      val start = places.frames(parts.header.start, parts.options.start, parts.buttons.start, logoIsFull = logoWasFull, beside = beside != null)
      start.zip(rest) { from, to -> from.towards(to, along) }
    }
    val bottom = frames.maxOfOrNull { it.maxY } ?: 0.0
    val height = max(size.height, bottom + MenuFold.margins.height)
    layout(constraints.maxWidth, max(constraints.minHeight, (height * points).roundToInt())) {
      shown.zip(frames) { placeable, frame ->
        // About the frame's middle: the logo is the frame's size, and a page's stack holds both
        // pages of a turn, the frame in its middle (`MenuPageStack`).
        placeable?.place(
          (frame.midX * points - placeable.width / 2.0).roundToInt(), (frame.midY * points - placeable.height / 2.0).roundToInt(),
        )
      }
    }
  }
}

/// A part of the menu's size, in points, on the page a turn started from and on the page it rests
/// on; the same while no page turns. The part sets it as it is measured.
class MenuPartSize {
  var start: CGSize = CGSize.zero
  var rest: CGSize = CGSize.zero

  fun set(start: CGSize, rest: CGSize) {
    this.start = start
    this.rest = rest
  }
}

/// The logo's, the options' and the buttons' (`MenuLayout`).
class MenuParts {
  val header = MenuPartSize()
  val options = MenuPartSize()
  val buttons = MenuPartSize()
}

private fun CGRect.towards(other: CGRect, along: Double) = CGRect(
  x = x + (other.x - x) * along, y = y + (other.y - y) * along,
  width = width + (other.width - width) * along, height = height + (other.height - height) * along,
)

/// Where the parts go: the Swift's `MenuLayout`, its sums as they are.
private class MenuPlaces(
  val arrangement: MenuArrangement, val size: CGSize, val above: Double, val below: Double, val scale: Double,
) {
  private val margins = MenuFold.margins

  // Not `insetBy`, which makes a null rectangle, at infinity, of a space narrower than the
  // margins: as the space is first laid out, it can be.
  private val whole = CGRect(
    x = margins.width, y = margins.height,
    width = max(size.width - 2 * margins.width, 0.0), height = max(size.height - 2 * margins.height, 0.0),
  )

  private val halves: Pair<CGRect, CGRect>? = (arrangement as? MenuArrangement.folded)?.fold?.halves(`in` = size)

  /// The width the logo is offered.
  val logoWidth: Double get() = halves?.first?.width ?: whole.width

  /// The width a page's options and buttons are offered, under or beside the logo.
  fun pageWidth(logo: CGSize, logoIsFull: Boolean): Double = when (arrangement) {
    MenuArrangement.stacked -> whole.width
    MenuArrangement.sideBySide -> whole.width - logo.width - besideGap(logoIsFull)
    is MenuArrangement.folded -> halves?.second?.width ?: whole.width
  }

  /// Stood like a laptop: the width the options have beside the logo in the top half. Nil
  /// anywhere else, or where they would be narrower than on any phone.
  fun optionsBesideWidth(logo: CGSize): Double? {
    val fold = (arrangement as? MenuArrangement.folded)?.fold ?: return null
    val half = halves?.first ?: return null
    if (fold.isVertical) return null
    val edge = half.minX - margins.width
    val width = half.maxX - edge - logo.width - 2 * logoClearance
    return if (width >= narrowestOptionsBeside * scale) width else null
  }

  /// The logo's, the options' and the buttons' frames, from the layout's top leading corner.
  fun frames(logo: CGSize, options: CGSize, buttons: CGSize, logoIsFull: Boolean, beside: Boolean): List<CGRect> = when (arrangement) {
    MenuArrangement.stacked -> {
      val page = Page(options, buttons, gap = optionsGap)
      val gap = (if (logoIsFull) 56 else 30) * scale
      val group = centred(
        CGSize(width = max(logo.width, page.size.width), height = logo.height + gap + page.size.height), `in` = whole,
      )
      listOf(CGRect(origin = CGPoint(x = group.midX - logo.width / 2, y = group.minY), size = logo)) +
        page.frames(at = CGPoint(x = group.midX - page.size.width / 2, y = group.minY + logo.height + gap))
    }
    MenuArrangement.sideBySide -> {
      val page = Page(options, buttons, gap = optionsGap)
      val besideGap = besideGap(logoIsFull)
      val group = centred(
        CGSize(width = logo.width + besideGap + page.size.width, height = max(logo.height, page.size.height)), `in` = whole,
      )
      // The shorter of the two moves, inside the taller one's height.
      val logoUp = if (logo.height < page.size.height) logoLift else 0.0
      val pageDown = logoLift - logoUp
      listOf(CGRect(origin = CGPoint(x = group.minX, y = group.midY - logo.height / 2 - logoUp), size = logo)) +
        page.frames(at = CGPoint(x = group.maxX - page.size.width, y = group.midY - page.size.height / 2 + pageDown))
    }
    is MenuArrangement.folded -> {
      val (before, after) = halves ?: Pair(whole, whole)
      val besideLogo = if (beside && options.height > 0.5) optionsBeside(options, logo = logo, `in` = before) else null
      if (besideLogo != null) {
        besideLogo + listOf(centred(buttons, `in` = after))
      } else {
        val page = Page(options, buttons, gap = optionsGap)
        listOf(centred(logo, `in` = before)) + page.frames(at = centred(page.size, `in` = after).origin)
      }
    }
  }

  /// Stood like a laptop: the options at the far side of the top half, and the logo in the middle
  /// of the room left beside them, as far from the window's edge as from the options; the two in
  /// the middle of the half's height.
  private fun optionsBeside(options: CGSize, logo: CGSize, `in`: CGRect): List<CGRect> {
    val half = `in`
    val edge = half.minX - margins.width
    val row = centred(CGSize(width = half.width, height = max(logo.height, options.height)), `in` = half)
    val optionsLeft = row.maxX - options.width
    return listOf(
      CGRect(origin = CGPoint(x = (edge + optionsLeft - logo.width) / 2, y = row.midY - logo.height / 2), size = logo),
      CGRect(origin = CGPoint(x = optionsLeft, y = row.midY - options.height / 2), size = options),
    )
  }

  /// Stood like a laptop, the least room either side of the logo beside the options.
  private val logoClearance: Double get() = 48 * scale

  /// How much of the spare height goes above a part, the rest below: its optical middle. Where
  /// the space is upright, 40%: with as much above as below the menu looked low, the buttons
  /// being heavier than the logo, and Sawyer moved it up from 45% in December 2026. Where it is
  /// wide, and the logo is beside the buttons rather than over them, half: there 45% looked high.
  private val spareAbove: Double get() = if (size.width > size.height) 0.5 else 0.4

  /// A part of `size` in the middle of `region` across, and up and down at the optical middle
  /// of the screen (`spareAbove`), with the region running on to the screen's edge where it runs
  /// to a bar; but with at least `leastSpareBeside` of the region's spare height on either side of
  /// it, so as not to be pressed against a bar. From the region's top if it is taller.
  private fun centred(part: CGSize, `in`: CGRect): CGRect {
    val region = `in`
    val spare = max(region.height - part.height, 0.0)
    val margin = margins.height
    val top = if (region.minY <= margin) region.minY - margin - above else region.minY
    val bottom = if (region.maxY >= size.height - margin) region.maxY + margin + below else region.maxY
    val middle = top + (bottom - top - part.height) * spareAbove - region.minY
    val least = spare * leastSpareBeside
    val gap = min(max(middle, least), spare - least)
    return CGRect(origin = CGPoint(x = region.midX - part.width / 2, y = region.minY + gap), size = part)
  }

  /// Between the options and the buttons, as on a phone.
  private val optionsGap: Double get() = 28 * scale

  /// Between the logo and what is beside it.
  private fun besideGap(logoIsFull: Boolean): Double = (if (logoIsFull) 72 else 56) * scale

  /// How far above the page's middle the logo's is, beside it. The king's picture has more empty
  /// space over the king than the title has under its letters, so with the two frames' middles
  /// level the logo looked lower than the buttons. Lifted by this, the logo's middle as seen is
  /// level with the buttons', or a touch above, which looks right where level does not.
  private val logoLift: Double get() = 6 * scale

  companion object {
    /// The narrowest the options are drawn beside the logo, on a phone: the smallest phone's.
    const val narrowestOptionsBeside: Double = 280.0

    /// The least share of a part's spare height kept on either side of it (`centred`).
    const val leastSpareBeside: Double = 1.0 / 3
  }
}

/// A page under or beside the logo: its options over its buttons, a gap apart if it has options.
private class Page(val options: CGSize, val buttons: CGSize, gap: Double) {
  val gap: Double = if (options.height > 0.5) gap else 0.0

  val size: CGSize get() = CGSize(width = max(options.width, buttons.width), height = options.height + gap + buttons.height)

  fun frames(at: CGPoint): List<CGRect> = listOf(
    CGRect(origin = CGPoint(x = at.x + (size.width - options.width) / 2, y = at.y), size = options),
    CGRect(origin = CGPoint(x = at.x + (size.width - buttons.width) / 2, y = at.y + options.height + gap), size = buttons),
  )
}
