package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.SizeTransform
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.LayoutDirection
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

/// The icon at the top left of the tab shown (`TopCorner`), drawn over the tabs, where the tab's
/// own is. Takes no presses: the button under it does.
///
/// A top-left icon as the bar draws it: a button's bare icon (`TopBarIcon`), its size, in the
/// accent colour; or the streak's badge (`StreakBadge`). One view for all, so that the one turns
/// into the other: the symbol is replaced, shrinking away as the next grows in its place, and the
/// badge grows out of the icon, from where its flame is, or back into it. Into a tab with nothing
/// there, and out of one, it fades. With Low Motion, or the system's animations off, it changes
/// at once.
// ANDROID: the iPhone's Magic Replace is SF Symbols' own; here the one glyph shrinks and fades as
// the other grows in. The badge is the Puzzles tab's own `StreakBadge`, drawn whole, where the
// Swift draws its flame as the symbol and grows the capsule and the count round it.
@Composable
fun TopCornerOverlay(corner: TopCorner, modifier: Modifier = Modifier) {
  val theme = LocalAppTheme.current
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)
  val isStill = lowMotionEnabled || LocalReduceMotion.current || remember { MotionSettings.isReduceMotionEnabled }
  val icon = corner.icon
  val memory = remember { Memory() }
  if (icon != null) {
    if (icon.streak == null) memory.button = icon else memory.badge = icon
  }
  val face = if (icon == null) Face.none else if (icon.streak != null) Face.streak else Face.symbol
  val previous = memory.face
  // The first, in the bar's item's place, which goes clear as it comes: at once, not faded in.
  val isFirst = !memory.hasDrawn
  SideEffect {
    memory.face = face
    if (icon != null) memory.hasDrawn = true
  }
  // An icon held for a tab that has yet to draw its own, or remembered for one coming back.
  LaunchedEffect(corner.waits) {
    if (corner.waits == 0) return@LaunchedEffect
    delay(400)
    corner.letGo()
  }

  var origin by remember { mutableStateOf(Offset.Zero) }
  val isRightToLeft = LocalLayoutDirection.current == LayoutDirection.Rtl
  // Where the badge's flame is, which the badge grows out of and shrinks back to.
  val flame = TransformOrigin(if (isRightToLeft) 0.64f else 0.36f, 0.5f)
  val button = memory.button
  val badge = memory.badge

  Layout(
    content = {
      Box {
        AnimatedContent(
          targetState = if (face == Face.symbol) icon?.symbol else null,
          transitionSpec = {
            val turn = when {
              isStill || isFirst -> EnterTransition.None togetherWith ExitTransition.None
              face == Face.none || previous == Face.none -> fadeIn(tween(280)) togetherWith fadeOut(tween(280))
              else ->
                (fadeIn(tween(170, delayMillis = 50)) + scaleIn(tween(230, delayMillis = 40, easing = FastOutSlowInEasing), initialScale = 0.4f)) togetherWith
                  (fadeOut(tween(110)) + scaleOut(tween(150), targetScale = 0.4f))
            }
            turn using SizeTransform(clip = false) { _, _ -> snap() }
          },
          contentAlignment = Alignment.Center,
          label = "top corner",
        ) { symbol ->
          if (symbol != null) {
            HomeGlyph(symbol, scale = (button?.size ?: TopBarIcon.size) / TopBarIcon.size, color = theme.accent)
          }
        }
      }
      Box {
        AnimatedVisibility(
          visible = face == Face.streak,
          enter = when {
            isStill || isFirst -> EnterTransition.None
            previous == Face.none -> fadeIn(tween(280))
            else -> fadeIn(tween(180, delayMillis = 40)) + scaleIn(tween(280, easing = FastOutSlowInEasing), initialScale = 0.4f, transformOrigin = flame)
          },
          exit = when {
            isStill -> ExitTransition.None
            face == Face.none -> fadeOut(tween(280))
            else -> fadeOut(tween(130)) + scaleOut(tween(200), targetScale = 0.4f, transformOrigin = flame)
          },
          label = "top corner streak",
        ) {
          badge?.streak?.let { StreakBadge(count = it.count, isLit = it.isLit) }
        }
      }
    },
    modifier = modifier
      .fillMaxSize()
      .onGloballyPositioned { origin = it.positionInRoot() }
      // The bar's own item is what TalkBack reads and a test finds.
      .clearAndSetSemantics { },
  ) { measurables, constraints ->
    val free = Constraints()
    val glyph = measurables[0].measure(free)
    val streak = measurables[1].measure(free)
    layout(constraints.maxWidth, constraints.maxHeight) {
      // `center` is in the window, measured from its left in every language.
      button?.center?.let { glyph.place((it.x - origin.x - glyph.width / 2f).roundToInt(), (it.y - origin.y - glyph.height / 2f).roundToInt()) }
      badge?.center?.let { streak.place((it.x - origin.x - streak.width / 2f).roundToInt(), (it.y - origin.y - streak.height / 2f).roundToInt()) }
    }
  }
}

/// What the overlay shows: a button's symbol, the streak's badge, or nothing.
private enum class Face { symbol, streak, none }

/// What the overlay last drew of each kind, for it to go from: a button's icon and the streak's
/// badge each stand where their own tab had them.
private class Memory {
  var button: TopCorner.Icon? = null
  var badge: TopCorner.Icon? = null
  var face = Face.none
  var hasDrawn = false
}
