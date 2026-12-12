package com.owlorchard.hexchess

import androidx.compose.ui.layout.Measurable
import androidx.compose.ui.layout.MeasurePolicy
import androidx.compose.ui.layout.MeasureScope
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.unit.Constraints
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/// Lays out a `BoardPage`'s five parts, in this order: what goes above the heading, the heading,
/// the board, the footer and what goes below the footer. The same five views in every
/// arrangement. `above` and `below` are each other's mirror in every arrangement: what is said of
/// one is said of the other, the other way up.
///
/// Wide, the board is at the leading edge, as large as fits with no tile nearer than a tile's
/// radius to an edge of the space, leaving the column room enough, and the column is in the middle
/// of what it leaves: the other four parts one over the other, `spacing` apart, in the middle of
/// it. Partly folded (a foldable open like a book, or like a laptop), the board has the half
/// before the fold to itself, as large as fits there in the same way, and the column is in the
/// middle of the half after it: down the other page held like a book, under the board held like a
/// laptop. Nothing is on the fold.
///
/// A page that hugs its board (a game) is beside it another way, as a desktop chess app is: a
/// panel beside the board as tall as it. The heading is at the top of the panel, level with the top
/// of the board, the footer at its foot, level with the board's, `below` over the footer, and
/// `above` under the heading fills the room between (`placeInPanel`). Where the room allows a panel
/// a size larger than a phone's (a tablet on its side), the room to spare is shared equally before
/// the board, between the two and after the panel (Sawyer, December 2026: centred together, they
/// looked glued in the middle of the window). Where it does not (a foldable open, flat or like a
/// book), the board is as large as it was beside the column, and the panel, at the column's sizes,
/// is where the column was (`narrowPanel`; Sawyer, December 2026: in the column, the players' bars
/// stood together in its middle). Partly folded like a laptop, with the column under the board, a
/// game keeps the column.
///
/// Upright and flat, the heading is over the board and the footer under it, the board as large as
/// fits between them, with equal gaps between them and the edges of `safe`. `above` and `below`
/// take no room of their own: they sit in the middle of the gap over the heading and of the gap
/// under the footer, which are kept at least `gapOutside` tall for them, so the board stays centred.
///
/// A page that hugs its board (a game) is upright another way: the board is in the middle of the
/// screen, bars and all (Sawyer, December 2026), and the heading and the footer are against it, as
/// chess.com has a game's two players. `above` is a bar across the space, half way between the top
/// bar's buttons and what the heading shows, and `below` half way between what the footer shows and
/// the tab bar (a game's moves, and its step buttons).
///
/// ANDROID: sizes are dp, as the Swift's are points; `measurePolicy` turns them into pixels. The
/// Mac's own arrangement (`spread` for a puzzle's column) is left out. `opensBeside` is a foldable
/// open flat, which need not be as wide as an iPhone Duo is (`isLargerBeside`).
class BoardPageLayout(
  size: CGSize,
  /// The part of the page's space clear of the screen's edges.
  val safe: CGRect,
  fold: CGRect?,
  board: BoardShape,
  /// Upright, the least gap over the heading and under the footer.
  val gapOutside: Double,
  /// Upright, the heading and the footer are against the board.
  val hugsBoard: Boolean = false,
  bars: EdgeInsets = EdgeInsets(),
  opensBeside: Boolean = false,
) {
  /// How large the board is drawn in a room, which the large panel works out again once its bars
  /// are measured (`measurePolicy`).
  private val boardFit = BoardFit(board)

  /// The board's frame and the column's, in the page's space, where they go side by side or
  /// either side of a fold. Null where the space stands upright and does not fold.
  val beside: Beside? = beside(size = size, safe = safe, fold = fold, fit = boardFit, hugsBoard = hugsBoard, opensBeside = opensBeside)

  /// The middle of the whole screen up and down, bars included, in the page's space.
  val screenMidY: Double = (size.height + bars.bottom - bars.top) / 2

  /// How far past the board its files' letters reach, under it or over it, for each point of the
  /// board's width (`BoardView.roomForCoordinates`).
  private val lettersRoom: Double = BoardView.roomForCoordinates(beside = board, width = 1000.0) / 1000

  /// The footer is in the column, under the board, or at the foot of a game's panel.
  val arrangement: BoardPageArrangement get() = beside?.arrangement ?: BoardPageArrangement.stacked

  /// How large a board is drawn in a room: in proportion to the room's width or its height,
  /// whichever leaves it smaller, as `BoardView.size(of:clearOfEdgesIn:)`.
  class BoardFit(shape: BoardShape) {
    /// The board's size for each point of the room's width, where that is what limits it.
    private val perWidth: CGSize
    /// Over its width for each point of the room's height, where that is what limits it.
    private val widthPerHeight: Double

    init {
      val probe = 1000.0
      val far = 1e12
      val wide = BoardView.size(of = shape, clearOfEdgesIn = CGSize(width = probe, height = far))
      val tall = BoardView.size(of = shape, clearOfEdgesIn = CGSize(width = far, height = probe))
      perWidth = CGSize(width = wide.width / probe, height = wide.height / probe)
      widthPerHeight = tall.width / probe
    }

    /// The Swift's `size(in:)`.
    fun size(room: CGSize): CGSize {
      if (perWidth.width <= 0) return CGSize.zero
      val width = max(0.0, min(room.width, room.height * widthPerHeight / perWidth.width))
      return CGSize(width = perWidth.width * width, height = perWidth.height * width)
    }

    /// The board's own shape as large as fits in `room`, to its very edges: what a `BoardView`
    /// takes of a room it is offered (its `aspectRatio(_:contentMode: .fit)`).
    fun fitted(room: CGSize): CGSize {
      if (perWidth.width <= 0 || perWidth.height <= 0) return CGSize.zero
      val width = max(0.0, min(room.width, room.height * perWidth.width / perWidth.height))
      return CGSize(width = width, height = width * perWidth.height / perWidth.width)
    }
  }

  data class Beside(
    val board: CGRect,
    val column: CGRect,
    /// The column, or a game's panel, as tall as the board (`BoardPageArrangement.panel`,
    /// `narrowPanel`).
    val arrangement: BoardPageArrangement = BoardPageArrangement.column,
  )

  companion object {
    /// Between the parts in the column, and the least room between the column and the board or
    /// the space's edges. A part given as several views is a column of them this far apart.
    const val spacing = 16.0
    /// The column's width, enough for the note under a finished puzzle on one line.
    private const val columnWidth = 260.0
    /// Upright, the least gap between the board and the heading or the footer.
    private const val gapToBoard = 8.0
    /// The narrowest and the widest a game's panel a size larger than a phone's gets, and the least
    /// room before the board, between the board's frame and the panel, and after the panel.
    private const val narrowestPanel = 300.0
    private const val widestPanel = 340.0
    private const val panelGap = 24.0
    /// Hugging the board, the least room over a bar across the space (`above` or `below`) and
    /// under it, together.
    private const val leastRoundBar = 18.0
    /// Hugging the board, how far inside its frame what a heading or a footer shows begins: a
    /// `PlayerBar`'s king, and the capsule at its right. What goes half way between such a bar
    /// and one of the system's is placed by what is seen of the bar, not by its frame.
    private const val barInset = 8.0
    private const val far = 1e12
    /// Upright, about what a game keeps over and under its board: two bars, the moves, the steps.
    private const val uprightRoom = 228.0

    /// Whether `band` divides a space of `size` into two halves that each take at least a quarter
    /// of it, and if so whether it runs down the screen (`MenuFold.init(band:in:)`).
    internal fun foldIsVertical(band: CGRect, size: CGSize): Boolean? {
      val isVertical = band.height >= band.width
      val length = if (isVertical) size.width else size.height
      val before = if (isVertical) band.minX else band.minY
      val after = length - (if (isVertical) band.maxX else band.maxY)
      return if (min(before, after) >= length / 4) isVertical else null
    }

    private fun beside(size: CGSize, safe: CGRect, fold: CGRect?, fit: BoardFit, hugsBoard: Boolean, opensBeside: Boolean): Beside? {
      val board: CGRect
      val rest: CGRect
      val isVertical = fold?.let { foldIsVertical(band = it, size = size) }
      if (fold != null && isVertical != null) {
        val before = if (isVertical) CGRect(x = 0.0, y = 0.0, width = fold.minX, height = size.height)
        else CGRect(x = 0.0, y = 0.0, width = size.width, height = fold.minY)
        val after = if (isVertical) CGRect(x = fold.maxX, y = 0.0, width = size.width - fold.maxX, height = size.height)
        else CGRect(x = 0.0, y = fold.maxY, width = size.width, height = size.height - fold.maxY)
        board = centered(fit.size(before.size), before)
        rest = after.intersection(safe)
        // Side by side, a game's panel; under a board held like a laptop, the column.
        if (hugsBoard && isVertical) return narrowPanel(beside = board, rest = rest, size = size, fit = fit, keepsFlatHeight = true)
      } else if (size.width > size.height * 1.2 || (opensBeside && isLargerBeside(size, fit))) {
        // A game's panel a size larger than a phone's where the board, as large as the space's
        // height lets it be, leaves room for it and the gaps round it (a tablet on its side);
        // else the narrow one.
        val tallest = fit.size(CGSize(width = far, height = size.height))
        if (hugsBoard && size.width - tallest.width - 3 * panelGap >= narrowestPanel) {
          return spread(size = size, safe = safe, fit = fit, isPanel = true)
        }
        val room = CGSize(width = size.width - columnWidth - 2 * spacing, height = size.height)
        val boardSize = fit.size(room)
        board = CGRect(x = 0.0, y = (size.height - boardSize.height) / 2, width = boardSize.width, height = boardSize.height)
        rest = CGRect(x = board.maxX, y = 0.0, width = size.width - board.maxX, height = size.height).intersection(safe)
        if (hugsBoard) return narrowPanel(beside = board, rest = rest, size = size, fit = fit, keepsFlatHeight = false)
      } else {
        return null
      }
      val column = centered(CGSize(width = min(columnWidth, rest.width - 2 * spacing), height = rest.height), rest)
      return Beside(board = board, column = column)
    }

    /// ANDROID: a foldable open flat may be taller than wide, as no iPhone Duo is: its board goes
    /// beside the rest only where it is drawn larger so than upright, with a game's bars and rows
    /// over and under it (`uprightRoom`).
    private fun isLargerBeside(size: CGSize, fit: BoardFit): Boolean =
      fit.size(CGSize(width = size.width - columnWidth - 2 * spacing, height = size.height)).width >=
        fit.fitted(CGSize(width = size.width, height = size.height - uprightRoom)).width

    /// A game's panel where the room beside the board is narrow: in the middle of the room beside
    /// it, as wide as that leaves, and as tall as the board is when the screen is flat, level with
    /// its top and foot then. Folded like a book, the board has the half before the fold and is
    /// smaller, and the panel keeps its height and only grows wider, into the half after it
    /// (Sawyer, December 2026: level with the board, it shrank as the screen folded).
    ///
    /// ANDROID: flat, where the space is tall and the board is as wide as its room lets it be, the
    /// panel is as tall as that board, not as one the height alone would allow.
    private fun narrowPanel(beside: CGRect, rest: CGRect, size: CGSize, fit: BoardFit, keepsFlatHeight: Boolean): Beside {
      val tallest = fit.size(CGSize(width = far, height = size.height))
      val flat = if (keepsFlatHeight) tallest.height else min(tallest.height, beside.height)
      val width = max(0.0, min(widestPanel, rest.width - 2 * spacing))
      val top = max((size.height - flat) / 2, rest.minY)
      val bottom = min((size.height + flat) / 2, rest.maxY)
      val panel = CGRect(x = rest.midX - width / 2, y = top, width = width, height = max(0.0, bottom - top))
      return Beside(board = beside, column = panel, arrangement = BoardPageArrangement.narrowPanel)
    }

    /// The board as large as fits with the narrowest panel beside it, and the panel, as tall as
    /// the board's frame (from the top of its top tile to the foot of its bottom one) and as wide
    /// as the room left allows. What room is left over is shared equally before the board, between
    /// the two and after the panel, so that neither is against the window's side.
    ///
    /// The panel is never narrower than its bars `need` (their ideal width): as the window
    /// narrows, the panel's room to spare goes first and then the board shrinks, and a name is cut
    /// short only past half the window (Sawyer, December 2026: the CPU's name was cut short
    /// before the board shrank at all).
    internal fun spread(size: CGSize, safe: CGRect, fit: BoardFit, isPanel: Boolean, need: Double = 0.0): Beside {
      val gaps = 3 * panelGap
      val narrowest = if (isPanel) min(max(narrowestPanel, ceil(need)), max(narrowestPanel, (size.width - gaps) / 2)) else columnWidth
      val widest = if (isPanel) max(widestPanel, narrowest) else columnWidth
      val boardSize = fit.size(CGSize(width = size.width - narrowest - gaps, height = size.height))
      val width = min(widest, max(narrowest, size.width - boardSize.width - gaps))
      val gap = max(0.0, size.width - boardSize.width - width) / 3
      val board = CGRect(x = gap, y = (size.height - boardSize.height) / 2, width = boardSize.width, height = boardSize.height)
      val column = if (isPanel) {
        CGRect(x = board.maxX + gap, y = board.minY, width = width, height = board.height)
      } else {
        CGRect(x = board.maxX + gap, y = 0.0, width = width, height = size.height)
      }
      return Beside(board = board, column = column.intersection(safe), arrangement = if (isPanel) BoardPageArrangement.panel else BoardPageArrangement.column)
    }

    private fun centered(size: CGSize, rect: CGRect): CGRect {
      val width = max(0.0, size.width)
      val height = max(0.0, size.height)
      return CGRect(x = rect.midX - width / 2, y = rect.midY - height / 2, width = width, height = height)
    }
  }

  // MARK: - Layout

  /// What Compose lays the page's five parts out by. `density` is pixels for each dp. Each part
  /// is measured once, at the width it is given, and is as tall as it needs.
  fun measurePolicy(density: Float): MeasurePolicy = MeasurePolicy { measurables, constraints ->
    val (width, height) = constraints.maxWidth to constraints.maxHeight
    if (measurables.size != 5) return@MeasurePolicy layout(width, height) {}
    val pass = Pass(scope = this, density = density.toDouble(), parts = measurables)
    val bounds = CGSize(width = width / pass.density, height = height / pass.density)
    var beside = beside
    if (beside != null) {
      if (beside.arrangement == BoardPageArrangement.panel) {
        // As wide as what is in it needs, which only it can say.
        val need = listOf(1, 3, 4).maxOf { measurables[it].maxIntrinsicWidth(Constraints.Infinity) } / pass.density
        beside = spread(size = bounds, safe = safe, fit = boardFit, isPanel = true, need = need)
      }
      pass.place(2, pass.measure(2, beside.board.width, beside.board.height), beside.board.minX, beside.board.minY)
      if (beside.arrangement.isPanel) pass.placeInPanel(beside.column) else pass.placeInColumn(listOf(0, 1, 3, 4), beside.column)
    } else if (hugsBoard) {
      pass.placeHugging(bounds)
    } else {
      pass.placeStacked(bounds)
    }
    layout(width, height) { pass.placed.forEach { (placeable, x, y) -> placeable.place(x, y) } }
  }

  /// One pass over the page's parts, in dp: each measured once, and put at its place.
  private inner class Pass(val scope: MeasureScope, val density: Double, val parts: List<Measurable>) {
    val placed = mutableListOf<Triple<Placeable, Int, Int>>()

    private fun px(dp: Double): Int = max(0, (dp * density).roundToInt())

    /// As wide as `width`, and as tall as it needs, or at most `height`.
    fun measure(index: Int, width: Double, height: Double? = null): Placeable =
      parts[index].measure(
        if (index == 2 && height != null) Constraints.fixed(px(width), px(height))
        else Constraints(minWidth = px(width), maxWidth = px(width), maxHeight = height?.let { px(it) } ?: Constraints.Infinity))

    fun height(of: Placeable): Double = of.height / density

    /// Its top leading corner at (`x`, `y`).
    fun place(index: Int, placeable: Placeable, x: Double, y: Double) {
      placed.add(Triple(placeable, (x * density).roundToInt(), (y * density).roundToInt()))
    }

    /// The board in the middle of the screen, or as near it as what is over and under it leaves;
    /// the heading and the footer against it; `above` half way between the top of the space and
    /// what the heading shows, and `below` half way between what the footer shows and the bottom.
    fun placeHugging(bounds: CGSize) {
      val area = CGRect(x = 0.0, y = safe.minY, width = bounds.width, height = safe.height)
      val above = measure(0, area.width)
      val heading = measure(1, area.width)
      val footer = measure(3, area.width)
      val below = measure(4, area.width)
      val (aboveHeight, headingHeight) = height(above) to height(heading)
      val (footerHeight, belowHeight) = height(footer) to height(below)
      // Room for the board's files' letters, which are past its frame: under it for White and
      // over it for Black, so both, and the board keeps its place when it turns.
      val gap = max(gapToBoard, area.width * lettersRoom)
      // The least there is over the board, and under it.
      val over = aboveHeight + leastRoundBar + headingHeight + gap
      val under = gap + footerHeight + leastRoundBar + belowHeight
      val boardSize = boardFitted(CGSize(width = area.width, height = max(0.0, area.height - over - under)))
      val highest = area.minY + over
      val lowest = max(highest, area.maxY - under - boardSize.height)
      val boardTop = min(max(screenMidY - boardSize.height / 2, highest), lowest)

      val headingTop = boardTop - gap - headingHeight
      val footerTop = boardTop + boardSize.height + gap
      // What a bar shows is `barInset` inside its frame, so that is what the bars across the
      // space are half way to.
      place(0, above, 0.0, (area.minY + headingTop + barInset) / 2 - aboveHeight / 2)
      place(1, heading, 0.0, headingTop)
      place(2, measure(2, boardSize.width, boardSize.height), area.midX - boardSize.width / 2, boardTop)
      place(3, footer, 0.0, footerTop)
      place(4, below, 0.0, (footerTop + footerHeight - barInset + area.maxY) / 2 - belowHeight / 2)
    }

    /// The board as large as fits in `room`, as a `BoardView` offered it is: its own shape, as
    /// wide or as tall as the room.
    private fun boardFitted(room: CGSize): CGSize = boardFit.fitted(room)

    /// One over the other, `spacing` apart, in the middle of `column`. A part with no height (no
    /// `above` or `below`) takes no spacing either.
    fun placeInColumn(indexes: List<Int>, column: CGRect) {
      val measured = indexes.map { measure(it, max(0.0, column.width)) }
      val heights = measured.map { height(it) }
      val shown = heights.count { it > 0 }
      var y = column.midY - (heights.sum() + max(shown - 1, 0) * spacing) / 2
      indexes.forEachIndexed { i, index ->
        place(index, measured[i], column.minX, y)
        if (heights[i] > 0) y += heights[i] + spacing
      }
    }

    /// The heading at the top of a game's panel and the footer at its foot, `below` over the
    /// footer, and `above` in the room between, `spacing` from each, from the top: as tall as the
    /// room, or as it needs (the moves, which take more of it as they come).
    fun placeInPanel(panel: CGRect) {
      val heading = measure(1, panel.width)
      val footer = measure(3, panel.width)
      val below = measure(4, panel.width)
      val headingHeight = height(heading)
      val footerHeight = height(footer)
      val belowHeight = height(below)
      place(1, heading, panel.minX, panel.minY)
      place(3, footer, panel.minX, panel.maxY - footerHeight)
      var bottom = panel.maxY - footerHeight - spacing
      place(4, below, panel.minX, bottom - belowHeight)
      if (belowHeight > 0) bottom -= belowHeight + spacing
      val top = panel.minY + headingHeight + spacing
      place(0, measure(0, panel.width, max(0.0, bottom - top)), panel.minX, top)
    }

    fun placeStacked(bounds: CGSize) {
      val area = CGRect(x = 0.0, y = safe.minY, width = bounds.width, height = safe.height)
      val above = measure(0, area.width)
      val heading = measure(1, area.width)
      val footer = measure(3, area.width)
      val below = measure(4, area.width)
      val headingHeight = height(heading)
      val footerHeight = height(footer)
      // Room for the board's files' letters, as when hugging it: both sides, so the board keeps
      // its place whichever side is at its foot, and whether or not they are shown.
      val leastInner = max(gapToBoard, area.width * lettersRoom)
      val leastGaps = 2 * gapOutside + 2 * leastInner
      val boardSize = boardFitted(CGSize(width = area.width, height = max(0.0, area.height - headingHeight - footerHeight - leastGaps)))
      // Four equal gaps where the outer two can be at least `gapOutside` and the inner two room
      // for the letters; otherwise those are, and the others share what is left.
      val spare = max(0.0, area.height - headingHeight - boardSize.height - footerHeight)
      val inner = max((spare - 2 * max(spare / 4, gapOutside)) / 2, leastInner)
      val outer = max((spare - 2 * inner) / 2, gapOutside)

      place(0, above, 0.0, area.minY + outer / 2 - height(above) / 2)
      var y = area.minY + outer
      place(1, heading, 0.0, y)
      y += headingHeight + inner
      place(2, measure(2, boardSize.width, boardSize.height), area.midX - boardSize.width / 2, y)
      y += boardSize.height + inner
      place(3, footer, 0.0, y)
      y += footerHeight
      place(4, below, 0.0, y + outer / 2 - height(below) / 2)
    }
  }

  /// The shape the page's board is drawn in, which says how large it is in a room.
  private val shape = board

  override fun equals(other: Any?): Boolean = other is BoardPageLayout && key == other.key
  override fun hashCode(): Int = key.hashCode()
  private val key get() = listOf(beside, safe, gapOutside, hugsBoard, screenMidY, shape)
}
