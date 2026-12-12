package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/// The first screen: a tab for each `HomeTab`, on the menu's page. Its tabs are Material's own: a
/// `NavigationBar` along the bottom of a phone, and a `NavigationRail` down the side where the
/// window is wide, a foldable is open or a phone lies on its side (`WindowShape.usesRail`), as the
/// iPhone Duo's rail. Either stands on the page's own colour, with the iPhone's four glyphs,
/// filled and large, the chosen tab in the theme's accent and the rest in the page's ink
/// (Sawyer, December 2026: Material's small outlined icons on a tinted band looked far too small).
///
/// A game is shown in the Play tab in the menu's place, as the day's puzzle is in the Puzzles tab,
/// and the tabs stay (`PlayTab`). This view keeps the game, as it keeps the puzzle, so that
/// another tab and back finds it still going.
@Composable
fun HomeView(
  modifier: Modifier = Modifier,
  /// The Play tab's page as the screen opens: the main menu, but for a `@Preview` of another.
  opening: PlayTab.Page = PlayTab.Page.main,
  /// The tab shown as the screen opens: Play, but for a `@Preview` of another.
  openingTab: HomeTab = HomeTab.play,
  /// The settings' pop-up is up as the screen opens: only for a `@Preview` of it.
  showsSettings: Boolean = false,
) {
  // Built by AppComposition and handed down; this view owns none of them.
  val quickActionManager = LocalQuickActionManager.current
  val services = LocalGameServices.current
  val music = LocalHomeMusic.current
  val links = LocalHomeLinks.current
  val backgroundMusicEnabled by rememberSetting(SettingsKey.backgroundMusicEnabled, default = true)

  var tab by remember { mutableStateOf(openingTab) }
  /// What stands at the top left of each tab, which turns into the next tab's as the tabs change.
  val corner = remember { TopCorner().apply { show(openingTab) } }
  /// The settings' pop-up is up, over everything here (`SettingsPopup`): the gear's, on any tab.
  val isShowingSettings = remember { mutableStateOf(showsSettings) }
  val playPage = remember { mutableStateOf(opening) }
  val game = remember { mutableStateOf<PlayingGame?>(null) }
  val puzzle = remember { mutableStateOf<PuzzleSession?>(null) }

  /// Goes to `next`. The top left is told first, before the tab is drawn, so that the icon there
  /// turns into the next tab's where it stands (`TopCorner`): by the tab bar, and from here (a
  /// quick action, a notification) alike.
  fun select(next: HomeTab) {
    corner.show(next)
    tab = next
  }

  /// A game on screen is left for another, as its Back would leave it: saved, or kept by the
  /// server, it can be resumed.
  fun leaveGame(forPage: PlayTab.Page) {
    select(HomeTab.play)
    game.value?.controller?.stop()
    game.value = null
    playPage.value = forPage
  }

  /// A finished game's link opened: the game is shown in the Play tab, to step through, in place
  /// of whatever page was there, which its way back returns to. The link is the game, so nothing
  /// is asked of the server but who its players are now (`GameReplay`). A game on screen is left
  /// for it, as for an invite's. A link that is no whole game does nothing.
  fun show(shared: SharedGame) {
    val replay = GameReplay(shared = shared, profile = links.profile) ?: return
    val setup = GameSetup.replay(replay)
    // Nothing reacts to a game only looked at, so it reports to nothing.
    val controller = setup.makeController(services = GameServices.disconnected)
    select(HomeTab.play)
    game.value?.controller?.stop()
    music.stop()
    game.value = PlayingGame(setup = setup, controller = controller)
    controller.start()
  }

  /// A link opened: a game's invite (`GameLink`), which Join takes, or a finished game's
  /// (`SharedGame`), which is shown. Any other is left alone.
  fun open(url: String) {
    val code = GameLink.code(from = url)
    if (code != null) {
      quickActionManager.pendingInvite = code
    } else {
      val shared = try {
        SharedGame(url = url)
      } catch (_: Exception) {
        return
      }
      show(shared)
    }
  }

  // The menu's music, while Settings has it on and no game is up: it comes back with the menu.
  val isInGame = game.value != null
  LaunchedEffect(backgroundMusicEnabled, isInGame) { if (backgroundMusicEnabled && !isInGame) music.play() else music.stop() }
  // Each time the app comes to the front: the week's puzzle reminders, planned again.
  val phase = LocalScenePhase.current
  LaunchedEffect(phase) { if (phase == ScenePhase.active) links.becameActive() }
  // A link to Hex Chess's part of the studio's site, tapped in a message, a mail or a web page
  // (the Swift's `onOpenURL`), or `--es invite <link>` at launch (`AppLinks`).
  val link = AppLinks.pending
  LaunchedEffect(link) {
    if (link != null) {
      AppLinks.pending = null
      open(link)
    }
  }
  // An app shortcut, or the daily puzzle reminder's tap: its submenu, or the Puzzles tab.
  val action = quickActionManager.pendingAction
  LaunchedEffect(action) {
    if (action == null) return@LaunchedEffect
    quickActionManager.pendingAction = null
    when (action) {
      QuickAction.dailyPuzzle -> select(HomeTab.puzzles)
      QuickAction.vsCPU -> { select(HomeTab.play); playPage.value = PlayTab.Page.singlePlayer }
      QuickAction.passAndPlay -> { select(HomeTab.play); playPage.value = PlayTab.Page.passAndPlay }
      QuickAction.online -> { select(HomeTab.play); playPage.value = PlayTab.Page.online }
    }
  }
  // A game's notification tapped: the Online page opens the game (`OnlineMenu`), unless it is the
  // game on screen already.
  val notified = quickActionManager.pendingGame
  LaunchedEffect(notified) {
    if (notified == null) return@LaunchedEffect
    select(HomeTab.play)
    if (links.code(game.value) == notified) quickActionManager.pendingGame = null else leaveGame(forPage = PlayTab.Page.online)
  }
  // An invite link opened (`GameLink`): Join takes its code and joins the game (`JoinMenu`). The
  // player's own game stays: on its board, or on Host's page that made it, which would delete it
  // on leaving.
  val invite = quickActionManager.pendingInvite
  LaunchedEffect(invite) {
    if (invite == null) return@LaunchedEffect
    select(HomeTab.play)
    val isOwnGameOnHost = game.value == null && playPage.value == PlayTab.Page.host && links.lastGameCode() == invite
    if (links.code(game.value) == invite || isOwnGameOnHost) quickActionManager.pendingInvite = null else leaveGame(forPage = PlayTab.Page.join)
  }

  val shape = LocalWindowShape.current
  val theme = LocalAppTheme.current
  val isDark = isSystemInDarkTheme()
  val page = MenuBackground.color(dark = isDark)
  val ink = SystemColors.label(dark = isDark)
  val pages = rememberSaveableStateHolder()
  val content: @Composable (Modifier) -> Unit = { place ->
    Box(place) {
      // Each tab keeps what it had (a page of the book, a place in the profile) while another shows.
      pages.SaveableStateProvider(tab) {
        when (tab) {
          HomeTab.play -> PlayTab(page = playPage, game = game, onPlay = { music.stop() })
          HomeTab.puzzles -> PuzzlesTab(session = puzzle)
          HomeTab.learn -> LearnTab()
          HomeTab.profile -> ProfileTab()
        }
      }
    }
  }
  /// A tab's name under its glyph: the chosen one a little heavier, as the iPhone's is.
  val label: @Composable (HomeTab) -> Unit = { item ->
    Text(
      item.title, maxLines = 1, softWrap = false,
      style = TextStyle(fontSize = HomeTabBar.labelSize.sp, fontWeight = if (item == tab) FontWeight.SemiBold else FontWeight.Medium),
    )
  }

  // ANDROID: a tab is drawn only while it is shown, so the home screen says for each what the
  // Swift's tabs say for themselves: a guest's Profile has nothing at the top left, nor has the
  // Puzzles tab where its streak stands over the puzzle's heading (`PuzzlesTab`). Into either the
  // icon fades out at once, not held for one that never comes.
  val account = LocalAccount.current
  val guestProfile = !account.isPlayGamesAccount
  val streakOverHeading = shape.usesRail
  SideEffect {
    corner.leavesEmpty(HomeTab.profile, isEmpty = guestProfile)
    corner.leavesEmpty(HomeTab.puzzles, isEmpty = streakOverHeading)
  }

  CompositionLocalProvider(LocalTopCorner provides corner, LocalSettingsPopup provides isShowingSettings) {
    Box(modifier.fillMaxSize().background(page)) {
      // Under the settings' pop-up nothing is read out or found but the pop-up.
      val under = if (isShowingSettings.value) Modifier.fillMaxSize().clearAndSetSemantics { } else Modifier.fillMaxSize()
      if (shape.usesRail) {
        Row(under) {
          NavigationRail(containerColor = page) {
            // The tabs in the middle of the rail, in reach of a thumb on a foldable.
            val gap = if (shape.heightDp < HomeTabBar.shortRailUnder) HomeTabBar.shortRailGap else HomeTabBar.railGap
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(gap.dp, Alignment.CenterVertically)) {
              for (item in HomeTab.allCases) {
                NavigationRailItem(
                  selected = item == tab,
                  onClick = { select(item) },
                  icon = { HomeTabIcon(item) },
                  label = { label(item) },
                  colors = NavigationRailItemDefaults.colors(
                    selectedIconColor = theme.accent, selectedTextColor = theme.accent, indicatorColor = Color.Transparent,
                    unselectedIconColor = ink, unselectedTextColor = ink,
                  ),
                  modifier = Modifier.testTag(item.accessibilityIdentifier),
                )
              }
            }
          }
          val beside = WindowInsets.safeDrawing.only(WindowInsetsSides.End + WindowInsetsSides.Bottom)
          content(Modifier.weight(1f).windowInsetsPadding(beside).consumeWindowInsets(WindowInsets.safeDrawing.only(WindowInsetsSides.Start)))
        }
      } else {
        Column(under) {
          val sides = WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal)
          content(Modifier.weight(1f).windowInsetsPadding(sides).consumeWindowInsets(WindowInsets.safeDrawing.only(WindowInsetsSides.Bottom)))
          // The page's colour, with nothing of the accent laid over it.
          NavigationBar(containerColor = page, tonalElevation = 0.dp, modifier = Modifier.softEdge(over = page)) {
            for (item in HomeTab.allCases) {
              NavigationBarItem(
                selected = item == tab,
                onClick = { select(item) },
                icon = { HomeTabIcon(item) },
                label = { label(item) },
                colors = NavigationBarItemDefaults.colors(
                  selectedIconColor = theme.accent, selectedTextColor = theme.accent, indicatorColor = Color.Transparent,
                  unselectedIconColor = ink, unselectedTextColor = ink,
                ),
                modifier = Modifier.testTag(item.accessibilityIdentifier),
              )
            }
          }
        }
      }
      // Over the tabs, the icon at the top left, which turns from one tab's into the next's.
      TopCornerOverlay(corner = corner)
      if (isShowingSettings.value) SettingsPopup(isPresented = isShowingSettings)
    }
  }
}

