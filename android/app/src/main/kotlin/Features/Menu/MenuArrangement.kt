package com.owlorchard.hexchess

/// How the Play tab shares its space between the logo and the buttons.
///
/// Flat, the two are one group a fixed gap apart: the logo over the buttons where the space is
/// upright, beside them where it is wide. Half open (a foldable held like a book, or stood like a
/// laptop), the window is two halves with the fold between them: the logo takes the middle of the
/// half before the fold and the page the middle of the half after it, so nothing sits on the fold
/// (`MenuFold`).
sealed interface MenuArrangement {
  /// The logo over the buttons.
  data object stacked : MenuArrangement

  /// The logo beside the buttons.
  data object sideBySide : MenuArrangement

  /// The logo before the fold, the buttons after it.
  data class folded(val fold: MenuFold) : MenuArrangement

  /// How much larger than on a phone the menu is drawn (`MenuScale`). Folded, the buttons' half
  /// is the space they have.
  fun scale(`for`: CGSize): Double = when (this) {
    stacked -> MenuScale.scale(`for`, sideBySide = false)
    sideBySide -> MenuScale.scale(`for`, sideBySide = true)
    is folded -> MenuScale.scale(fold.halves(`in` = `for`).second.size, sideBySide = false)
  }

  companion object {
    /// The narrowest space the logo stands beside the buttons in, if it is wider than tall.
    const val sideBySideWidth: Double = 720.0

    /// The arrangement for a space of `size`, given the band where its window folds, if it does
    /// (`MenuFold.band`).
    operator fun invoke(size: CGSize, fold: CGRect?): MenuArrangement {
      val parted = fold?.let { MenuFold.of(band = it, `in` = size) }
      return if (parted != null) {
        folded(parted)
      } else if (size.width > size.height && size.width >= sideBySideWidth) {
        sideBySide
      } else {
        stacked
      }
    }
  }
}

/// Where a half-open window divides the Play tab: the band to keep clear, and the two halves
/// either side of it.
data class MenuFold(
  /// The band, in the Play tab's space, from its top leading corner.
  val band: CGRect,
  /// The fold runs down the window, so the halves are side by side; otherwise one is above the
  /// other.
  val isVertical: Boolean,
) {
  /// The halves of a space of `size` either side of the band, less the menu's margins at the
  /// space's edges and beside the band.
  fun halves(`in`: CGSize): Pair<CGRect, CGRect> {
    val size = `in`
    val margin = margins
    return if (isVertical) {
      val top = margin.height
      val height = size.height - 2 * margin.height
      Pair(
        CGRect(x = margin.width, y = top, width = band.minX - 2 * margin.width, height = height),
        CGRect(x = band.maxX + margin.width, y = top, width = size.width - 2 * margin.width - band.maxX, height = height),
      )
    } else {
      val leading = margin.width
      val width = size.width - 2 * margin.width
      Pair(
        CGRect(x = leading, y = margin.height, width = width, height = band.minY - 2 * margin.height),
        CGRect(x = leading, y = band.maxY + margin.height, width = width, height = size.height - 2 * margin.height - band.maxY),
      )
    }
  }

  companion object {
    /// The menu's margins at the edges of the space, as when it is flat (`PlayTab`). A fold on
    /// Android brings no margins of its own, so they are kept beside the band too.
    val margins = CGSize(width = 20.0, height = 16.0)

    /// Nil unless `band` divides a space of `size` into two halves that each take at least a
    /// quarter of it: a fold near one edge (a window that only just crosses it) leaves no room for
    /// a half of the menu.
    fun of(band: CGRect, `in`: CGSize): MenuFold? {
      val size = `in`
      val isVertical = band.height >= band.width
      val length = if (isVertical) size.width else size.height
      val before = if (isVertical) band.minX else band.minY
      val after = length - (if (isVertical) band.maxX else band.maxY)
      if (minOf(before, after) < length / 4) return null
      return MenuFold(band = band, isVertical = isVertical)
    }

    /// The band where the window folds, in the coordinates of a space whose top left corner is at
    /// `origin` in the window (dp); nil unless the window is half open and the fold crosses the
    /// space (`WindowShape.foldBand`).
    fun band(shape: WindowShape, origin: CGPoint, size: CGSize): CGRect? {
      val fold = shape.foldBand ?: return null
      val band = CGRect(
        x = fold.left - origin.x, y = fold.top - origin.y,
        width = (fold.right - fold.left).toDouble(), height = (fold.bottom - fold.top).toDouble(),
      )
      val crosses = band.maxX > 0 && band.minX < size.width && band.maxY > 0 && band.minY < size.height
      return if (crosses) band else null
    }
  }
}
