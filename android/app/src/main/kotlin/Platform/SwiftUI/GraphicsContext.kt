package com.owlorchard.hexchess

import android.graphics.Bitmap
import android.graphics.BlurMaskFilter
import android.graphics.ColorMatrix
import android.graphics.ColorSpace
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Region
import android.graphics.Shader
import androidx.compose.ui.graphics.Color
import kotlin.math.max
import kotlin.math.sqrt

/// SwiftUI's `Gradient`. `Gradient(colors = listOf(…))` spaces its colours evenly;
/// `Gradient(stops = listOf(Gradient.Stop(color, location), …))` puts each where it says.
class Gradient(val stops: List<Stop>) {
  data class Stop(val color: Color, val location: Double)

  /// Android's own packing of a colour, which is also Compose's: sixteen bits a channel where the
  /// colour space wants them, so a dark wash has more than 256 steps to band in.
  internal val colors: LongArray = LongArray(max(stops.size, 2)) { stops[minOf(it, stops.size - 1)].color.value.toLong() }
  internal val positions: FloatArray = when (stops.size) {
    1 -> floatArrayOf(0f, 1f)
    else -> {
      // Android wants them in order; SwiftUI takes them as they come and sorts.
      var last = 0f
      FloatArray(stops.size) { index ->
        last = max(last, stops[index].location.toFloat().coerceIn(0f, 1f))
        last
      }
    }
  }

  /// The colours as they come out of `grade`, the colour filters on the context that's drawing
  /// the gradient (`graded`), or as they are under none. A filter's matrix is the same sum for
  /// every point along a gradient, so putting the stops through it puts the whole of it through.
  internal fun colors(grade: FloatArray?): LongArray =
    if (grade == null) colors else LongArray(colors.size) { graded(stops[minOf(it, stops.size - 1)].color, grade) }

  /// Whether `grade` takes any of the colours out of 0...1, where a gradient's stops can't follow:
  /// Android clamps them (`GraphicsContext.gradedLayer`).
  internal fun leavesRange(grade: FloatArray): Boolean = stops.any { stop ->
    val color = through(stop.color, grade)
    (0 until 3).any { color[it] < -outOfRange || color[it] > 1 + outOfRange }
  }
}

/// A thousandth, which is nothing to an eight-bit picture: how far past 0...1 a colour is before
/// it's worth a layer to keep the rest (`Gradient.leavesRange`).
private const val outOfRange = 0.001f

/// `color` put through a colour filter's matrix (`ColorMatrix.getArray`: twenty numbers, the
/// constants out of 255) as SwiftUI puts it — red, green, blue, alpha, and nothing held to 0...1
/// on the way.
private fun through(color: Color, grade: FloatArray): FloatArray {
  val r = color.red
  val g = color.green
  val b = color.blue
  val a = color.alpha
  return FloatArray(4) { grade[it * 5] * r + grade[it * 5 + 1] * g + grade[it * 5 + 2] * b + grade[it * 5 + 3] * a + grade[it * 5 + 4] / 255f }
}

/// `color` as a context under colour filters draws it, for a paint: put through their matrix
/// with nothing held to 0...1, so a colour pushed past white is still that much brighter than
/// white when it's laid in thinly — a light of full red at half strength under a gain of 1.1 adds
/// 0.55 red, as it does in SwiftUI, not 0.5. The canvas's own colour filter
/// (`ColorMatrixColorFilter`) holds every colour to 0...1 before it's laid in, and so loses
/// exactly the part of a lift that a light is given one for. Packed in extended sRGB, which
/// carries what's out of range.
internal fun graded(color: Color, grade: FloatArray?): Long {
  if (grade == null) return color.value.toLong()
  val out = through(color, grade)
  return android.graphics.Color.pack(out[0], out[1], out[2], out[3].coerceIn(0f, 1f), extendedSrgb)
}

private val extendedSrgb = ColorSpace.get(ColorSpace.Named.EXTENDED_SRGB)

@JvmName("GradientOfColors")
fun Gradient(colors: List<Color>): Gradient {
  val last = max(colors.size - 1, 1)
  return Gradient(stops = colors.mapIndexed { index, color -> Gradient.Stop(color, index.toDouble() / last) })
}