/// What scrolls down behind the tab bar fades into it over the last few points, where the
/// iPhone's bar floats over the page: the bar is the page's colour, and without it a line of
/// words is cut through at the bar's edge.
private fun Modifier.softEdge(over: Color): Modifier = drawBehind {
  val reach = HomeTabBar.fade.dp.toPx()
  drawRect(
    brush = Brush.verticalGradient(listOf(over.copy(alpha = 0f), over), startY = -reach, endY = 0f),
    topLeft = Offset(0f, -reach), size = Size(size.width, reach),
  )
}

/// A tab's icon: Material's, filled, in the colour the bar gives it (`InkedSymbol`), and larger
/// than Material's own 24 points. Each takes the same room, so that the names under them stand
/// level.
@Composable
fun HomeTabIcon(tab: HomeTab, modifier: Modifier = Modifier) {
  Box(modifier.size(width = HomeTabBar.glyphRoom.width.dp, height = HomeTabBar.glyphRoom.height.dp), contentAlignment = Alignment.Center) {
    InkedSymbol("${tab.symbol}.fill", reach = HomeTabBar.reach(tab), color = LocalContentColor.current)
  }
}

/// The tab bar's sizes.
object HomeTabBar {
  /// How large each tab's icon is drawn: the longer side of its ink, in points, chosen so that
  /// the four weigh alike (the controller and the book are wide and low, the other two square).
  fun reach(tab: HomeTab): Double = when (tab) {
    HomeTab.play -> 34.0
    HomeTab.puzzles -> 27.0
    HomeTab.learn -> 31.0
    HomeTab.profile -> 27.0
  }

