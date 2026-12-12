package com.owlorchard.hexchess

import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEvent
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.PointerId
import androidx.compose.ui.input.pointer.util.VelocityTracker
import androidx.compose.ui.node.ModifierNodeElement
import androidx.compose.ui.node.PointerInputModifierNode
import androidx.compose.ui.node.requireDensity
import androidx.compose.ui.unit.IntSize

/// SwiftUI's `.gesture(DragGesture(minimumDistance:))` with `.onChanged` and `.onEnded`, as the
/// home screen's fans use it:
///
///     .gesture(DragGesture(minimumDistance: 8)
///         .onChanged { value in … value.translation.width … }
///         .onEnded { value in … value.predictedEndTranslation.width … })
///
///     .dragGesture(minimumDistance = 8.0,
///                  onChanged = { translation -> … translation.width … },
///                  onEnded = { translation, predictedEndTranslation -> … })
///
/// Points. The translation is from where the finger went down, as SwiftUI's is, and the end a flick
/// predicts is the felt's swipe's (`feltSwipeGesture`): the translation plus a quarter of a second at
/// the speed it let go at. Once it's a drag, what the finger went down on is told it isn't a tap.
///
/// SwiftUI hands a gesture whatever lands on the view's content, wherever that stands. Compose hands a
/// finger only to what it lands inside of, so a fan standing up out of a frame of no height (`fan`)
/// would never be dragged; this node asks for what lands on its children outside it as well
/// (`interceptOutOfBoundsChildEvents`).
fun Modifier.dragGesture(
  minimumDistance: Double = 10.0,
  onChanged: (translation: CGSize) -> Unit,
  onEnded: (translation: CGSize, predictedEndTranslation: CGSize) -> Unit,
): Modifier = this then DragGestureElement(minimumDistance, onChanged, onEnded)

private data class DragGestureElement(
  val minimumDistance: Double,
  val onChanged: (CGSize) -> Unit,
  val onEnded: (CGSize, CGSize) -> Unit,
) : ModifierNodeElement<DragGestureNode>() {
  override fun create() = DragGestureNode(minimumDistance, onChanged, onEnded)
  override fun update(node: DragGestureNode) {
    node.minimumDistance = minimumDistance
    node.onChanged = onChanged
    node.onEnded = onEnded
  }
}

private class DragGestureNode(
  var minimumDistance: Double,
  var onChanged: (CGSize) -> Unit,
  var onEnded: (CGSize, CGSize) -> Unit,
) : Modifier.Node(), PointerInputModifierNode {
  private var finger: PointerId? = null
  private var origin = Offset.Zero
  private var recognised = false
  private val tracker = VelocityTracker()

  override fun interceptOutOfBoundsChildEvents(): Boolean = true

  override fun onPointerEvent(pointerEvent: PointerEvent, pass: PointerEventPass, bounds: IntSize) {
    if (pass != PointerEventPass.Main) return
    val density = requireDensity().density.toDouble()
    for (change in pointerEvent.changes) {
      if (finger == null && change.pressed && !change.previousPressed) {
        finger = change.id
        origin = change.position
        recognised = false
        tracker.resetTracking()
        tracker.addPosition(change.uptimeMillis, change.position)
        continue
      }
      if (change.id != finger) continue
      tracker.addPosition(change.uptimeMillis, change.position)
      if (!recognised && (change.position - origin).getDistance() >= (minimumDistance * density).toFloat()) recognised = true
      val translation = CGSize((change.position.x - origin.x) / density, (change.position.y - origin.y) / density)
      if (change.pressed) {
        if (!recognised) continue
        change.consume()
        onChanged(translation)
      } else {
        if (recognised) {
          val velocity = tracker.calculateVelocity()
          onEnded(
            translation,
            CGSize(translation.width + velocity.x / density * 0.25, translation.height + velocity.y / density * 0.25),
          )
        }
        finger = null
        recognised = false
      }
    }
  }

  override fun onCancelPointerInput() {
    finger = null
    recognised = false
  }
}
