package com.owlorchard.hexchess

import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.LayoutCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalDensity

/// SwiftUI's named coordinate spaces: one view names itself, and a view anywhere under it reads its
/// own frame in that view's points.
///
///     .coordinateSpace(.named(PlayerChipStack.homeSpace))     Modifier.coordinateSpace(PlayerChipStack.homeSpace)
///
///     .onGeometryChange(for: CGRect.self) {                   Modifier.onGeometryChange(inSpace = PlayerChipStack.homeSpace) { frame ->
///         $0.frame(in: .named(PlayerChipStack.homeSpace))       …
///     } action: { frame in … }                                }
///
/// A name stands for the last view laid out under it, where SwiftUI looks for the nearest one up
/// the tree: the app gives each of its names to one view at a time.
///
/// ViewPlacement.kt's `NamedCoordinateSpace` is the same thing held as an object, for a screen
/// whose pieces all have it to hand (`PlayView`'s own extensions). This is for a view that only
/// knows the name, as the Swift's do: the Quick Play table measures its pile and hand in
/// `PlayerChipStack.homeSpace`, which `PlayView` names both ways on the one view. A frame is told once there's a
/// view of that name to measure it against, and again whenever it moves within it; one in a space
/// that has moved while it held still is told the next time it's laid out.
object CoordinateSpaces {
  private val named = mutableStateMapOf<String, LayoutCoordinates>()

  /// The view named `name`, as last laid out: read in a composition, that composition is redone
  /// when it changes hands.
  operator fun get(name: String): LayoutCoordinates? = named[name]

  internal fun name(name: String, coordinates: LayoutCoordinates) {
    if (named[name] !== coordinates) named[name] = coordinates
  }

  /// `child`'s frame in `space`, in points; nil while either is off the screen.
  ///
  /// The box round its corners, not `localBoundingBoxOf`, which hands back `Rect.Zero` — the
  /// space's own corner — for a view with no size, where SwiftUI keeps its place: a bare point
  /// marking a spot (the empty pot's, `PotChipSite`) is still where it stands.
  fun frame(child: LayoutCoordinates, space: LayoutCoordinates, pixelsPerPoint: Double): CGRect? {
    if (!child.isAttached || !space.isAttached) return null
    val width = child.size.width.toFloat()
    val height = child.size.height.toFloat()
    val corners = listOf(Offset.Zero, Offset(width, 0f), Offset(0f, height), Offset(width, height))
      .map { space.localPositionOf(child, it) }
    val left = corners.minOf { it.x }
    val top = corners.minOf { it.y }
    return CGRect(
      x = left / pixelsPerPoint, y = top / pixelsPerPoint,
      width = (corners.maxOf { it.x } - left) / pixelsPerPoint, height = (corners.maxOf { it.y } - top) / pixelsPerPoint,
    )
  }
}

/// `.coordinateSpace(.named(name))`: names this view's space `name`, for the views under it to
/// measure themselves in.
fun Modifier.coordinateSpace(name: String): Modifier = onGloballyPositioned { CoordinateSpaces.name(name, it) }

/// `onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { … }`: `action` with
/// this view's frame in the space named `inSpace`, in points, whenever it changes.
fun Modifier.onGeometryChange(inSpace: String, action: (CGRect) -> Unit): Modifier = composed {
  val space = CoordinateSpaces[inSpace]
  val pixelsPerPoint = LocalDensity.current.density.toDouble()
  val told = rememberUpdatedState(action)
  val held = remember { GeometryHeld() }
  // The space named after this was laid out: told now, rather than the next time this moves.
  LaunchedEffect(space, pixelsPerPoint) { held.tell(space, pixelsPerPoint, told.value) }
  onGloballyPositioned {
    held.coordinates = it
    held.tell(space, pixelsPerPoint, told.value)
  }
}

private class GeometryHeld {
  var coordinates: LayoutCoordinates? = null
  var told: CGRect? = null

  fun tell(space: LayoutCoordinates?, pixelsPerPoint: Double, action: (CGRect) -> Unit) {
    val child = coordinates ?: return
    val frame = CoordinateSpaces.frame(child = child, space = space ?: return, pixelsPerPoint = pixelsPerPoint) ?: return
    if (frame == told) return
    told = frame
    action(frame)
  }
}
