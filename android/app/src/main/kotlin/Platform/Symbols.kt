package com.owlorchard.hexchess

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.automirrored.rounded.FormatListBulleted
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.automirrored.rounded.Message
import androidx.compose.material.icons.automirrored.rounded.ShowChart
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.Apps
import androidx.compose.material.icons.rounded.ArrowCircleRight
import androidx.compose.material.icons.rounded.Autorenew
import androidx.compose.material.icons.rounded.Balance
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.Exposure
import androidx.compose.material.icons.rounded.GridView
import androidx.compose.material.icons.rounded.Hexagon
import androidx.compose.material.icons.rounded.Layers
import androidx.compose.material.icons.rounded.Percent
import androidx.compose.material.icons.rounded.PieChart
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.TheaterComedy
import androidx.compose.material.icons.rounded.ViewWeek
import androidx.compose.material.icons.rounded.AccountCircle
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.AttachMoney
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.BackHand
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.CheckCircleOutline
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ConfirmationNumber
import androidx.compose.material.icons.rounded.DataUsage
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.Extension
import androidx.compose.material.icons.rounded.Groups
import androidx.compose.material.icons.rounded.HelpOutline
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.NotificationsActive
import androidx.compose.material.icons.rounded.NotificationsNone
import androidx.compose.material.icons.rounded.NotificationsOff
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.QuestionMark
import androidx.compose.material.icons.rounded.RadioButtonChecked
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.ShoppingCart
import androidx.compose.material.icons.rounded.SportsEsports
import androidx.compose.material.icons.rounded.Style
import androidx.compose.material.icons.rounded.TrackChanges
import androidx.compose.material.icons.rounded.Verified
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material.icons.rounded.VpnKey
import androidx.compose.material.icons.rounded.Animation
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Flag
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.Memory
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material.icons.rounded.SkipPrevious
import androidx.compose.material.icons.rounded.SportsScore
import androidx.compose.material.icons.rounded.WifiOff
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp

