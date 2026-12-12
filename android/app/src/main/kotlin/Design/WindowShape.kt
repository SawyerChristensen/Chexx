package com.owlorchard.hexchess

import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker

/// How much room a window has one way, as Android's own size classes count it: across, under 600 dp
/// is `compact` (a phone upright), under 840 `medium` (a foldable open, a small tablet upright),
/// the rest `expanded`; up and down, under 480 dp is `compact` (a phone on its side), under 900
/// `medium`, the rest `expanded`.
enum class WindowClass {
  compact, medium, expanded;

  companion object {
    fun ofWidth(dp: Float): WindowClass = if (dp < 600) compact else if (dp < 840) medium else expanded
    fun ofHeight(dp: Float): WindowClass = if (dp < 480) compact else if (dp < 900) medium else expanded
  }
}

/// Where the window's screen folds, from `androidx.window`'s `FoldingFeature`: there for as long as
/// the window lies across a hinge, flat too. The iPhone Duo's `reservedRegions(kind: .division)`,
/// which is only there while it is partly open: that is `isHalfOpen` here (`divides`).
data class Fold(
  /// The fold runs down the window, so its halves are side by side, as a book's pages; otherwise
  /// one is above the other, as a laptop's.
  val isVertical: Boolean,
  /// Partly open: held like a book, or stood like a laptop. Not flat.
  val isHalfOpen: Boolean,
  /// The fold's band in the window, in dp from its top left corner. A fold with no hinge to see
  /// has no width (or no height): keep a margin of your own either side of it.
  val boundsDp: Rect,
  /// The hinge itself hides part of the window (a device of two screens), flat or not.
  val isSeparating: Boolean = false,
) {
  /// Nothing belongs on the fold: the window is two halves, either side of `boundsDp`.
  val divides: Boolean get() = isHalfOpen || isSeparating
}

/// The window the app is drawn in: its size in dp, bars and all (the app draws edge to edge), and
/// its fold, if its screen has one. `LocalWindowShape.current` anywhere inside `ReadsWindowShape`.
///
/// One layout engine for every window (PORTING.md §4): a phone upright (`isCompact`), a phone on
/// its side, a foldable closed (a phone), open flat or like a book (about 600 to 840 dp across:
/// the iPhone Duo open), half open like a laptop (`foldSplitsTopAndBottom`), and a tablet.
data class WindowShape(
  val widthDp: Float,
  val heightDp: Float,
  val widthClass: WindowClass = WindowClass.ofWidth(widthDp),
  val heightClass: WindowClass = WindowClass.ofHeight(heightDp),
  val fold: Fold? = null,
) {
  val width: Dp get() = widthDp.dp
  val height: Dp get() = heightDp.dp

  /// A phone upright, or a foldable closed: one column, the bar along the bottom.
  val isCompact: Boolean get() = widthClass == WindowClass.compact && heightDp >= widthDp

  /// Wider than tall: the board with a panel or a column beside it (`BoardPageArrangement`), as an
  /// iPad on its side, an iPhone Duo open, or a phone on its side.
  val isWide: Boolean get() = widthDp > heightDp

  /// The tabs are a `NavigationRail` down the side, not a bar along the bottom: where the window is
  /// 600 dp across or more (a foldable open, a tablet: the iPhone Duo's rail), or a phone lies on
  /// its side, which has no height to spare for a bar.
  val usesRail: Boolean get() = widthDp >= 600 || (heightClass == WindowClass.compact && widthDp > heightDp)

  /// Half open like a laptop: the fold runs across, with the board on the half above it and the
  /// rest on the half below.
  val foldSplitsTopAndBottom: Boolean get() = fold?.let { it.divides && !it.isVertical } ?: false

  /// Half open like a book: the fold runs down, with a half either side of it.
  val foldSplitsSideBySide: Boolean get() = fold?.let { it.divides && it.isVertical } ?: false

  /// The band to keep clear where the window is two halves, in dp; nil where it is one space.
  val foldBand: Rect? get() = fold?.takeIf { it.divides }?.boundsDp
}

/// A phone upright until `ReadsWindowShape` says otherwise (a `@Preview` of one view).
val LocalWindowShape = staticCompositionLocalOf { WindowShape(widthDp = 412f, heightDp = 915f) }

/// Keeps `LocalWindowShape` current for `content`: the size from the room this is given (the whole
/// window, on `HexChessApp`), the fold from `androidx.window`, both as they change (a turn, a fold,
/// a window made narrower beside another app). `pretend` stands in for the fold in a `@Preview`,
/// which has no activity to ask.
@Composable
fun ReadsWindowShape(pretend: Fold? = null, content: @Composable () -> Unit) {
  val activity = LocalActivity.current
  val density = LocalDensity.current
  var feature by remember { mutableStateOf<FoldingFeature?>(null) }
  if (activity != null) {
    LaunchedEffect(activity) {
      WindowInfoTracker.getOrCreate(activity).windowLayoutInfo(activity).collect { info ->
        feature = info.displayFeatures.filterIsInstance<FoldingFeature>().firstOrNull()
      }
    }
  }
  BoxWithConstraints(Modifier.fillMaxSize()) {
    val fold = pretend ?: feature?.let { feature ->
      val bounds = feature.bounds
      val scale = density.density
      Fold(
        isVertical = feature.orientation == FoldingFeature.Orientation.VERTICAL,
        isHalfOpen = feature.state == FoldingFeature.State.HALF_OPENED,
        boundsDp = Rect(bounds.left / scale, bounds.top / scale, bounds.right / scale, bounds.bottom / scale),
        isSeparating = feature.isSeparating,
      )
    }
    val shape = WindowShape(widthDp = maxWidth.value, heightDp = maxHeight.value, fold = fold)
    CompositionLocalProvider(LocalWindowShape provides shape, content = content)
  }
}
