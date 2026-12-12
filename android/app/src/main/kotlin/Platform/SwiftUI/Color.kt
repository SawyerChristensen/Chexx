package com.owlorchard.hexchess

import androidx.compose.ui.graphics.Color

// SwiftUI's ways of making a colour, on Compose's `Color`, in the Doubles the Swift is written in.
//
//     Color(red: 0.98, green: 0.78, blue: 0.29)     Color(red = 0.98, green = 0.78, blue = 0.29)
//     Color(white: 0.2)                             Color(white = 0.2)
//     Color(hue: h, saturation: s, brightness: b)   Color.hsb(h, s, b)
//     .white.opacity(0.4)                           Color.white.opacity(0.4)
//     .clear                                        Color.clear

fun Color(red: Double, green: Double, blue: Double, opacity: Double = 1.0): Color =
  Color(red.toFloat().coerceIn(0f, 1f), green.toFloat().coerceIn(0f, 1f), blue.toFloat().coerceIn(0f, 1f), opacity.toFloat().coerceIn(0f, 1f))

fun Color(white: Double, opacity: Double = 1.0): Color = Color(red = white, green = white, blue = white, opacity = opacity)

fun Color.Companion.hsb(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1.0): Color =
  hsv(((hue % 1 + 1) % 1 * 360).toFloat(), saturation.toFloat().coerceIn(0f, 1f), brightness.toFloat().coerceIn(0f, 1f), opacity.toFloat().coerceIn(0f, 1f))

/// SwiftUI's `opacity(_:)`: this colour, that much of as opaque as it was.
fun Color.opacity(opacity: Double): Color = copy(alpha = (alpha * opacity).toFloat().coerceIn(0f, 1f))

/// SwiftUI's `mix(with:by:)`. Left to itself it mixes in a perceptual space — OKLab — and not
/// channel by channel, so a colour mixed with black comes out darker than its channels scaled, and
/// one mixed with white a little cooler. Each colour counts for as much as it's opaque, so mixing
/// with `clear` thins a colour without greying it, and `by` isn't held to 0...1, as SwiftUI's isn't.
fun Color.mix(with: Color, by: Double): Color {
  val mine = (1 - by) * alpha
  val theirs = by * with.alpha
  val opacity = mine + theirs
  val from = Oklab.from(this)
  val to = Oklab.from(with)
  // Nothing of either to weigh them by: mixed as they stand.
  val share = if (opacity != 0.0) theirs / opacity else by
  return Oklab.color(
    from[0] + (to[0] - from[0]) * share, from[1] + (to[1] - from[1]) * share, from[2] + (to[2] - from[2]) * share,
    opacity,
  )
}

/// A gradient as a SwiftUI *view* draws one — `LinearGradient(colors:…)`, `RadialGradient` or
/// `AngularGradient` filling a shape or a background — which mixes its colours in the perceptual
/// space `mix(with:by:)` does, where a `GraphicsContext`'s own shading (`.linearGradient(…)` in a
/// `Canvas`) mixes them channel by channel, as Android does: between red and blue a view passes
/// through a soft violet, a canvas through a dull purple. For a view's gradient ported to a canvas:
///
///     Circle().fill(LinearGradient(colors: [a, b], …))    Shading.linearGradient(Gradient(colors = listOf(a, b)).perceptual(), …)
///
/// The same gradient with `steps` stops to each stretch between two of its own, each mixed the
/// view's way, so Android's interpolation between them keeps to the curve.
fun Gradient.perceptual(steps: Int = 8): Gradient {
  if (stops.size < 2 || steps < 2) return this
  val fine = ArrayList<Gradient.Stop>((stops.size - 1) * steps + 1)
  for (index in 0 until stops.size - 1) {
    val from = stops[index]
    val to = stops[index + 1]
    for (step in 0 until steps) {
      val t = step.toDouble() / steps
      fine.add(Gradient.Stop(from.color.mix(with = to.color, by = t), from.location + (to.location - from.location) * t))
    }
  }
  fine.add(stops.last())
  return Gradient(stops = fine)
}

/// Björn Ottosson's OKLab, to and from sRGB: the space SwiftUI mixes colours in (`mix(with:by:)`).
private object Oklab {
  private fun linear(channel: Float): Double {
    val c = channel.toDouble()
    return if (c <= 0.04045) c / 12.92 else Math.pow((c + 0.055) / 1.055, 2.4)
  }

  private fun encoded(channel: Double): Double {
    val c = channel.coerceIn(0.0, 1.0)
    return if (c <= 0.0031308) 12.92 * c else 1.055 * Math.pow(c, 1 / 2.4) - 0.055
  }

  fun from(color: Color): DoubleArray {
    val srgb = color.convert(androidx.compose.ui.graphics.colorspace.ColorSpaces.Srgb)
    val r = linear(srgb.red)
    val g = linear(srgb.green)
    val b = linear(srgb.blue)
    val l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
    val m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
    val s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
    return doubleArrayOf(
      0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
      1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
      0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
    )
  }

  fun color(lightness: Double, a: Double, b: Double, opacity: Double): Color {
    val l = lightness + 0.3963377774 * a + 0.2158037573 * b
    val m = lightness - 0.1055613458 * a - 0.0638541728 * b
    val s = lightness - 0.0894841775 * a - 1.2914855480 * b
    val l3 = l * l * l
    val m3 = m * m * m
    val s3 = s * s * s
    return Color(
      red = encoded(4.0767416621 * l3 - 3.3077115913 * m3 + 0.2309699292 * s3),
      green = encoded(-1.2684380046 * l3 + 2.6097574011 * m3 - 0.3413193965 * s3),
      blue = encoded(-0.0041960863 * l3 - 0.7034186147 * m3 + 1.7076147010 * s3),
      opacity = opacity,
    )
  }
}

val Color.Companion.white: Color get() = White
val Color.Companion.black: Color get() = Black
val Color.Companion.clear: Color get() = Color(0f, 0f, 0f, 0f)

// The system's colours as iOS draws them in Dark, which is how the app is always drawn.
val Color.Companion.red: Color get() = Color(0xFFFF453A)
val Color.Companion.orange: Color get() = Color(0xFFFF9F0A)
val Color.Companion.yellow: Color get() = Color(0xFFFFD60A)
val Color.Companion.green: Color get() = Color(0xFF30D158)
val Color.Companion.mint: Color get() = Color(0xFF63E6E2)
val Color.Companion.teal: Color get() = Color(0xFF40C8E0)
val Color.Companion.cyan: Color get() = Color(0xFF64D2FF)
val Color.Companion.blue: Color get() = Color(0xFF0A84FF)
val Color.Companion.indigo: Color get() = Color(0xFF5E5CE6)
val Color.Companion.purple: Color get() = Color(0xFFBF5AF2)
val Color.Companion.pink: Color get() = Color(0xFFFF375F)
val Color.Companion.brown: Color get() = Color(0xFFAC8E68)
val Color.Companion.gray: Color get() = Color(0xFF8E8E93)
/// Words on a dark screen: white, and SwiftUI's fainter steps of it.
val Color.Companion.primary: Color get() = White
val Color.Companion.secondary: Color get() = Color(0x99EBEBF5)
val Color.Companion.tertiary: Color get() = Color(0x4DEBEBF5)
val Color.Companion.quaternary: Color get() = Color(0x2EEBEBF5)