/// SF Symbols belong to Apple and can't ship in an Android app, nor may a picture drawn after
/// one: each symbol the iOS app shows has one of Google's Material icons to stand for it here, by
/// the symbol's own name, so a view asks for what the Swift asks for.
///
///     Image(systemName: "bolt.fill").font(.system(size: 17, weight: .semibold))
///     Symbol("bolt.fill", size = 17.0, color = …)
///
/// `size` is the font size the Swift gives the symbol: a symbol stands about 1.2 of it tall. A
/// name with no stand-in yet draws nothing, at the size it would have had. Where a page wants an
/// icon at an exact size, it asks for the same icon by its ink (`InkedSymbol`).
///
/// Every stand-in is Material's own drawing, as Android's other apps show it: the way back is an
/// arrow, Share is three joined dots, the Play tab a game controller. Add a name here; never
/// draw one to look like Apple's (Sawyer, December 2026).
object Symbols {
  fun vector(name: String): ImageVector? = when (name) {
    "arrow.forward", "arrow.right" -> Icons.AutoMirrored.Rounded.ArrowForward
    "arrow.backward", "arrow.left" -> Icons.AutoMirrored.Rounded.ArrowBack
    "arrow.up" -> Icons.Rounded.ArrowUpward
    "arrow.down" -> Icons.Rounded.ArrowDownward
    "bolt.fill" -> Icons.Rounded.Bolt
    "book.pages.fill" -> Icons.AutoMirrored.Rounded.MenuBook
    "cart.fill" -> Icons.Rounded.ShoppingCart
    "checkmark" -> Icons.Rounded.Check
    "checkmark.circle" -> Icons.Rounded.CheckCircleOutline
    "checkmark.circle.fill" -> Icons.Rounded.CheckCircle
    "checkmark.seal.fill" -> Icons.Rounded.Verified
    // `backward` and `forward` turn round where the reading runs right to left, as SF's do;
    // `left` and `right` never.
    "chevron.backward" -> Icons.AutoMirrored.Rounded.KeyboardArrowLeft
    "chevron.forward" -> Icons.AutoMirrored.Rounded.KeyboardArrowRight
    "chevron.left" -> Icons.Rounded.ChevronLeft
    "chevron.right" -> Icons.Rounded.ChevronRight
    "chevron.down" -> Icons.Rounded.KeyboardArrowDown
    "chevron.up" -> Icons.Rounded.KeyboardArrowUp
    "circle.circle.fill" -> Icons.Rounded.RadioButtonChecked
    "clock.arrow.trianglehead.counterclockwise.rotate.90" -> Icons.Rounded.History
    "dollarsign" -> Icons.Rounded.AttachMoney
    "ellipsis.rectangle" -> Icons.Rounded.MoreHoriz
    "eye.fill" -> Icons.Rounded.Visibility
    "flame.fill" -> Icons.Rounded.LocalFireDepartment
    "gamecontroller", "gamecontroller.fill" -> Icons.Rounded.SportsEsports
    "gearshape", "gearshape.fill" -> Icons.Rounded.Settings
    "hand.palm.facing", "hand.raised.fill" -> Icons.Rounded.BackHand
    "key.fill" -> Icons.Rounded.VpnKey
    "list.star", "list.bullet" -> Icons.AutoMirrored.Rounded.FormatListBulleted
    "lock.fill" -> Icons.Rounded.Lock
    "message.fill" -> Icons.AutoMirrored.Rounded.Message
    "person.3.fill" -> Icons.Rounded.Groups
    "person.crop.circle", "person.crop.circle.fill" -> Icons.Rounded.AccountCircle
    "person.fill" -> Icons.Rounded.Person
    "play.fill" -> Icons.Rounded.PlayArrow
    "plus" -> Icons.Rounded.Add
    "minus" -> Icons.Rounded.Remove
    "puzzlepiece", "puzzlepiece.fill", "puzzlepiece.extension.fill" -> Icons.Rounded.Extension
    "questionmark" -> Icons.Rounded.QuestionMark
    "questionmark.circle" -> Icons.Rounded.HelpOutline
    "rectangle.portrait.on.rectangle.portrait.angled.fill" -> Icons.Rounded.Style
    "repeat" -> Icons.Rounded.Repeat
    "ring.dashed" -> Icons.Rounded.DataUsage
    "scope" -> Icons.Rounded.TrackChanges
    "sparkles" -> Icons.Rounded.AutoAwesome
    "square.and.arrow.up" -> Icons.Rounded.Share
    "ticket.fill" -> Icons.Rounded.ConfirmationNumber
    "trophy", "trophy.fill", "trophy.circle.fill" -> Icons.Rounded.EmojiEvents
    // Material has no crown: whoever won, and whoever leads, has its cup.
    "crown", "crown.fill" -> Icons.Rounded.EmojiEvents
    "xmark" -> Icons.Rounded.Close
    "xmark.seal.fill" -> Icons.Rounded.Cancel
    // A game's row and bars (`GameSymbol`).
    "arrow.uturn.backward" -> Icons.AutoMirrored.Rounded.Undo
    "flag.fill" -> Icons.Rounded.Flag
    "flag.checkered" -> Icons.Rounded.SportsScore
    "backward.end.fill" -> Icons.Rounded.SkipPrevious
    "forward.end.fill" -> Icons.Rounded.SkipNext
    "cpu" -> Icons.Rounded.Memory
    // The settings' rows, and what the profile and the leaderboard show.
    "paintpalette" -> Icons.Rounded.Palette
    "hexagon" -> Icons.Rounded.Hexagon
    "tortoise" -> Icons.Rounded.Animation
    "music.note" -> Icons.Rounded.MusicNote
    "speaker.wave.2" -> Icons.AutoMirrored.Rounded.VolumeUp
    "bell.badge" -> Icons.Rounded.NotificationsActive
    "magnifyingglass" -> Icons.Rounded.Search
    "pencil" -> Icons.Rounded.Edit
    "wifi.exclamationmark" -> Icons.Rounded.WifiOff
    // The lessons' and the rules' symbols (LearnContent), and the Learn tab's own.
    "book", "text.book.closed", "text.book.closed.fill" -> Icons.AutoMirrored.Rounded.MenuBook
    "arrow.trianglehead.2.clockwise.rotate.90" -> Icons.Rounded.Autorenew
    "circle.hexagonpath" -> Icons.Rounded.Hexagon
    "square.grid.2x2.fill" -> Icons.Rounded.GridView
    "square.grid.3x3.fill" -> Icons.Rounded.Apps
    "percent" -> Icons.Rounded.Percent
    "chart.line.uptrend.xyaxis" -> Icons.AutoMirrored.Rounded.ShowChart
    "plus.forwardslash.minus" -> Icons.Rounded.Exposure
    "chart.bar.fill" -> Icons.Rounded.BarChart
    "chart.pie.fill" -> Icons.Rounded.PieChart
    "arrow.forward.circle.fill" -> Icons.Rounded.ArrowCircleRight
    "rectangle.split.3x1.fill" -> Icons.Rounded.ViewWeek
    "star.fill" -> Icons.Rounded.Star
    "arrow.uturn.up" -> Icons.AutoMirrored.Rounded.Undo
    "theatermasks.fill" -> Icons.Rounded.TheaterComedy
    "scalemass.fill" -> Icons.Rounded.Balance
    "square.stack.3d.up.fill" -> Icons.Rounded.Layers
    // The Chip Bank's bell: asks to be told when the stack is full, is on, or was turned down.
    "bell" -> Icons.Rounded.NotificationsNone
    "bell.badge.fill" -> Icons.Rounded.NotificationsActive
    "bell.slash" -> Icons.Rounded.NotificationsOff
    else -> null
  }
}