/// What a `GraphicsContext` reads of the screen it's drawing for. A place's own entries
/// (`backdropTopIsClear` and the rest, BackdropKit) are here with the system's.
data class EnvironmentValues(
  var backdropTopIsClear: Boolean = false,
  var backdropWidening: Double = 0.0,
  var backdropTrailingIsOpen: Boolean = false,
  var backdropSidesApart: Boolean = false,
  var designScale: Double = 1.0,
  /// Pixels to a point.
  var displayScale: Double = 1.0,
)

/// SwiftUI's `GraphicsContext`, over an Android canvas: the same calls under the same names, in
/// points, so a `Canvas` drawing ported from the iOS app reads as it did.
///
///     context.fill(path, with: .color(c))            context.fill(path, with = Shading.color(c))
///     context.stroke(path, with: .color(c),          context.stroke(path, with = Shading.color(c),
///                    lineWidth: 2)                                   lineWidth = 2.0)
///     context.drawLayer { layer in … }               context.drawLayer { layer -> … }
///     context.addFilter(.blur(radius: 6))            context.addFilter(Filter.blur(radius = 6.0))
///     context.blendMode = .plusLighter               context.blendMode = BlendMode.plusLighter
///     context.rotate(by: .degrees(4))                context.rotate(by = Angle.degrees(4.0))
///     context.clip(to: path, options: .inverse)      context.clip(to = path, options = ClipOptions.inverse)
///     var copy = context                             val copy = context.copy()
///
/// One difference to watch. A Swift context is a value: `var sky = context` is a second context
/// with its own clip, transform, blend mode and filters, and a function handed one (not `inout`)
/// has a copy the caller never sees changed. This is an object: write `context.copy()` wherever
/// the Swift relies on that.
class GraphicsContext internal constructor(
  internal val canvas: android.graphics.Canvas,
  val environment: EnvironmentValues,
  /// The transform the Swift has asked for, on top of the canvas's own points-to-pixels.
  var transform: CGAffineTransform = CGAffineTransform.identity,
  private var clips: List<Clip> = emptyList(),
  private var filters: List<Filter> = emptyList(),
  var opacity: Double = 1.0,
  var blendMode: BlendMode = BlendMode.normal,
  /// The canvas's whole area in points, for a layer or a clip to be measured against.
  private val extent: CGRect,
) {
  internal class Clip(val path: android.graphics.Path, val inverse: Boolean)

  enum class BlendMode(internal val platform: android.graphics.BlendMode) {
    normal(android.graphics.BlendMode.SRC_OVER),
    multiply(android.graphics.BlendMode.MULTIPLY),
    screen(android.graphics.BlendMode.SCREEN),
    overlay(android.graphics.BlendMode.OVERLAY),
    darken(android.graphics.BlendMode.DARKEN),
    lighten(android.graphics.BlendMode.LIGHTEN),
    colorDodge(android.graphics.BlendMode.COLOR_DODGE),
    colorBurn(android.graphics.BlendMode.COLOR_BURN),
    softLight(android.graphics.BlendMode.SOFT_LIGHT),
    hardLight(android.graphics.BlendMode.HARD_LIGHT),
    difference(android.graphics.BlendMode.DIFFERENCE),
    exclusion(android.graphics.BlendMode.EXCLUSION),
    hue(android.graphics.BlendMode.HUE),
    saturation(android.graphics.BlendMode.SATURATION),
    color(android.graphics.BlendMode.COLOR),
    luminosity(android.graphics.BlendMode.LUMINOSITY),
    clear(android.graphics.BlendMode.CLEAR),
    copy(android.graphics.BlendMode.SRC),
    sourceIn(android.graphics.BlendMode.SRC_IN),
    sourceOut(android.graphics.BlendMode.SRC_OUT),
    sourceAtop(android.graphics.BlendMode.SRC_ATOP),
    destinationOver(android.graphics.BlendMode.DST_OVER),
    destinationIn(android.graphics.BlendMode.DST_IN),
    destinationOut(android.graphics.BlendMode.DST_OUT),
    destinationAtop(android.graphics.BlendMode.DST_ATOP),
    xor(android.graphics.BlendMode.XOR),
    /// Android has no darkening add; multiplying is the nearest it comes.
    plusDarker(android.graphics.BlendMode.MULTIPLY),
    plusLighter(android.graphics.BlendMode.PLUS),
  }

  enum class ClipOptions { none, inverse }

  /// What a shape is filled or stroked with.
  sealed class Shading {
    internal class Solid(val color: Color) : Shading()
    internal class Linear(val gradient: Gradient, val start: CGPoint, val end: CGPoint) : Shading()
    internal class Radial(val gradient: Gradient, val center: CGPoint, val startRadius: Double, val endRadius: Double) : Shading()
    internal class Conic(val gradient: Gradient, val center: CGPoint, val angle: Angle) : Shading()

    companion object {
      fun color(color: Color): Shading = Solid(color)

      fun linearGradient(gradient: Gradient, startPoint: CGPoint, endPoint: CGPoint): Shading = Linear(gradient, startPoint, endPoint)

      fun radialGradient(gradient: Gradient, center: CGPoint, startRadius: Double, endRadius: Double): Shading =
        Radial(gradient, center, startRadius, endRadius)

      fun conicGradient(gradient: Gradient, center: CGPoint, angle: Angle = Angle.zero): Shading = Conic(gradient, center, angle)
    }
  }

  /// What `addFilter` takes.
  sealed class Filter {
    internal class Blur(val radius: Double) : Filter()
    internal class Shadow(val color: Color, val radius: Double, val x: Double, val y: Double) : Filter()
    internal class Matrix(val matrix: ColorMatrix) : Filter()

    companion object {
      fun blur(radius: Double): Filter = Blur(radius)

      fun shadow(color: Color = Color.Black.copy(alpha = 0.33f), radius: Double, x: Double = 0.0, y: Double = 0.0): Filter = Shadow(color, radius, x, y)

      fun saturation(amount: Double): Filter = Matrix(ColorMatrix().apply { setSaturation(amount.toFloat()) })

      val grayscale: Filter get() = saturation(0.0)

      fun brightness(amount: Double): Filter {
        val shift = (amount * 255).toFloat()
        return Matrix(ColorMatrix(floatArrayOf(1f, 0f, 0f, 0f, shift, 0f, 1f, 0f, 0f, shift, 0f, 0f, 1f, 0f, shift, 0f, 0f, 0f, 1f, 0f)))
      }

      fun contrast(amount: Double): Filter {
        val scale = amount.toFloat()
        val shift = (1 - scale) * 127.5f
        return Matrix(ColorMatrix(floatArrayOf(scale, 0f, 0f, 0f, shift, 0f, scale, 0f, 0f, shift, 0f, 0f, scale, 0f, shift, 0f, 0f, 0f, 1f, 0f)))
      }

      fun colorMultiply(color: Color): Filter =
        Matrix(ColorMatrix().apply { setScale(color.red, color.green, color.blue, color.alpha) })

      /// Twenty numbers, row by row — red, green, blue, alpha, each of r g b a and a constant —
      /// the constants as fractions of full, as SwiftUI's `ColorMatrix` has them.
      fun colorMatrix(values: FloatArray): Filter {
        val scaled = values.copyOf()
        for (row in 0 until 4) scaled[row * 5 + 4] = values[row * 5 + 4] * 255f
        return Matrix(ColorMatrix(scaled))
      }
    }
  }

  /// A second context drawing to the same picture, with its own clip, transform, blend mode,
  /// opacity and filters from here on: what `var copy = context` is in the Swift.
  fun copy(): GraphicsContext = GraphicsContext(canvas, environment.copy(), transform, clips, filters, opacity, blendMode, extent)

  /// The bounds of what the clip leaves, in this context's own coordinates — the whole canvas where
  /// nothing has clipped it.
  val clipBoundingRect: CGRect
    get() {
      var bounds = extent
      for (clip in clips) {
        if (clip.inverse) continue
        val box = RectF()
        @Suppress("DEPRECATION")
        clip.path.computeBounds(box, true)
        bounds = bounds.intersection(CGRect(box.left.toDouble(), box.top.toDouble(), box.width().toDouble(), box.height().toDouble()))
      }
      return if (bounds.isNull) CGRect.zero else bounds.applying(transform.inverted())
    }

  // MARK: State

  fun translateBy(x: Double, y: Double) {
    transform = transform.translatedBy(x, y)
  }

  fun scaleBy(x: Double, y: Double) {
    transform = transform.scaledBy(x, y)
  }

  fun rotate(by: Angle) {
    transform = transform.rotated(by.radians)
  }

  fun concatenate(matrix: CGAffineTransform) {
    transform = matrix.concatenating(transform)
  }

  fun clip(to: Path, style: FillStyle = FillStyle(), options: ClipOptions = ClipOptions.none) {
    val placed = android.graphics.Path()
    to.platform.transform(transform.matrix(), placed)
    placed.fillType = if (style.eoFill) android.graphics.Path.FillType.EVEN_ODD else android.graphics.Path.FillType.WINDING
    clips = clips + Clip(if (style.antialiased) placed else hardEdged(placed), options == ClipOptions.inverse)
  }

  /// `path` cut to whole pixels, for a clip that isn't antialiased (`FillStyle(antialiased: false)`):
  /// every pixel whose middle is inside it and nothing of any other, so what's drawn through it
  /// has no soft edge. Android's canvas only clips softly, so the path is made into the outline
  /// of those pixels, whose edges all lie between pixels and have nothing to soften.
  private fun hardEdged(path: android.graphics.Path): android.graphics.Path {
    val scale = environment.displayScale.toFloat()
    if (!(scale > 0)) return path
    val pixels = android.graphics.Path()
    path.transform(Matrix().apply { setScale(scale, scale) }, pixels)
    pixels.fillType = path.fillType
    val canvas = Region(
      Math.floor(extent.minX * scale).toInt(), Math.floor(extent.minY * scale).toInt(),
      Math.ceil(extent.maxX * scale).toInt(), Math.ceil(extent.maxY * scale).toInt(),
    )
    val covered = Region()
    covered.setPath(pixels, canvas)
    val outline = covered.boundaryPath
    outline.transform(Matrix().apply { setScale(1 / scale, 1 / scale) })
    return outline
  }

  fun addFilter(filter: Filter) {
    filters = filters + filter
  }

  // MARK: Drawing

  fun fill(path: Path, with: Shading, style: FillStyle = FillStyle()) {
    val layer = gradedLayer(with)
    val paint = paint(with, inLayer = layer != null)
    paint.style = Paint.Style.FILL
    paint.isAntiAlias = style.antialiased
    val fillType = if (style.eoFill) android.graphics.Path.FillType.EVEN_ODD else android.graphics.Path.FillType.WINDING
    perform { canvas ->
      if (path.platform.fillType != fillType) path.platform.fillType = fillType
      if (layer != null) canvas.saveLayer(reach(path, paint), layer)
      canvas.drawPath(path.platform, paint)
    }
  }

  fun stroke(path: Path, with: Shading, lineWidth: Double = 1.0) = stroke(path, with, StrokeStyle(lineWidth = lineWidth))

  fun stroke(path: Path, with: Shading, style: StrokeStyle) {
    val layer = gradedLayer(with)
    val paint = paint(with, inLayer = layer != null)
    style.apply(paint)
    perform { canvas ->
      if (layer != null) canvas.saveLayer(reach(path, paint), layer)
      canvas.drawPath(path.platform, paint)
    }
  }

  /// An image stretched over `rect`.
  fun draw(image: Bitmap, rect: CGRect) {
    val paint = paint(null)
    paint.isFilterBitmap = true
    paint.maskFilter = null
    val target = RectF(rect.minX.toFloat(), rect.minY.toFloat(), rect.maxX.toFloat(), rect.maxY.toFloat())
    perform { canvas -> canvas.drawBitmap(image, null, target, paint) }
  }

  /// An image at its own size in points — a pixel to a point, as the app's art is drawn — with
  /// `anchor` of it at `at`.
  fun draw(image: Bitmap, at: CGPoint, anchor: UnitPoint = UnitPoint.center) {
    val width = image.width.toDouble()
    val height = image.height.toDouble()
    draw(image, CGRect(at.x - width * anchor.x, at.y - height * anchor.y, width, height))
  }

  /// A line or a block of text, with `anchor` of it at `at`.
  fun draw(text: ResolvedText, at: CGPoint, anchor: UnitPoint = UnitPoint.center) {
    val size = text.measure()
    val left = at.x - size.width * anchor.x
    val top = at.y - size.height * anchor.y
    val alpha = opacity
    val mode = blendMode
    perform { canvas ->
      canvas.translate(left.toFloat(), top.toFloat())
      text.draw(canvas, alpha, mode.platform)
    }
  }

  fun draw(text: CanvasText, at: CGPoint, anchor: UnitPoint = UnitPoint.center) = draw(resolve(text), at, anchor)

  fun resolve(text: CanvasText): ResolvedText = ResolvedText(text)

  /// Draws `content` into a layer of its own, then lays the layer into the picture with this
  /// context's opacity, blend mode and filters applied to it as one thing. Inside, the layer starts
  /// from this context's transform and clip, at full opacity, blending normally, unfiltered.
  fun drawLayer(content: (GraphicsContext) -> Unit) {
    val blur = blurSigma()
    if (blur > 0) return drawBlurredLayer(blur, content)
    val paint = Paint()
    paint.alpha = (opacity.coerceIn(0.0, 1.0) * 255).toInt()
    paint.blendMode = blendMode.platform
    colorFilter()?.let { paint.colorFilter = it }
    val outer = canvas.save()
    applyClips(canvas)
    canvas.saveLayer(null, paint)
    content(GraphicsContext(canvas, environment.copy(), transform, emptyList(), emptyList(), 1.0, BlendMode.normal, extent))
    canvas.restoreToCount(outer)
  }

  /// A layer blurred as a whole: drawn aside, blurred there, and laid in. Only where a blur is on
  /// this context when `drawLayer` is called — a blur added inside the layer blurs each shape drawn
  /// in it, which the shapes do themselves.
  private fun drawBlurredLayer(sigma: Double, content: (GraphicsContext) -> Unit) {
    val scale = environment.displayScale
    val bounds = clipBoundingRect.applying(transform).intersection(extent)
    if (bounds.isNull || bounds.isEmpty) return
    // Drawn small: a blur throws away the detail a full-size picture would have kept.
    val shrink = (scale / max(1.0, sigma * scale / 4)).coerceAtMost(scale)
    val width = max(1, (bounds.width * shrink).toInt() + 1)
    val height = max(1, (bounds.height * shrink).toInt() + 1)
    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    val aside = android.graphics.Canvas(bitmap)
    aside.scale(shrink.toFloat(), shrink.toFloat())
    aside.translate(-bounds.minX.toFloat(), -bounds.minY.toFloat())
    val asideEnvironment = environment.copy().also { it.displayScale = shrink }
    content(GraphicsContext(aside, asideEnvironment, transform, emptyList(), emptyList(), 1.0, BlendMode.normal, extent))
    GaussianBlur.blur(bitmap, sigma * shrink)
    val paint = Paint(Paint.FILTER_BITMAP_FLAG)
    paint.alpha = (opacity.coerceIn(0.0, 1.0) * 255).toInt()
    paint.blendMode = blendMode.platform
    colorFilter()?.let { paint.colorFilter = it }
    val outer = canvas.save()
    applyClips(canvas)
    canvas.drawBitmap(bitmap, null, RectF(bounds.minX.toFloat(), bounds.minY.toFloat(), bounds.maxX.toFloat(), bounds.maxY.toFloat()), paint)
    canvas.restoreToCount(outer)
    bitmap.recycle()
  }

  // MARK: How each stroke gets to the canvas

  /// One drawing operation under this context's clip and transform, leaving the canvas as it was:
  /// the state is the context's, not the canvas's, which is what lets a copy have its own.
  private inline fun perform(draw: (android.graphics.Canvas) -> Unit) {
    val count = canvas.save()
    applyClips(canvas)
    if (!transform.isIdentity) canvas.concat(transform.matrix())
    draw(canvas)
    canvas.restoreToCount(count)
  }

  private fun applyClips(canvas: android.graphics.Canvas) {
    for (clip in clips) {
      if (clip.inverse) canvas.clipOutPath(clip.path) else canvas.clipPath(clip.path)
    }
  }

  /// The layer a gradient is drawn in under colour filters that push its colours out of 0...1 — a
  /// light's, under a gain — or null for anything else. Android clamps a gradient's stops, so one
  /// can't carry in its own colours what a plain colour can (`graded`): it's drawn as it is into a
  /// layer the size of the shape, and the layer put through the filters as it's laid in with this
  /// context's blend mode, which comes to the same sum, unclamped.
  private fun gradedLayer(shading: Shading): Paint? {
    val gradient = when (shading) {
      is Shading.Linear -> shading.gradient
      is Shading.Radial -> shading.gradient
      is Shading.Conic -> shading.gradient
      is Shading.Solid -> return null
    }
    val matrix = colorMatrix() ?: return null
    if (!gradient.leavesRange(matrix.array)) return null
    val layer = Paint()
    layer.colorFilter = ColorMatrixColorFilter(matrix)
    layer.blendMode = blendMode.platform
    return layer
  }

  /// All that drawing `path` with `paint` can touch, in the path's own coordinates: the room a
  /// `gradedLayer` needs.
  private fun reach(path: Path, paint: Paint): RectF {
    val bounds = RectF()
    @Suppress("DEPRECATION")
    path.platform.computeBounds(bounds, true)
    val stroke = if (paint.style == Paint.Style.STROKE) paint.strokeWidth * max(1f, paint.strokeMiter) / 2 else 0f
    val margin = stroke + (blurSigma() * 3).toFloat() + 1f
    bounds.inset(-margin, -margin)
    return bounds
  }

  private fun paint(shading: Shading?, inLayer: Boolean = false): Paint {
    val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    // A colour or a gradient has its own colours put through this context's colour filters
    // (`graded`), which the canvas would clamp; an image is left to the canvas, and a gradient
    // the filters push out of range to the layer it's drawn in (`gradedLayer`).
    val grade = if (shading == null || inLayer) null else colorMatrix()?.array
    when (shading) {
      null -> Unit
      is Shading.Solid -> paint.setColor(graded(shading.color, grade))
      is Shading.Linear -> {
        paint.isDither = true
        paint.shader = android.graphics.LinearGradient(
          shading.start.x.toFloat(), shading.start.y.toFloat(), shading.end.x.toFloat(), shading.end.y.toFloat(),
          shading.gradient.colors(grade), shading.gradient.positions, Shader.TileMode.CLAMP,
        )
      }
      is Shading.Radial -> {
        paint.isDither = true
        val end = max(shading.endRadius, 0.0001)
        val start = shading.startRadius.coerceIn(0.0, end)
        // One radius is all Android 10 takes: the stops move out to where the inner one put them.
        val positions = if (start <= 0) {
          shading.gradient.positions
        } else {
          FloatArray(shading.gradient.positions.size) { ((start + shading.gradient.positions[it] * (end - start)) / end).toFloat() }
        }
        paint.shader = android.graphics.RadialGradient(
          shading.center.x.toFloat(), shading.center.y.toFloat(), end.toFloat(),
          shading.gradient.colors(grade), positions, Shader.TileMode.CLAMP,
        )
      }
      is Shading.Conic -> {
        paint.isDither = true
        val sweep = android.graphics.SweepGradient(
          shading.center.x.toFloat(), shading.center.y.toFloat(), shading.gradient.colors(grade), shading.gradient.positions,
        )
        if (shading.angle.radians != 0.0) {
          sweep.setLocalMatrix(Matrix().apply { setRotate(shading.angle.degrees.toFloat(), shading.center.x.toFloat(), shading.center.y.toFloat()) })
        }
        paint.shader = sweep
      }
    }
    if (opacity < 1) paint.alpha = (paint.alpha * opacity.coerceIn(0.0, 1.0)).toInt()
    paint.blendMode = if (inLayer) android.graphics.BlendMode.SRC_OVER else blendMode.platform
    val sigma = blurSigma()
    if (sigma > 0) paint.maskFilter = BlurMaskFilter(androidBlurRadius(sigma), BlurMaskFilter.Blur.NORMAL)
    if (shading == null) colorFilter()?.let { paint.colorFilter = it }
    for (filter in filters) {
      if (filter is Filter.Shadow) {
        paint.setShadowLayer(androidBlurRadius(filter.radius), filter.x.toFloat(), filter.y.toFloat(), filter.color.value.toLong())
      }
    }
    return paint
  }

  /// Every blur on this context as one: blurs stack by the squares of their radii.
  private fun blurSigma(): Double {
    var squares = 0.0
    for (filter in filters) if (filter is Filter.Blur) squares += filter.radius * filter.radius
    return sqrt(squares)
  }

  private fun colorFilter(): ColorMatrixColorFilter? = colorMatrix()?.let(::ColorMatrixColorFilter)

  /// Every colour filter on this context as one matrix, in the order they were added.
  private fun colorMatrix(): ColorMatrix? {
    var matrix: ColorMatrix? = null
    for (filter in filters) {
      if (filter is Filter.Matrix) matrix = matrix?.also { it.postConcat(filter.matrix) } ?: ColorMatrix(filter.matrix)
    }
    return matrix
  }

  companion object {
    /// SwiftUI's blur radius is the blur's standard deviation. Android's is not: its blurs spread
    /// by 0.57735 of the radius and half a pixel more.
    internal fun androidBlurRadius(sigma: Double): Float = max(0.01, (sigma - 0.5) / 0.57735).toFloat()

    /// A context to draw a picture of `size` points with, on a canvas already scaled so a point is
    /// a unit: `Canvas`'s, or one over a bitmap (`renderPicture`).
    fun over(canvas: android.graphics.Canvas, size: CGSize, environment: EnvironmentValues): GraphicsContext =
      GraphicsContext(canvas, environment, extent = CGRect(0.0, 0.0, size.width, size.height))
  }
}

