package com.owlorchard.hexchess

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned

/// What stands at the top left of the tabs, which changing tabs turns from one into the next where
/// it stands: the leaderboard's trophy (or a submenu's way back), the puzzle streak, the table of
/// contents and a Play Games player's game controller. One symbol replaces the other; into the
/// streak, the trophy or the contents gives way to its flame as the badge grows around the flame
/// with the count beside it, and back out of it they shrink into the button's icon.
///
/// Each tab has a top bar of its own (`HomeTopBar`), drawn anew each time the tab is shown, so
/// anything in either bar could only be swapped for the other. It is drawn instead over the tabs,
/// one view for all of them (`TopCornerOverlay`), where the tab's own is; that stays in its bar,
/// drawn clear, to press and for TalkBack (`TopCornerItem`). Into a tab without one (a guest's
/// Profile) the icon fades out, and in again coming back.
///
/// `HomeView` keeps one, hands it down (`LocalTopCorner`), draws the icon and says which tab is
/// shown.
// ANDROID: no Game Center bubbles, so no `lastSymbol` to bring back after them. A tab's bar is
// drawn again from nothing each time the tab is shown, where the iPhone keeps every tab: the icon
// a tab had is remembered here while another tab shows, and dropped if the tab comes back without
// it (`letGo`).
class TopCorner {
  /// A tab's icon at the top left.
  data class Icon(
    val symbol: String,
    /// Its middle, in the window's pixels.
    val center: Offset,
    /// A button's icon's size where the bar sets one (`LocalTopBarIconSize`).
    val size: Double? = null,
    /// The puzzle streak, drawn as its badge around the flame (`symbol`): nil for a button's bare
    /// icon.
    val streak: Streak? = null,
  )

  /// The puzzle streak as `StreakBadge` shows it.
  data class Streak(
    /// Days in a row.
    val count: Int,
    /// Today's puzzle is solved.
    val isLit: Boolean,
  )

  /// The icon to draw: the shown tab's, nil for none.
  var icon: Icon? by mutableStateOf(null)
    private set

  /// Where the icon stands, or last stood, for one fading out into a tab without one.
  var center: Offset? by mutableStateOf(null)
    private set

  /// The icon over the tabs has been drawn. Until then the shown tab's item draws itself in its
  /// bar (`TopCornerItem`), as the gear does: the corner hears where it is only once the bar has
  /// laid it out, after the first frame. It takes the item's place at once, in the same update.
  var isDrawn: Boolean by mutableStateOf(false)
    private set

  /// Counts each wait begun (`show`), for the overlay to time (`letGo`).
  var waits: Int by mutableIntStateOf(0)
    private set

  private var selected = HomeTab.play
  private val icons = HashMap<HomeTab, Icon>()
  /// The item whose word stands for each tab: the last to come into its bar.
  private val owners = HashMap<HomeTab, Int>()
  /// The tab left keeps its icon up a moment for a tab shown the first time, whose own may not be
  /// drawn yet (Learn's, or the streak while the day's puzzle loads), to turn into rather than fade.
  private var held: Icon? = null
  /// The tab shown, whose remembered icon no item of its bar has yet said again.
  private var awaited: HomeTab? = null
  private val visited = hashSetOf(HomeTab.play)
  /// Tabs that have nothing at the top left, whatever their bar reports (`leavesEmpty`).
  private val empty = HashSet<HomeTab>()
  private var serials = 0

  /// A number for an item of a bar, later for a later item (`TopCornerItem`).
  fun nextSerial(): Int {
    serials += 1
    return serials
  }

  /// A tab's icon, or none: told by the bar's item each time it is drawn or laid out with another
  /// (`TopCornerItem`). `from` is the item's number: while one page's button fades into the
  /// next's, both are in the bar, and the later one's word stands.
  fun report(icon: Icon?, on: HomeTab, from: Int = 0) {
    val tab = on
    if (from != 0) {
      val owner = owners[tab]
      if (owner != null && from < owner) return
      owners[tab] = from
    }
    if (tab == awaited) awaited = null
    // The tab shown has drawn its own, or says it draws it itself: the last tab's goes.
    if (tab == selected) held = null
    if (icon == null) icons.remove(tab) else icons[tab] = icon
    update()
  }

  /// An item has left its bar. Its tab left with it, the icon is remembered for the way back;
  /// its tab still shown, there is nothing at the top left now.
  fun forget(tab: HomeTab, from: Int) {
    if (owners[tab] != from) return
    owners.remove(tab)
    if (tab != selected) return
    icons.remove(tab)
    update()
  }

  /// Says that `tab` has nothing at the top left, or has again what its bar reports. Unlike a
  /// report of none, it stands until it is taken back.
  fun leavesEmpty(tab: HomeTab, isEmpty: Boolean) {
    if (isEmpty == empty.contains(tab)) return
    if (isEmpty) empty.add(tab) else empty.remove(tab)
    update()
  }