/// The owner's own symbols — the asset catalogs' `.symbolset`s, drawn in the SF Symbols template
/// (`Image("colored.text.book.closed", bundle: .kit)`) — as the build wrote them out
/// (assets/apple/symbols.json): their outlines, a hundred units to the font's size, each with the
/// layer it is drawn in.
private object CustomSymbols {
  class Layer(val path: androidx.compose.ui.graphics.Path, val opacity: Float)
  class Drawing(val width: Float, val top: Float, val bottom: Float, val layers: List<Layer>)

  private val drawings: Map<String, Drawing> by lazy {
    val found = HashMap<String, Drawing>()
    try {
      val json = org.json.JSONObject(Platform.context.assets.open("apple/symbols.json").bufferedReader().use { it.readText() })
      for (name in json.keys()) {
        val symbol = json.getJSONObject(name)
        val paths = symbol.getJSONArray("paths")
        val layers = (0 until paths.length()).map { index ->
          val entry = paths.getJSONObject(index)
          val path = androidx.compose.ui.graphics.vector.PathParser().parsePathString(entry.getString("d")).toPath()
          // Hierarchical rendering: the primary layer whole, the secondary and tertiary fainter.
          Layer(path, when (entry.optInt("level", 0)) { 1 -> 0.5f; 2 -> 0.25f; else -> 1f })
        }
        found[name] = Drawing(symbol.getDouble("width").toFloat(), symbol.getDouble("top").toFloat(), symbol.getDouble("bottom").toFloat(), layers)
      }
    } catch (_: Exception) {
      // No symbols written out: each draws as nothing, as any name without a stand-in does.
    }
    found
  }

  fun named(name: String): Drawing? = if (Platform.isInstalled) drawings[name] else null
}

