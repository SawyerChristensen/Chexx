package com.owlorchard.hexchess

import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.RectF
import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.IntSize
import java.util.WeakHashMap
import kotlin.math.roundToInt

// The catalogs' art drawn small. iOS draws an image scaled down by averaging everything that falls
// under each pixel; Android samples the four nearest and skips the rest, so a 256-pixel chip drawn
// 54 pixels across, or a 700-pixel card back drawn 200, comes out broken up along every thin line.
// Halved as often as it can be and still be bigger than it's wanted — each halving is an average of
// fours — it's never drawn at less than half its size, and Android's sampling is then as good.
//
//     UIImage(named: "25Chip") drawn 18 points across        AppleImages.named("25Chip", pixels = 18 * scale)

private val halvings = WeakHashMap<Bitmap, MutableList<Bitmap>>()

/// The image of this name for drawing `pixels` wide, in the screen's pixels: the art itself, or the
/// smallest of its halvings that is still at least that wide. Null for a name the catalogs don't have.
fun AppleImages.named(name: String, pixels: Double): Bitmap? = named(name)?.reduced(pixels)

/// This picture for drawing `pixels` wide: itself, or the smallest of its halvings still that wide.
fun Bitmap.reduced(pixels: Double): Bitmap {
  if (width < 2 * pixels || width < 4 || height < 4) return this
  synchronized(halvings) {
    val chain = halvings.getOrPut(this) { mutableListOf() }
    var level = this
    var index = 0
    while (level.width >= 2 * pixels && level.width >= 4 && level.height >= 4) {
      if (index >= chain.size) chain.add(Bitmap.createScaledBitmap(level, (level.width + 1) / 2, (level.height + 1) / 2, true))
      level = chain[index]
      index += 1
    }
    return level
  }
}

/// `Image(name, …)` for art shown much smaller than it was painted — a card back, a chip, a
/// card's drawings: the same picture in the same place, drawn from the halving that suits the size
/// it's laid out at. It takes its size from its modifier alone.
@Composable
fun MipImage(
  name: String,
  modifier: Modifier = Modifier,
  contentScale: ContentScale = ContentScale.Fit,
  alignment: Alignment = Alignment.Center,
  alpha: Float = 1f,
) {
  val bitmap = remember(name, AppleStrings.language) { AppleImages.named(name) }
  if (bitmap == null) {
    Spacer(modifier)
    return
  }
  val paint = remember { Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG) }
  Spacer(
    modifier.drawBehind {
      if (size.width <= 0f || size.height <= 0f) return@drawBehind
      val art = Size(bitmap.width.toFloat(), bitmap.height.toFloat())
      val factor = contentScale.computeScaleFactor(art, size)
      val drawn = IntSize((art.width * factor.scaleX).roundToInt(), (art.height * factor.scaleY).roundToInt())
      val corner = alignment.align(drawn, IntSize(size.width.roundToInt(), size.height.roundToInt()), layoutDirection)
      val left = corner.x.toFloat()
      val top = corner.y.toFloat()
      val target = RectF(left, top, left + art.width * factor.scaleX, top + art.height * factor.scaleY)
      paint.alpha = (alpha * 255).roundToInt().coerceIn(0, 255)
      drawIntoCanvas { it.nativeCanvas.drawBitmap(bitmap.reduced((art.width * factor.scaleX).toDouble()), null, target, paint) }
    },
  )
}
