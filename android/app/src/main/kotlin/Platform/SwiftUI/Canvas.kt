package com.owlorchard.hexchess

import android.graphics.Bitmap
import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.platform.LocalDensity
import kotlin.math.ceil
import kotlin.math.max

/// What a `Canvas` hands the contexts it makes (`context.environment`): set with
/// `CompositionLocalProvider(LocalCanvasEnvironment provides …)` where the Swift says
/// `.environment(\.backdropTopIsClear, …)`.
val LocalCanvasEnvironment = compositionLocalOf { EnvironmentValues() }

/// SwiftUI's `Canvas`: a view drawn by `renderer`, in points, each time it needs drawing.
///
///     Canvas { context, size in … }        Canvas(modifier) { context, size -> … }
///
/// Any Compose state `renderer` reads — the clock among them (`rememberTimeline`) — draws it again
/// when it changes, and nothing else: no recomposition, no layout.
///
/// As in SwiftUI, a canvas is a picture of its own, laid over whatever is behind it: a blend mode
/// used in it (a glow's `plusLighter`, a `destinationOut`) works on what the canvas itself has
/// drawn and never on the views under it, and nothing it draws shows outside its bounds. So light
/// added in one canvas over another's picture lies over that picture; it isn't added to it. And
/// being a layer of its own, drawing it again draws nothing else again.
@Composable
fun Canvas(modifier: Modifier = Modifier, renderer: (context: GraphicsContext, size: CGSize) -> Unit) {
  val density = LocalDensity.current.density
  val environment = LocalCanvasEnvironment.current
  Spacer(
    modifier.graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawBehind {
      drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        val count = native.save()
        native.scale(density, density)
        val points = CGSize((size.width / density).toDouble(), (size.height / density).toDouble())
        renderer(GraphicsContext.over(native, points, environment.copy(displayScale = density.toDouble())), points)
        native.restoreToCount(count)
      }
    },
  )
}

/// A picture `size` points across, drawn once by `renderer` at `scale` pixels to a point: for
/// what never moves, drawn off the main thread and shown as an image from then on.
fun renderPicture(size: CGSize, scale: Double, environment: EnvironmentValues = EnvironmentValues(), renderer: (GraphicsContext, CGSize) -> Unit): Bitmap {
  val bitmap = Bitmap.createBitmap(max(1, ceil(size.width * scale).toInt()), max(1, ceil(size.height * scale).toInt()), Bitmap.Config.ARGB_8888)
  val canvas = android.graphics.Canvas(bitmap)
  canvas.scale(scale.toFloat(), scale.toFloat())
  renderer(GraphicsContext.over(canvas, size, environment.copy(displayScale = scale)), size)
  return bitmap
}

/// SwiftUI's `TimelineView(.animation)`: the time, in seconds, moving on every frame while
/// `paused` is false — or no oftener than `minimumInterval` apart, for a clock that needn't run at
/// the screen's rate (`.animation(minimumInterval: 1 / 30)`). Seconds since 1970, as
/// `timeline.date.timeIntervalSince1970` is, and as `Date.now` is elsewhere in the app.
///
/// Read the value where it's drawn — inside a `Canvas`'s renderer, or a `graphicsLayer` block —
/// and only that is redone each frame.
@Composable
fun rememberTimeline(minimumInterval: Double = 0.0, paused: Boolean = false): State<Double> {
  val time = remember { mutableDoubleStateOf(System.currentTimeMillis() / 1000.0) }
  LaunchedEffect(minimumInterval, paused) {
    if (paused) return@LaunchedEffect
    var last = 0L
    while (true) {
      withFrameNanos { nanos ->
        if (minimumInterval <= 0 || nanos - last >= minimumInterval * 1e9 - 2_000_000) {
          last = nanos
          time.doubleValue = System.currentTimeMillis() / 1000.0
        }
      }
    }
  }
  return time
}
