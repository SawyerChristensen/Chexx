package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/// The online submenu: be paired with a stranger, or, side by side, Host a game for a friend or
/// Join one; under them the last game if it can be carried on, with the page's Back where it has
/// one (`MenuBackButton`). Laid out like the main menu, whose buttons Random Match, Host and Join
/// take the places of as the page opens, and Host and Join open pages of their own (`HostMenu`,
/// `JoinMenu`).
///
/// - Parameter open: opens another page: Host's, Join's, or the main menu.
/// - Parameter play: shows a game in the menu's place (`PlayTab`).
///
/// ANDROID: the wait for a stranger is a `ModalBottomSheet` (`RandomMatchSheet`), which the
/// system's back puts away too.
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OnlineMenu(open: (PlayTab.Page) -> Unit, play: (GameSetup) -> Unit, modifier: Modifier = Modifier) {
  val lobby = LocalOnlineLobby.current
  val quickActions = LocalQuickActionManager.current
  val hasPageBack = LocalMenuHasPageBack.current
  val showGame by rememberUpdatedState(play)

  var showsSearch by remember { mutableStateOf(false) }
  var search by remember { mutableStateOf<Job?>(null) }
  val error = remember { mutableStateOf<String?>(null) }

  // MARK: - Starting a game

  fun stopSearching() {
    search?.cancel()
    search = null
  }

  fun findRandomMatch() {
    if (search?.isActive == true) return
    showsSearch = true
    search = Platform.scope.launch {
      try {
        val found = lobby.findRandomMatch()
        showsSearch = false
        showGame(GameSetup.online(found))
      } catch (cancelled: CancellationException) {
        throw cancelled
      } catch (failure: Exception) {
        showsSearch = false
        error.value = failure.onlineMessage(otherwise = "Failed to join matchmaking queue.")
      }
    }
  }

  /// A game that has gone is forgotten without a word, as in 1.x.
  fun resume() {
    Platform.scope.launch {
      try {
        showGame(GameSetup.online(lobby.resume()))
      } catch (_: Exception) {
      }
    }
  }

  MenuButtonStack(modifier) {
    MenuButton(
      L("Random Match"), modifier = Modifier.testTag(A11y.Online.randomMatch).morphs(`as` = MenuSlot.featured),
      action = ::findRandomMatch,
    )

    MenuPair {
      MenuButton(
        L("Host"), modifier = Modifier.testTag(A11y.Online.host).morphs(`as` = MenuSlot.leading),
        size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined,
      ) { open(PlayTab.Page.host) }
      MenuButton(
        L("Join"), modifier = Modifier.testTag(A11y.Online.join).morphs(`as` = MenuSlot.trailing),
        size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined,
      ) { open(PlayTab.Page.join) }
    }

    if (hasPageBack || lobby.hasGameToResume) {
      MenuPair {
        MenuBackButton(slot = null) { open(PlayTab.Page.main) }
        if (lobby.hasGameToResume) {
          MenuButton(
            L("Resume"), modifier = Modifier.testTag(A11y.Online.resume).fadesAsPageLeaves(),
            size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined, action = ::resume,
          )
        }
      }
    }
  }

  if (showsSearch) {
    ModalBottomSheet(
      onDismissRequest = {
        showsSearch = false
        stopSearching()
      },
      containerColor = RandomMatchSheet.color(dark = isSystemInDarkTheme()),
    ) {
      // Half the window, as the iPhone's sheet is, its three things in the middle of it.
      RandomMatchSheet(
        onCancel = {
          showsSearch = false
          stopSearching()
        },
        modifier = Modifier.heightIn(min = (LocalWindowShape.current.heightDp / 2 - 40).dp),
      )
    }
  }
  // The page went while it looked, the sheet with it: nobody is waiting for the stranger.
  DisposableEffect(Unit) { onDispose { stopSearching() } }

  OnlineErrorAlert(error)

  // The game a notification was tapped for. The page is on screen only while no game is.
  val notified = quickActions.pendingGame
  LaunchedEffect(notified) {
    val code = notified ?: return@LaunchedEffect
    quickActions.pendingGame = null
    Platform.scope.launch {
      try {
        showGame(GameSetup.online(lobby.open(code)))
      } catch (cancelled: CancellationException) {
        throw cancelled
      } catch (failure: Exception) {
        error.value = failure.onlineMessage(otherwise = "This game is no longer available.")
      }
    }
  }
}

/// The "Error" alert the online pages show when the server says no: the Swift's
/// `onlineErrorAlert(_:)`, up while `error` holds something to say.
@Composable
fun OnlineErrorAlert(error: MutableState<String?>) {
  val message = error.value ?: return
  Alert(
    title = L("Error"), message = message, buttons = listOf(AlertButton(L("OK"), isCancel = true)),
    onDismiss = { error.value = null },
  )
}

/// What an online page says when this went wrong: that the server cannot be reached or wants
/// a newer app, in those words, or else `otherwise`.
fun Throwable.onlineMessage(otherwise: String): String = (this as? ServerError)?.message ?: otherwise