typealias Shading = GraphicsContext.Shading
typealias Filter = GraphicsContext.Filter
typealias BlendMode = GraphicsContext.BlendMode
typealias ClipOptions = GraphicsContext.ClipOptions

/// A Gaussian blur of a bitmap in place: three passes of a box, which is near enough to one that
/// the eye can't tell. Only for a layer blurred as a whole, which is rare; a blurred shape is
/// blurred by the canvas as it's drawn.
internal object GaussianBlur {
  fun blur(bitmap: Bitmap, sigma: Double) {
    if (sigma < 0.3) return
    val width = bitmap.width
    val height = bitmap.height
    val pixels = IntArray(width * height)
    bitmap.getPixels(pixels, 0, width, 0, 0, width, height)
    // Premultiplied channels, so a transparent pixel's colour doesn't bleed into its neighbours.
    val channels = Array(4) { IntArray(width * height) }
    for (index in pixels.indices) {
      val pixel = pixels[index]
      val alpha = pixel ushr 24
      channels[0][index] = alpha
      channels[1][index] = ((pixel shr 16) and 0xFF) * alpha / 255
      channels[2][index] = ((pixel shr 8) and 0xFF) * alpha / 255
      channels[3][index] = (pixel and 0xFF) * alpha / 255
    }
    // The three boxes whose passes come nearest a Gaussian of `sigma`.
    val ideal = sqrt(12 * sigma * sigma / 3 + 1)
    var lower = ideal.toInt()
    if (lower % 2 == 0) lower -= 1
    val upper = lower + 2
    val lowerCount = Math.round((12 * sigma * sigma - 3 * lower * lower - 12 * lower - 9) / (-4.0 * lower - 4)).toInt()
    val scratch = IntArray(width * height)
    for (channel in channels) {
      for (pass in 0 until 3) {
        val radius = max(0, ((if (pass < lowerCount) lower else upper) - 1) / 2)
        if (radius == 0) continue
        boxRows(channel, scratch, width, height, radius)
        boxColumns(scratch, channel, width, height, radius)
      }
    }
    for (index in pixels.indices) {
      val alpha = channels[0][index].coerceIn(0, 255)
      if (alpha == 0) {
        pixels[index] = 0
        continue
      }
      val red = (channels[1][index] * 255 / alpha).coerceIn(0, 255)
      val green = (channels[2][index] * 255 / alpha).coerceIn(0, 255)
      val blue = (channels[3][index] * 255 / alpha).coerceIn(0, 255)
      pixels[index] = (alpha shl 24) or (red shl 16) or (green shl 8) or blue
    }
    bitmap.setPixels(pixels, 0, width, 0, 0, width, height)
  }

  private fun boxRows(source: IntArray, target: IntArray, width: Int, height: Int, radius: Int) {
    val window = radius * 2 + 1
    for (y in 0 until height) {
      val row = y * width
      var sum = 0
      for (x in -radius..radius) sum += source[row + x.coerceIn(0, width - 1)]
      for (x in 0 until width) {
        target[row + x] = sum / window
        sum += source[row + (x + radius + 1).coerceAtMost(width - 1)] - source[row + (x - radius).coerceAtLeast(0)]
      }
    }
  }

  private fun boxColumns(source: IntArray, target: IntArray, width: Int, height: Int, radius: Int) {
    val window = radius * 2 + 1
    for (x in 0 until width) {
      var sum = 0
      for (y in -radius..radius) sum += source[y.coerceIn(0, height - 1) * width + x]
      for (y in 0 until height) {
        target[y * width + x] = sum / window
        sum += source[(y + radius + 1).coerceAtMost(height - 1) * width + x] - source[(y - radius).coerceAtLeast(0) * width + x]
      }
    }
  }
}