/// A symbol by its SF Symbols name: a stand-in from the table above; a number in a disc
/// (`7.circle.fill`); or one of the owner's own symbols from the asset catalogs.
@Composable
fun Symbol(
  name: String,
  modifier: Modifier = Modifier,
  size: Double = 17.0,
  color: Color = LocalForegroundColor.current,
  /// The font weight the Swift gives the symbol. Material's icons have the one weight, so it
  /// changes nothing here: it is kept so that a view reads as the Swift's does.
  @Suppress("UNUSED_PARAMETER") weight: Font.Weight = Font.Weight.regular,
) {
  val box = modifier.size((size * 1.2).dp)
  val vector = Symbols.vector(name)
  val numeral = Regex("""^(\d+)\.circle\.fill$""").find(name)?.groupValues?.get(1)
  val custom = if (vector == null && numeral == null) CustomSymbols.named(name) else null
  when {
    vector != null -> Image(vector, contentDescription = null, modifier = box, colorFilter = ColorFilter.tint(color))
    numeral != null -> Canvas(box) { context, area ->
      // A disc with the number cut out of it, as SF's is.
      val side = minOf(area.width, area.height) * 0.92
      val disc = CGRect((area.width - side) / 2, (area.height - side) / 2, side, side)
      context.drawLayer { layer ->
        layer.fill(Path(ellipseIn = disc), with = Shading.color(color))
        layer.blendMode = BlendMode.destinationOut
        layer.draw(CanvasText(numeral, Font.system(side * 0.62, Font.Weight.bold, Font.Design.rounded), Color.Black), at = CGPoint(area.width / 2, area.height / 2))
      }
    }
    custom != null -> {
      // The template is drawn for a 100-point font at the small scale; a symbol shown at the
      // default, medium, scale stands about 1.28 times that.
      val scale = size / 100 * 1.28
      val width = custom.width * scale
      val height = (custom.bottom - custom.top) * scale
      androidx.compose.foundation.Canvas(modifier.size(width.dp, height.dp)) {
        val unit = (this.size.width / custom.width)
        drawContext.transform.scale(unit, unit, androidx.compose.ui.geometry.Offset.Zero)
        drawContext.transform.translate(0f, -custom.top)
        for (layer in custom.layers) drawPath(layer.path, color.copy(alpha = color.alpha * layer.opacity))
      }
    }
    else -> Box(box)
  }
}

// MARK: - In a palette, and in a canvas

/// The number in a numbered disc's name (`7.circle.fill`), or null for any other symbol.
private fun discNumeral(name: String): String? = Regex("""^(\d+)\.circle\.fill$""").find(name)?.groupValues?.get(1)

/// The room a symbol takes at `size`, as `Symbol` gives it: the square a stand-in or a numbered
/// disc stands in, or the shape of one of the owner's own.
fun Symbols.extent(name: String, size: Double): CGSize {
  val custom = if (vector(name) == null && discNumeral(name) == null) CustomSymbols.named(name) else null
  if (custom == null) return CGSize(size * 1.2, size * 1.2)
  val scale = size / 100 * 1.28
  return CGSize(custom.width * scale, (custom.bottom - custom.top) * scale)
}

/// A stand-in's outlines, in its own 24-unit square, made once: Material's icons are filled shapes
/// and nothing else, which is all that's read of them.
private object SymbolOutlines {
  class Piece(val path: Path, val evenOdd: Boolean)

  private val made = HashMap<String, List<Piece>>()

  fun of(name: String, vector: ImageVector): List<Piece> = synchronized(made) {
    made.getOrPut(name) {
      val pieces = ArrayList<Piece>()
      fun gather(group: androidx.compose.ui.graphics.vector.VectorGroup) {
        for (node in group) {
          when (node) {
            is androidx.compose.ui.graphics.vector.VectorGroup -> gather(node)
            is androidx.compose.ui.graphics.vector.VectorPath -> if (node.fill != null) {
              val outline = androidx.compose.ui.graphics.vector.PathParser().addPathNodes(node.pathData).toPath()
              pieces.add(Piece(outline.platformPath(), node.pathFillType == androidx.compose.ui.graphics.PathFillType.EvenOdd))
            }
          }
        }
      }
      gather(vector.root)
      pieces
    }
  }
}

