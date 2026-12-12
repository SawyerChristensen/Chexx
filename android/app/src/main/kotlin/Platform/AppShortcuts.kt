package com.owlorchard.hexchess

import android.content.pm.ShortcutInfo
import android.content.pm.ShortcutManager
import android.graphics.Bitmap
import android.graphics.Paint
import android.graphics.drawable.Icon
import android.util.Log
import androidx.compose.ui.graphics.toArgb
import androidx.core.graphics.PathParser
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/// The shortcuts on the launcher's icon, shown when it is held: the iPhone's Home Screen quick
/// actions (`UIApplicationShortcutItems` in its `Info.plist`), with the same types, titles and
/// order. A tap starts the window with the shortcut's `QuickAction` as its intent's action
/// (`AppDelegate.open`).
///
/// ANDROID: they are handed to the launcher each time the window is made (`ShortcutManager`'s
/// dynamic shortcuts), not written in `res/xml/shortcuts.xml`, for two reasons. Android starts a
/// shortcut from the manifest by clearing the app's task, so one tapped with a game on screen
/// would make the window again and drop the game, where the iPhone hands the running app the
/// action; these come to the window there is. And the manifest's titles would have to be
/// resources, in English alone: these are read from the iPhone's catalog, in the app's language.
/// The cost: there are none until the app has been opened once.
object AppShortcuts {
  /// One of the iPhone's quick actions: its type, its title (a key of `InfoPlist.xcstrings`, as
  /// `UIApplicationShortcutItemTitle` is) and its icon.
  data class Item(val action: QuickAction, val title: String, val icon: Glyph)

  /// The iPhone's icons (`UIApplicationShortcutIconTypePlay`, `…Time`, `…Cloud`), as Material
  /// draws the same things, each on a 24 by 24 grid.
  enum class Glyph(val path: String) {
    play("M8,5v14l11,-7z"),
    time(
      "M11.99,2C6.47,2 2,6.48 2,12s4.47,10 9.99,10C17.52,22 22,17.52 22,12S17.52,2 11.99,2z" +
        "M12,20c-4.42,0 -8,-3.58 -8,-8s3.58,-8 8,-8 8,3.58 8,8 -3.58,8 -8,8z" +
        "M12.5,7H11v6l5.25,3.15 0.75,-1.23 -4.5,-2.67z",
    ),
    cloud(
      "M19.35,10.04C18.67,6.59 15.64,4 12,4 9.11,4 6.6,5.64 5.35,8.04 2.34,8.36 0,10.91 0,14" +
        "c0,3.31 2.69,6 6,6h13c2.76,0 5,-2.24 5,-5 0,-2.64 -2.05,-4.78 -4.65,-4.96z",
    ),
  }

  /// The iPhone's three, in its order.
  val items = listOf(
    Item(QuickAction.vsCPU, title = "vs. CPU", icon = Glyph.play),
    Item(QuickAction.passAndPlay, title = "Pass & Play", icon = Glyph.time),
    Item(QuickAction.online, title = "Online", icon = Glyph.cloud),
  )

  /// Hands the launcher the shortcuts, titled in the app's language and drawn in its theme. Off
  /// the main thread: the launcher's side of it is another process.
  fun publish() {
    if (!Platform.isInstalled) return
    val context = Platform.context
    Platform.scope.launch(Dispatchers.Default) {
      try {
        val manager = context.getSystemService(ShortcutManager::class.java) ?: return@launch
        val theme = AppTheme.chosen()
        val density = context.resources.displayMetrics.density
        manager.dynamicShortcuts = items.mapIndexed { rank, item ->
          ShortcutInfo.Builder(context, item.action.rawValue)
            .setShortLabel(L(item.title))
            .setLongLabel(L(item.title))
            .setIcon(Icon.createWithAdaptiveBitmap(icon(item.icon, theme = theme, density = density)))
            .setIntent(AppDelegate.intent(context, item.action))
            .setRank(rank)
            .build()
        }
      } catch (error: Exception) {
        // A launcher with no shortcuts, or the phone still locked after a restart: none, then.
        Log.w("AppShortcuts", "Could not set the launcher's shortcuts: $error")
      }
    }
  }

  /// A shortcut was used, if `action` is one's: the launcher is told, which orders them by it.
  fun reportUsed(action: String?) {
    val item = items.firstOrNull { it.action.rawValue == action } ?: return
    if (!Platform.isInstalled) return
    try {
      Platform.context.getSystemService(ShortcutManager::class.java)?.reportShortcutUsed(item.action.rawValue)
    } catch (_: Exception) {
    }
  }

  /// A shortcut's icon as a launcher wants one: 108 dp square, of which it shows the middle 72 at
  /// most, under a mask of its own (a circle, a squircle). The glyph in the theme's words' colour
  /// on its lightest tile.
  fun icon(glyph: Glyph, theme: AppTheme, density: Float): Bitmap {
    val size = (canvasSize * density).roundToInt()
    val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val canvas = android.graphics.Canvas(bitmap)
    canvas.drawColor(theme.lightTile.toArgb())
    val scale = glyphSize / gridSize * density
    val corner = (size - gridSize * scale) / 2
    canvas.translate(corner, corner)
    canvas.scale(scale, scale)
    val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = theme.words(dark = false).toArgb() }
    canvas.drawPath(PathParser.createPathFromPathData(glyph.path), paint)
    return bitmap
  }

  private const val canvasSize = 108f
  /// Half of what a launcher shows, as Material's shortcut icons are: 24 dp in a 48 dp circle.
  private const val glyphSize = 36f
  private const val gridSize = 24f
}