  /// The room each icon is drawn in the middle of: as wide as the widest (the controller) and as
  /// tall as the tallest.
  val glyphRoom = Size(40f, 28f)

  /// A tab's name: Material's own size for it.
  const val labelSize: Double = 12.0

  /// How far above the bar the page fades into it.
  const val fade: Double = 12.0

  /// Between two tabs of the rail.
  const val railGap: Double = 12.0

  /// Between them where the rail is short, a phone on its side.
  const val shortRailGap: Double = 4.0

  /// A rail is short under this height.
  const val shortRailUnder: Double = 400.0
}

/// The menu's music, which the home screen starts and stops: `AppComposition` hands down the
/// app's (`AudioManager`); without one (a preview) there is none.
interface HomeMusic {
  fun play() {}
  fun stop() {}
}

val LocalHomeMusic = staticCompositionLocalOf<HomeMusic> { object : HomeMusic {} }

/// What the home screen asks of the online side of the app to open a link or a notification's
/// game: `AppComposition` hands down the live answers, from the app's `OnlineLobby`; without them
/// (a preview) nobody is known and nothing is on.
interface HomeLinks {
  /// A player as the server knows them, by their id (`OnlineLobby.profile(of:)`).
  val profile: suspend (String) -> PlayerProfile? get() = { null }

  /// The code of the online game on screen, if it is one (`GameSetup.match?.code`).
  fun code(game: PlayingGame?): String? = null

  /// The code of the game this device last made (`OnlineLobby.lastGameCode`).
  fun lastGameCode(): String? = null

  /// The app came to the front (`PuzzleReminders.refresh()`).
  suspend fun becameActive() {}
}

val LocalHomeLinks = staticCompositionLocalOf<HomeLinks> { object : HomeLinks {} }
