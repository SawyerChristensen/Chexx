package com.owlorchard.hexchess

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.graphics.vector.VectorGroup
import androidx.compose.ui.graphics.vector.VectorPath
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import kotlin.math.max
import kotlin.math.min

// ANDROID: no Swift original. Every icon in the app is one of Google's Material icons
// (`Symbols.vector`), which are Google's to give (Apache 2.0). None is Apple's and none is drawn
// after one of Apple's SF Symbols (Sawyer, December 2026): Apple licenses its symbols, and
// pictures much like them, for apps on its own devices alone.

/// One of Google's Material icons, by the name the Swift asks for (`Symbols.vector`), sized by
/// what is drawn and not by the square it comes in: its ink is `reach` points along its longer
/// side, and the icon takes no room round that, so whoever lays it out places the drawing itself.
/// An icon Material turns round where the reading runs right to left is turned round here. A
/// name with no icon takes no room.
@Composable
fun InkedSymbol(name: String, reach: Double, modifier: Modifier = Modifier, color: Color = LocalContentColor.current) {
  val inked = Inked.named(name)
  val extent = Inked.extent(name, reach)
  val turns = inked?.mirrors == true && LocalLayoutDirection.current == LayoutDirection.Rtl
  // Drawn solid and then made as faint as the colour is, so that pieces that overlap are no
  // darker where they do.
  val solid = color.copy(alpha = 1f)
  val faint = if (color.alpha < 1f) Modifier.graphicsLayer { alpha = color.alpha } else Modifier
  Canvas(modifier.size(extent.width.dp, extent.height.dp).then(faint)) {
    if (inked == null) return@Canvas
    if (turns) scale(scaleX = -1f, scaleY = 1f) { fill(inked, solid) } else fill(inked, solid)
  }
}

/// One of Material's icons, drawn as large as fits the canvas by its ink.
fun DrawScope.fill(inked: Inked, color: Color) {
  val fit = min(size.width / inked.bounds.width, size.height / inked.bounds.height)
  withTransform({
    translate((size.width - inked.bounds.width * fit) / 2, (size.height - inked.bounds.height * fit) / 2)
    scale(fit, fit, pivot = Offset.Zero)
    translate(-inked.bounds.left, -inked.bounds.top)
  }) {
    for (piece in inked.pieces) drawPath(piece, color)
  }
}

/// The outlines of one of Material's icons and the room its ink takes in its 24-unit square.
class Inked private constructor(vector: ImageVector) {
  val pieces: List<Path>
  val bounds: Rect

  /// Whether Material turns it round where the reading runs right to left: a way back, a list.
  val mirrors: Boolean = vector.autoMirror

  init {
    val found = ArrayList<Path>()
    fun gather(group: VectorGroup) {
      for (node in group) {
        when (node) {
          is VectorGroup -> gather(node)
          is VectorPath -> if (node.fill != null) {
            found.add(PathParser().addPathNodes(node.pathData).toPath().apply { fillType = node.pathFillType })
          }
        }
      }
    }
    gather(vector.root)
    pieces = found
    var all = Rect.Zero
    for ((index, piece) in found.withIndex()) {
      val own = piece.getBounds()
      all = if (index == 0) own else Rect(min(all.left, own.left), min(all.top, own.top), max(all.right, own.right), max(all.bottom, own.bottom))
    }
    bounds = if (all.width > 0 && all.height > 0) all else Rect(0f, 0f, vector.viewportWidth, vector.viewportHeight)
  }

  companion object {
    private val made = HashMap<String, Inked>()

    /// Made once for each name.
    fun of(name: String, vector: ImageVector): Inked = synchronized(made) { made.getOrPut(name) { Inked(vector) } }

    /// The icon that stands for `name`, or null where none does.
    fun named(name: String): Inked? = Symbols.vector(name)?.let { of(name, it) }

    /// The room `name`'s ink takes when its longer side is `reach`: nothing, for a name with no icon.
    fun extent(name: String, reach: Double): Size {
      val ink = named(name)?.bounds ?: return Size.Zero
      val unit = reach.toFloat() / max(ink.width, ink.height)
      return Size(ink.width * unit, ink.height * unit)
    }
  }
}