/// One of Compose's paths as one of the app's (`Path`), for a `GraphicsContext` to fill.
private fun androidx.compose.ui.graphics.Path.platformPath(): Path {
  val path = Path()
  path.platform.set(asAndroidPath())
  return path
}

/// A symbol in more colours than one — `symbolRenderingMode(.palette)`, in the colours
/// `foregroundStyle(primary, secondary, tertiary)` hands it:
///
///     Image(systemName: "7.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white, tint, .black)
///     Symbol("7.circle.fill", palette = listOf(Color.white, tint, Color.black))
///
/// One of the owner's own symbols takes them a layer each, the last going on to any layer past
/// it. A numbered disc takes them as SF's does: its number in the first, its disc in the last. A
/// stand-in has the one layer, and is drawn in the first.
@Composable
fun Symbol(name: String, palette: List<Color>, modifier: Modifier = Modifier, size: Double = 17.0) {
  val extent = Symbols.extent(name, size)
  Canvas(modifier.size(extent.width.dp, extent.height.dp)) { context, area ->
    context.draw(symbol = name, at = CGPoint(area.width / 2, area.height / 2), size = size, palette = palette)
  }
}

/// A symbol drawn by a `GraphicsContext`, its middle at `at`: for a `Canvas`, and for a picture
/// made off screen (`renderPicture`), where no composable can go.
///
///     context.draw(symbol = "bolt.fill", at = middle, size = 17.0, palette = listOf(ink))
///
/// In one colour it's drawn as `Symbol(name, color = …)` draws it — a disc's number cut out of it,
/// the further layers of one of the owner's own fainter; in more, as `Symbol(name, palette = …)`.
fun GraphicsContext.draw(symbol: String, at: CGPoint, size: Double, palette: List<Color>) {
  val primary = palette.firstOrNull() ?: return
  val vector = Symbols.vector(symbol)
  val numeral = discNumeral(symbol)
  val extent = Symbols.extent(symbol, size)
  val left = at.x - extent.width / 2
  val top = at.y - extent.height / 2
  when {
    vector != null -> {
      val unit = extent.width / vector.viewportWidth
      val placed = CGAffineTransform(a = unit, d = unit, tx = left, ty = top)
      for (piece in SymbolOutlines.of(symbol, vector)) {
        fill(piece.path.applying(placed), with = Shading.color(primary), style = FillStyle(eoFill = piece.evenOdd))
      }
    }
    numeral != null -> {
      val side = minOf(extent.width, extent.height) * 0.92
      val disc = Path(ellipseIn = CGRect(at.x - side / 2, at.y - side / 2, side, side))
      val font = Font.system(side * 0.62, Font.Weight.bold, Font.Design.rounded)
      if (palette.size > 1) {
        fill(disc, with = Shading.color(palette.last()))
        draw(CanvasText(numeral, font, primary), at = at)
      } else {
        drawLayer { layer ->
          layer.fill(disc, with = Shading.color(primary))
          layer.blendMode = BlendMode.destinationOut
          layer.draw(CanvasText(numeral, font, Color.Black), at = at)
        }
      }
    }
    else -> {
      val custom = CustomSymbols.named(symbol) ?: return
      val unit = size / 100 * 1.28
      val placed = CGAffineTransform(a = unit, d = unit, tx = left, ty = top - custom.top * unit)
      for (layer in custom.layers) {
        // Which layer it is, read back from how faint the one colour would draw it.
        val level = if (layer.opacity > 0.75f) 0 else if (layer.opacity > 0.375f) 1 else 2
        val color = if (palette.size > 1) palette[minOf(level, palette.size - 1)] else primary.copy(alpha = primary.alpha * layer.opacity)
        fill(layer.path.platformPath().applying(placed), with = Shading.color(color))
      }
    }
  }
}
