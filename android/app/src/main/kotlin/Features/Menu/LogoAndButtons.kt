package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layout
import androidx.compose.ui.layout.layoutId
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import kotlin.math.max

/// The logo, the page's options and its buttons in one layout (`MenuLayout`), a gap apart that
/// grows with `LocalMenuScale`, or either side of a fold.
///
/// While `page` comes in, the page it replaces (`LocalMenuTurn`'s `leaving`) is on screen over it:
/// `options` and `buttons` are asked for both.
@Composable
fun LogoAndButtons(
  arrangement: MenuArrangement,
  /// The Play tab's space, which the layout fills.
  size: CGSize,
  /// How far the screen goes on above and below the space (`MenuLayout`).
  beyond: Pair<Double, Double>,
  /// The page shown.
  page: PlayTab.Page,
  /// The king and the title, which says its size on either page of a turn (`MenuHeader`).
  header: @Composable (MenuPartSize) -> Unit,
  options: @Composable (PlayTab.Page) -> Unit,
  buttons: @Composable (PlayTab.Page) -> Unit,
  modifier: Modifier = Modifier,
) {
  val scale = LocalMenuScale.current
  val turn = LocalMenuTurn.current
  val leaving = turn?.leaving?.takeIf { it != page }
  val parts = remember { MenuParts() }
  MenuLayout(
    arrangement = arrangement, size = size, above = beyond.first, below = beyond.second,
    logoIsFull = page.logoIsFull(`in` = arrangement), logoWasFull = (leaving ?: page).logoIsFull(`in` = arrangement),
    glide = { turn?.glide ?: 1f }, parts = parts, modifier = modifier,
    // The king and the title stand off the page on the buttons' shadow, one for both.
    header = { Box(Modifier.standsOffPage(scale = scale)) { header(parts.header) } },
    // Each a stack of its own, where the page going out lies over the one coming in
    // (`MenuMorph`), and an empty one where the page has no options.
    options = {
      MenuPageStack(page = page, leaving = leaving, size = parts.options, modifier = Modifier.widthIn(max = (MenuButtonLabel.width * scale).dp), content = options)
    },
    buttons = {
      MenuPageStack(
        page = page, leaving = leaving, size = parts.buttons,
        // One shadow for them all, cast by the pages together: while a page turns, two shapes in
        // one place (`MenuMorph`) cast one, not two.
        modifier = Modifier.widthIn(max = (MenuButtonLabel.width * scale).dp).standsOffPage(scale = scale), content = buttons,
      )
    },
  )
}

/// What the menu's buttons and logo stand off the page on: a soft shadow, as the game-over
/// card's, but lighter and closer (Sawyer, December 2026). One shadow of the whole, not one per
/// piece. Fainter than it was, at 0.12 too dark (Sawyer, December 2026).
///
/// ANDROID: the shadow is cast by a layer, which holds only what is drawn inside its bounds, so
/// the layer is a little larger all round than what it holds: a title breathing out, a letter on
/// its way in, are not cut off at its edge.
private fun Modifier.standsOffPage(scale: Double): Modifier {
  val bleed = (MenuShadow.bleed * scale).dp
  return this
    .layout { measurable, constraints ->
      val extra = bleed.roundToPx()
      val placeable = measurable.measure(constraints.offset(horizontal = 2 * extra, vertical = 2 * extra))
      layout(max(placeable.width - 2 * extra, 0), max(placeable.height - 2 * extra, 0)) { placeable.place(-extra, -extra) }
    }
    .shadow(color = Color.Black.copy(alpha = MenuShadow.opacity), radius = MenuShadow.radius * scale, y = MenuShadow.drop * scale)
    .padding(bleed)
}

/// The shadow under the menu's logo and buttons, on a phone.
private object MenuShadow {
  const val opacity = 0.06f
  const val radius = 12.0
  const val drop = 4.0

  /// How far past what it holds the shadow's layer reaches.
  const val bleed = 16.0
}

/// The pages on screen, one over the other, centred: the page shown, and while it comes in the one
/// it replaces, over it. It says how large each is (`size`), and the layout moves from the old
/// page's size to the new one's with the turn, not when the old page goes (`MenuLayout`).
///
/// ANDROID: the stack itself is as large as the larger of the two, so that both are inside it (its
/// shadow's layer holds only what is); `MenuLayout` places it by its middle.
@Composable
fun MenuPageStack(
  page: PlayTab.Page,
  leaving: PlayTab.Page?,
  size: MenuPartSize,
  modifier: Modifier = Modifier,
  content: @Composable (PlayTab.Page) -> Unit,
) {
  Layout(
    modifier = modifier,
    content = {
      for (shown in listOfNotNull(page, leaving)) {
        // By the page, so that a page keeps what it holds as it goes from coming in to leaving.
        key(shown) {
          Box(Modifier.layoutId(shown)) {
            CompositionLocalProvider(LocalMenuPage provides shown) { content(shown) }
          }
        }
      }
    },
  ) { measurables, constraints ->
    val loose = Constraints(maxWidth = constraints.maxWidth)
    val placeables = measurables.map { it.layoutId to it.measure(loose) }
    fun sizeOf(shown: PlayTab.Page?): CGSize? = placeables.firstOrNull { it.first == shown }?.second?.let {
      CGSize(width = (it.width / density).toDouble(), height = (it.height / density).toDouble())
    }
    val rest = sizeOf(page) ?: CGSize.zero
    size.set(start = sizeOf(leaving) ?: rest, rest = rest)
    val width = placeables.maxOfOrNull { it.second.width } ?: 0
    val height = placeables.maxOfOrNull { it.second.height } ?: 0
    layout(width, height) {
      placeables.forEach { (_, placeable) -> placeable.place((width - placeable.width) / 2, (height - placeable.height) / 2) }
    }
  }
}
