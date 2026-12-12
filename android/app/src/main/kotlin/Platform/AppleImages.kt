package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import org.json.JSONObject

/// The iOS app's asset catalogs, as the build wrote them out (assets/apple/images): every image by
/// the name the Swift asks for it by, in the language the phone is in where the catalog has one.
///
///     Image("cardBackRed").resizable().scaledToFit()     Image("cardBackRed", modifier, contentScale = ContentScale.Fit)
///     UIImage(named: "feltTile")                         AppleImages.named("feltTile")
///     Color("winYellow")                                 AppleImages.color("winYellow")
///
/// The art is a pixel to a point (the catalogs hold one size of each), so a picture's `width` and
/// `height` are its size in points as the Swift reads `image.size`.
object AppleImages {
  private val index: Index by lazy { Index() }
  private val cache = HashMap<String, Bitmap?>()

  private class Index {
    val names = HashMap<String, String>()
    /// The pictures a few image sets show in dark mode instead (`luminosity: dark`).
    val dark = HashMap<String, String>()
    val localized = HashMap<String, Map<String, String>>()
    val colors = HashMap<String, Color>()

    init {
      try {
        val assets = Platform.context.assets
        val json = JSONObject(assets.open("apple/images.json").bufferedReader().use { it.readText() })
        val plain = json.getJSONObject("names")
        for (name in plain.keys()) names[name] = plain.getString(name)
        json.optJSONObject("dark")?.let { inDark -> for (name in inDark.keys()) dark[name] = inDark.getString(name) }
        val byLocale = json.getJSONObject("localized")
        for (name in byLocale.keys()) {
          val files = byLocale.getJSONObject(name)
          localized[name] = files.keys().asSequence().associateWith { files.getString(it) }
        }
        val palette = JSONObject(assets.open("apple/colors.json").bufferedReader().use { it.readText() })
        for (name in palette.keys()) {
          val c = palette.getJSONArray(name)
          colors[name] = Color(c.getDouble(0).toFloat(), c.getDouble(1).toFloat(), c.getDouble(2).toFloat(), c.getDouble(3).toFloat())
        }
      } catch (_: Exception) {
        // No catalog: every name comes back as nothing, as a missing asset does on iOS.
      }
    }
  }

  /// Whether the catalogs hold an image of this name.
  fun has(name: String): Boolean = index.names.containsKey(name)

  /// The image of this name, decoded once and kept. Null for a name the catalogs don't have.
  /// `dark` asks for the set's dark mode picture, where it has one, as the asset catalog gives it
  /// to a view in dark mode.
  fun named(name: String, dark: Boolean = false): Bitmap? {
    if (!Platform.isInstalled) return null
    val language = AppleStrings.language
    val file = (if (dark) index.dark[name] else null)
      ?: index.localized[name]?.let { it[language] ?: it[language.substringBefore('-')] } ?: index.names[name] ?: return null
    synchronized(cache) {
      if (cache.containsKey(file)) return cache[file]
    }
    val bitmap = try {
      Platform.context.assets.open("apple/images/$file").use { BitmapFactory.decodeStream(it) }
    } catch (_: Exception) {
      null
    }
    synchronized(cache) { cache[file] = bitmap }
    return bitmap
  }

  private val sizes = HashMap<String, CGSize?>()

  /// The image's size, in points, read from its file without decoding the picture: what the Swift
  /// asks of `UIImage(named:)?.size` to lay something out by a drawing's proportions. Null for a
  /// name the catalogs don't have.
  fun size(name: String): CGSize? {
    if (!Platform.isInstalled) return null
    val language = AppleStrings.language
    val file = index.localized[name]?.let { it[language] ?: it[language.substringBefore('-')] } ?: index.names[name] ?: return null
    synchronized(sizes) {
      if (sizes.containsKey(file)) return sizes[file]
    }
    val size = try {
      val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
      Platform.context.assets.open("apple/images/$file").use { BitmapFactory.decodeStream(it, null, bounds) }
      if (bounds.outWidth > 0 && bounds.outHeight > 0) CGSize(bounds.outWidth.toDouble(), bounds.outHeight.toDouble()) else null
    } catch (_: Exception) {
      null
    }
    synchronized(sizes) { sizes[file] = size }
    return size
  }

  /// A colour set from the catalogs. Magenta for a name they don't have, to be seen.
  fun color(name: String): Color = index.colors[name] ?: Color.Magenta
}

/// SwiftUI's `Image("name")`, resizable: the catalog's image of that name, filling the frame its
/// modifier gives it the way `contentScale` says. Nothing at all for a name the catalogs don't have.
/// `template` draws it in that colour alone, as `.renderingMode(.template).foregroundStyle(…)` does.
@Composable
fun Image(
  name: String,
  modifier: Modifier = Modifier,
  contentScale: ContentScale = ContentScale.Fit,
  alignment: Alignment = Alignment.Center,
  alpha: Float = 1f,
  template: Color? = null,
) {
  // ANDROID: the asset catalog picks a set's dark mode picture by itself on iOS.
  val dark = isSystemInDarkTheme()
  val bitmap = remember(name, AppleStrings.language, dark) { AppleImages.named(name, dark = dark)?.asImageBitmap() }
  if (bitmap == null) {
    Spacer(modifier)
  } else {
    androidx.compose.foundation.Image(
      bitmap, contentDescription = null, modifier = modifier, alignment = alignment, contentScale = contentScale, alpha = alpha,
      colorFilter = template?.let { ColorFilter.tint(it) }, filterQuality = FilterQuality.High,
    )
  }
}
