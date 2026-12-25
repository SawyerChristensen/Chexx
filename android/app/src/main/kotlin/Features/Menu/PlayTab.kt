package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.findRootCoordinates
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.platform.LocalDensity
import kotlin.math.max

/// The Play tab's pages (`PlayTab.Page`).
object PlayTab {
  /// Which buttons show under the title.
  // ANDROID: no `sharePlay` page (there is no FaceTime).
  enum class Page {
    main, singlePlayer, passAndPlay, online,

    /// Under Online: a game for a friend, by its code (`HostMenu`).
    host,

    /// Under Online: a friend's game, by its code, or someone's nearby (`JoinMenu`).
    join;

    companion object {
      val allCases: List<Page> get() = entries
    }
  }

  /// How long a game takes to fade in over the menu, or out of it, in milliseconds: a page's turn
  /// (`MenuTurn.duration`).
  const val gameFade: Int = 300
}

/// The Play tab: the logo and the main menu's buttons, or one of their submenus. At the top left
/// the main menu's trophy, which on a submenu turns into the way back, one page back
/// (`MenuCornerButton`), as the system's back gesture goes. Every page keeps the main menu's
/// shape, a big filled button over a pair. The logo is full size on every page but single player,
/// whose pickers leave no room for it: there it is smaller, unless it is beside them or has half a
/// folded window to itself. A page is its options (pickers, which the main menu and the online
/// pages have none of) over its buttons. Under the king the title names the page, and turns into
/// the next page's name with it (`MenuTitle`); on Host's page, once it has made a game, the title
/// is the game's code.
///
/// The logo and the buttons are one group, a fixed gap apart: the logo over the buttons where the
/// space is upright, beside them where it is wide (a tablet on its side). The spare space goes
/// around the group, never between the title and the buttons. The group is in the middle of the
/// screen's height, not of the space under the top row: the bars are kept clear of, but do not
/// push it down (`MenuLayout`). Where a page does not fit it scrolls rather than squeezing. Where
/// there is room (a tablet) the whole group is drawn larger, by `MenuScale`. Going from page to
/// page, the buttons turn into their counterparts on the next page (`MenuMorph`): the next page is
/// put under this one, then both turn together, and this one is dropped once the turn is done.
/// With Low Motion on, or the system's animations removed, the page just changes. On a half-open
/// foldable the group parts at the fold (`MenuArrangement`, `MenuLayout`).
///
/// A game is shown here too, in the menu's place, as the Puzzles tab shows its board: under the
/// same top row, whose corner button turns into the way out of the game where it stands, the
/// settings untouched beside it, and over the same tab bar, which stays. The home screen keeps the
/// game (`PlayingGame`), so another tab and back finds it still going; leaving it, by the corner
/// button or the system's back, stops it and shows the page it was started from.
@Composable
fun PlayTab(
  page: MutableState<PlayTab.Page>,
  /// The game on screen in the menu's place, if one is.
  game: MutableState<PlayingGame?>,
  /// Called as a game opens, to stop the menu's music.
  onPlay: () -> Unit,
  modifier: Modifier = Modifier,
) {
  val services = LocalGameServices.current
  var hasSavedSinglePlayerGame by remember { mutableStateOf(false) }
  var hasSavedPassAndPlayGame by remember { mutableStateOf(false) }
  /// While `page` comes in: the page it replaces, on screen over it until the turn is done, and
  /// how far the turn has come (`MenuMorph`).
  val turn = remember { MenuTurn() }
  /// A `@Preview`'s turn, held part of the way.
  val held = LocalMenuTurnHeld.current
  val lowMotion by rememberSetting(SharedSetting.lowMotionEnabled)
  val reduceMotion = LocalReduceMotion.current
  var isShowingLeaderboard by remember { mutableStateOf(false) }
  /// The way back was pressed while a page turned: it goes back once the turn is done.
  var isBackPending by remember { mutableStateOf(false) }
  val joinStage = remember { mutableStateOf(JoinMenu.Stage.choosing) }
  /// The code of the game Host's page made, which the title shows in Host's place (`HostMenu`).
  val hostCode = remember { mutableStateOf<String?>(null) }

  /// Whether the Resume buttons apply.
  fun lookForSavedGames() {
    try {
      hasSavedSinglePlayerGame = SavedGames.live.exists(SaveSlot.singlePlayer)
      hasSavedPassAndPlayGame = SavedGames.live.exists(SaveSlot.passAndPlay)
    } catch (_: Exception) {
      // No files to look in (a `@Preview`).
    }
  }

  /// Opens `next`: its buttons glide from where this page's stand to their own, as one with them,
  /// the old words blurring out as the new blur in (`MenuMorph`). The next page is put under this
  /// one, its buttons on these, and the turn plays from there (`MenuTurn.run`).
  fun go(to: PlayTab.Page) {
    if (to == page.value || turn.isTurning) return
    if (to == PlayTab.Page.join) joinStage.value = JoinMenu.Stage.choosing
    // With Low Motion on, or the system's animations removed, the page just changes.
    if (!lowMotion && !reduceMotion && !MotionSettings.isReduceMotionEnabled) turn.begin(from = page.value, to = to)
    page.value = to
  }

  /// One page back: from Host and Join to Online, from the rest to the main menu. Join first puts
  /// away a code being typed, or stops looking nearby.
  fun goBack() {
    when (page.value) {
      PlayTab.Page.join -> if (joinStage.value != JoinMenu.Stage.choosing) joinStage.value = JoinMenu.Stage.choosing else go(PlayTab.Page.online)
      PlayTab.Page.host -> go(PlayTab.Page.online)
      PlayTab.Page.main, PlayTab.Page.singlePlayer, PlayTab.Page.passAndPlay, PlayTab.Page.online -> go(PlayTab.Page.main)
    }
  }

  /// Shows the game `setup` begins in the menu's place, and begins it. The game is read, made or
  /// joined only now, not as the menu is drawn, so that opening a page never reads or deletes a
  /// saved game.
  fun play(setup: GameSetup) {
    if (game.value != null) return
    if (setup is GameSetup.online) UserDefaults.standard.set(true, SettingsKey.hasEnteredOnlineGame)
    val controller = setup.makeController(services = services)
    onPlay()
    game.value = PlayingGame(setup = setup, controller = controller)
    controller.start()
  }

  /// Stops the game and shows the page it was started from again, with Resume if the game was
  /// saved.
  fun leaveGame() {
    game.value?.controller?.stop()
    lookForSavedGames()
    game.value = null
  }

  /// The way back, by the top-left button or the system's: out of a game, or one page back.
  /// While a page turns it is kept for when the turn is done, so that leaving a page as it opens
  /// is not lost; a second press as the main menu turns in does nothing.
  fun back() {
    if (game.value != null) {
      leaveGame()
    } else if (turn.isTurning) {
      if (page.value != PlayTab.Page.main) isBackPending = true
    } else {
      goBack()
    }
  }

  /// The top-left button: out of a game, to the leaderboard from the main menu, back from a
  /// submenu. While the main menu turns in, the trophy does nothing rather than open the
  /// leaderboard.
  fun pressCorner() {
    if (game.value == null && !turn.isTurning && page.value == PlayTab.Page.main) isShowingLeaderboard = true else back()
  }

  LaunchedEffect(Unit) { lookForSavedGames() }
  // A game began: Join is put back to Enter Code and Bluetooth for when the menu returns.
  // A game went, here or by the home screen: whether there is one to resume now.
  LaunchedEffect(game.value == null) {
    if (game.value != null) joinStage.value = JoinMenu.Stage.choosing else lookForSavedGames()
  }
  // The next page is on screen under this one: now the turn.
  LaunchedEffect(turn.leaving) {
    if (!turn.isTurning || held != null) return@LaunchedEffect
    turn.run()
    if (isBackPending) {
      isBackPending = false
      if (page.value != PlayTab.Page.main) goBack()
    }
  }
  if (held != null && !turn.isTurning && held.from != page.value) turn.begin(from = held.from, to = page.value, at = held.at)
  // The system's back: out of a game, or one page back. On the main menu it leaves the app.
  SystemBack(enabled = game.value != null || page.value != PlayTab.Page.main) { back() }

  Column(modifier = modifier.fillMaxSize()) {
    // One top row for every page, so that its buttons change rather than go: on the main menu the
    // way to the leaderboard, and the player's rating in the middle; on a submenu, in the trophy's
    // place, the way back; in a game the way out of it, and no rating.
    HomeTopBar(
      leadingButtons = {
        MenuCornerButton(
          isBack = page.value != PlayTab.Page.main, isOnlyBack = true, leavesGame = game.value != null, action = ::pressCorner,
        )
      },
      middle = {
        MenuRating(
          isShown = game.value == null && MenuRating.isShown(on = page.value),
          // Not while a page turns, as the trophy does not.
          showLeaderboard = { if (!turn.isTurning) isShowingLeaderboard = true },
        )
      },
    )
    // The game fades in over the menu, or out of it.
    AnimatedContent(
      targetState = game.value,
      transitionSpec = { fadeIn(tween(PlayTab.gameFade)) togetherWith fadeOut(tween(PlayTab.gameFade)) },
      // Another game is a screen of its own, its result not yet shown.
      contentKey = { it?.controller },
      label = "game or menu",
      modifier = Modifier.weight(1f).fillMaxWidth(),
    ) { playing ->
      if (playing != null) {
        GameScreen(game = playing, leave = ::leaveGame)
      } else {
        PlayMenu(
          page = page.value, turn = turn, hostCode = hostCode.value,
          options = { shown ->
            when (shown) {
              PlayTab.Page.singlePlayer -> SinglePlayerOptions()
              PlayTab.Page.passAndPlay -> VariantPicker()
              PlayTab.Page.main, PlayTab.Page.online, PlayTab.Page.host, PlayTab.Page.join -> {}
            }
          },
          buttons = { shown ->
            when (shown) {
              PlayTab.Page.online -> OnlineMenu(open = ::go, play = ::play)
              PlayTab.Page.host -> HostMenu(code = hostCode, back = ::goBack, play = ::play)
              PlayTab.Page.join -> JoinMenu(stage = joinStage, back = ::goBack, play = ::play)
              PlayTab.Page.singlePlayer ->
                SinglePlayerMenu(hasSavedGame = hasSavedSinglePlayerGame, back = { go(PlayTab.Page.main) }, play = ::play)
              PlayTab.Page.passAndPlay ->
                PassAndPlayMenu(hasSavedGame = hasSavedPassAndPlayGame, back = { go(PlayTab.Page.main) }, play = ::play)
              PlayTab.Page.main ->
                MainMenuButtons(hasSavedPassAndPlayGame = hasSavedPassAndPlayGame, open = ::go, play = ::play)
            }
          },
        )
      }
    }
  }

  // Here, not on the button, so that it stays up whatever the top row does.
  if (isShowingLeaderboard) {
    LeaderboardView(dismiss = { isShowingLeaderboard = false })
  }
}