  /// The player has gone to `tab`: told as the selection changes, before the tab is drawn.
  fun show(tab: HomeTab) {
    if (tab == selected) return
    val left = icon
    selected = tab
    held = null
    awaited = null
    if (icons[tab] != null) {
      awaited = tab
      waits += 1
    } else if (!visited.contains(tab) && left != null) {
      held = left
      waits += 1
    }
    visited.add(tab)
    update()
  }

  /// A wait is over (400 ms, which the overlay counts): the icon held for a tab that has drawn
  /// none goes, and so does one remembered for a tab that came back without it.
  fun letGo() {
    held = null
    awaited?.let { icons.remove(it) }
    awaited = null
    update()
  }

  /// What the overlay draws, after anything it is drawn from has changed.
  private fun update() {
    val next = if (empty.contains(selected)) null else icons[selected] ?: held
    if (next == icon) return
    icon = next
    if (next == null) return
    center = next.center
    isDrawn = true
  }
}

/// The icon at the top left of the tabs (`TopCorner`); nil outside `HomeView`. The Swift's
/// `topCorner`.
val LocalTopCorner = staticCompositionLocalOf<TopCorner?> { null }

/// The icon of a tab's button at the top left (`TopBarIcon`). It is clear, and the icon is drawn
/// over the tabs in its place (`TopCorner`); until that is first drawn, and outside the home
/// screen, in the accent colour, as that icon is.
///
/// Every such button is as wide and as tall as the largest of their icons (`symbols`), so that
/// each icon has the same middle: one turns into the next where it stands, the trophy into the way
/// back and changing tabs alike.
@Composable
fun TopCornerIcon(tab: HomeTab, systemName: String, modifier: Modifier = Modifier) {
  val theme = LocalAppTheme.current
  TopCornerItem(tab = tab, symbol = systemName) { isClear ->
    TopBarIcon(
      systemName = systemName, modifier = modifier, sizedFor = TopCornerIcon.symbols,
      color = if (isClear) Color.Transparent else theme.accent,
    )
  }
}

object TopCornerIcon {
  /// Every icon of a button at the top left, on any tab: the way back
  /// (`MenuCornerButton.backSymbol`), the leaderboard's (`LeaderboardView.symbol`) and the
  /// contents' (`LearnTab.contentsSymbol`). One added there goes here too.
  val symbols = listOf("chevron.backward", "trophy.fill", "list.bullet")
}

/// Whatever a tab has in its bar at the top left (`TopCornerIcon`, the puzzle streak's
/// `TopCornerStreak`): `content` says where it is, and is drawn clear once the icon over the tabs
/// is drawn there in its place (`TopCorner`).
///
/// The item tells the corner its icon each time it is drawn again or laid out somewhere else.
///
/// `isButtonLabel`: `content` is a button's icon, which the corner draws by its `symbol`. Anything
/// else it can only draw as the streak's badge, from `streak`; with neither, `content` draws
/// itself and nothing is drawn over the tabs for it.
@Composable
fun TopCornerItem(
  tab: HomeTab,
  symbol: String,
  streak: TopCorner.Streak? = null,
  isButtonLabel: Boolean = true,
  /// The view in the bar, told whether to draw itself clear.
  content: @Composable (isClear: Boolean) -> Unit,
) {
  val corner = LocalTopCorner.current
  if (corner == null) {
    content(false)
    return
  }
  val iconSize = LocalTopBarIconSize.current
  val serial = remember(corner) { corner.nextSerial() }
  val place = remember { Place() }
  val isDrawnOver = isButtonLabel || streak != null

  fun tell() {
    val center = place.center ?: return
    corner.report(if (isDrawnOver) TopCorner.Icon(symbol = symbol, center = center, size = iconSize, streak = streak) else null, on = tab, from = serial)
  }
  // Drawn again with another symbol or another count, where it was.
  SideEffect { tell() }
  DisposableEffect(corner, tab, serial) { onDispose { corner.forget(tab, from = serial) } }

  // What draws itself comes in as the last tab's icon fades from over it.
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)
  val isStill = lowMotionEnabled || LocalReduceMotion.current
  val arrival = remember { Animatable(if (!isDrawnOver && corner.icon != null && !isStill) 0f else 1f) }
  LaunchedEffect(Unit) { arrival.animateTo(1f, tween(280)) }

  Box(
    Modifier
      .onGloballyPositioned { coordinates ->
        val bounds = coordinates.boundsInRoot()
        // Laid out at no size, it is nowhere yet.
        if (bounds.width > 0 && bounds.height > 0) {
          place.center = bounds.center
          tell()
        }
      }
      .graphicsLayer { alpha = if (isDrawnOver) 1f else arrival.value },
  ) {
    content(isDrawnOver && corner.isDrawn)
  }
}

/// Where an item was last laid out.
private class Place {
  var center: Offset? = null
}
