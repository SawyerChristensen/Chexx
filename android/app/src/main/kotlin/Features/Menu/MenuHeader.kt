package com.owlorchard.hexchess

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.unit.Constraints
import kotlin.math.max
import kotlin.math.roundToInt

/// The king and, under it, the page's name (`MenuTitle`): full size, but smaller over the
/// single-player page, gliding between the two as the page turns.
@Composable
fun MenuHeader(
  /// The page whose name is shown.
  shown: PlayTab.Page,
  /// The code of the game Host made, which then names Host's page.
  code: String?,
  arrangement: MenuArrangement,
  /// The header's size on either page of a turn, for `MenuLayout`.
  size: MenuPartSize,
  modifier: Modifier = Modifier,
) {
  val scale = LocalMenuScale.current
  val turn = LocalMenuTurn.current
  val isFull = shown.logoIsFull(`in` = arrangement)
  val wasFull = (turn?.leaving ?: shown).logoIsFull(`in` = arrangement)
  val title = remember { MenuPartSize() }
  Layout(
    modifier = modifier,
    content = {
      // The white king, filled white and outlined in black. In dark mode the asset's dark variant
      // adds a white outline round that, so the king stands out from the page (Sawyer, December
      // 2026); wherever the king logo is shown it comes from this asset.
      // ANDROID: no launch screen's king flies here (`LaunchCurtain` is the iPhone's).
      Image("white_king_logo")
      MenuTitle(shown = shown, code = code, arrangement = arrangement, size = title)
    },
  ) { measurables, constraints ->
    val points = density.toDouble()
    val along = (turn?.glide ?: 1f).toDouble()
    fun logo(isFull: Boolean) = (if (isFull) MenuHeader.fullLogo else MenuHeader.smallLogo) * scale
    fun spacing(isFull: Boolean) = (if (isFull) 10 else 4) * scale
    val logoSide = logo(wasFull) + (logo(isFull) - logo(wasFull)) * along
    val gap = spacing(wasFull) + (spacing(isFull) - spacing(wasFull)) * along
    val side = (logoSide * points).roundToInt()
    val king = measurables[0].measure(Constraints.fixed(side, side))
    val name = measurables[1].measure(Constraints(maxWidth = constraints.maxWidth))
    size.set(
      start = CGSize(width = max(logo(wasFull), title.start.width), height = logo(wasFull) + spacing(wasFull) + title.start.height),
      rest = CGSize(width = max(logo(isFull), title.rest.width), height = logo(isFull) + spacing(isFull) + title.rest.height),
    )
    val width = max(king.width, name.width)
    val nameTop = ((logoSide + gap) * points).roundToInt()
    layout(width, nameTop + name.height) {
      king.place((width - king.width) / 2, 0)
      name.place((width - name.width) / 2, nameTop)
    }
  }
}

object MenuHeader {
  /// The king's height on a phone: on most pages, and over the single-player page.
  const val fullLogo: Double = 136.0
  const val smallLogo: Double = 72.0
}

/// The logo is full size over the page: on every page but single player, whose pickers leave no
/// room for it, unless it is beside them or has half a folded window to itself.
fun PlayTab.Page.logoIsFull(`in`: MenuArrangement): Boolean = this != PlayTab.Page.singlePlayer || `in` != MenuArrangement.stacked