/// The menu: at least as tall as the space, with the group placed in it, in the arrangement the
/// window's shape asks for and at the scale it has room for; taller, and it scrolls (`MenuLayout`).
@Composable
private fun PlayMenu(
  page: PlayTab.Page,
  turn: MenuTurn,
  hostCode: String?,
  options: @Composable (PlayTab.Page) -> Unit,
  buttons: @Composable (PlayTab.Page) -> Unit,
) {
  val shape = LocalWindowShape.current
  val density = LocalDensity.current
  /// Where the menu's space is in the window, in dp, to find the fold in it.
  var origin by remember { mutableStateOf(CGPoint.zero) }
  /// How far the screen goes on past the space: the bars above it and below it.
  var beyond by remember { mutableStateOf(Pair(0.0, 0.0)) }
  BoxWithConstraints(
    Modifier.fillMaxSize().onGloballyPositioned { place ->
      val points = density.density
      val at = place.positionInWindow()
      val found = CGPoint(x = (at.x / points).toDouble(), y = (at.y / points).toDouble())
      if (found != origin) origin = found
      val top = place.positionInRoot().y
      val screen = place.findRootCoordinates().size.height
      val past = Pair(max(top / points, 0f).toDouble(), max((screen - top - place.size.height) / points, 0f).toDouble())
      if (past != beyond) beyond = past
    },
  ) {
    val size = CGSize(width = maxWidth.value.toDouble(), height = maxHeight.value.toDouble())
    val arrangement = MenuArrangement(size = size, fold = MenuFold.band(shape = shape, origin = origin, size = size))
    CompositionLocalProvider(
      LocalMenuScale provides arrangement.scale(`for` = size),
      LocalMenuTurn provides turn,
      // The top row's arrow is always at the top left here, and the system's back goes back too.
      LocalMenuHasPageBack provides false,
    ) {
      // The layout fills the space from its corner, so a fold it was given lines up with the
      // window's.
      LogoAndButtons(
        arrangement = arrangement, size = size, beyond = beyond, page = page,
        header = { MenuHeader(shown = page, code = hostCode, arrangement = arrangement, size = it) },
        options = options, buttons = buttons,
        modifier = Modifier
          .verticalScroll(rememberScrollState())
          // A press landing on a button on its way across would press it.
          .pointerInput(turn.isTurning) {
            if (!turn.isTurning) return@pointerInput
            awaitPointerEventScope {
              while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() }
            }
          },
      )
    }
  }
}
