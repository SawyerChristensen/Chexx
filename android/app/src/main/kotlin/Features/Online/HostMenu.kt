package com.owlorchard.hexchess

import android.content.Context
import android.content.Intent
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/// Host's page: the Online page's featured button becomes Game Code, with the page's Back under
/// it in the row where it has one (`MenuBackButton`).
///
/// Game Code makes a game on the server, a spinner in its words' place at once, on the button's own
/// shape. The game's code then takes the page's title, in Host's place (`MenuTitle`), and the
/// button turns into Share Code, which shares it in words and as a link (`GameLink`). The maker
/// plays Black (`OnlineLobby.create`). Once there is a code, Start is under it, which opens the
/// board to wait there; the board opens by itself the moment a friend joins. Leaving the page
/// throws away a code nobody used.
///
/// - Parameter code: the code of the game made here, which the title shows (`PlayTab`); nil until
///   there is one. The Swift's `@Binding`.
/// - Parameter back: back to the Online page.
/// - Parameter play: shows a game in the menu's place (`PlayTab`).
///
/// ANDROID: there is no iMessage, so no iMessage button (`MessagesInvite`): until there is a code
/// the row under Game Code has the page's Back alone. Share Code opens Android's share sheet
/// (`Intent.ACTION_SEND`) with the words and the link as one text.
@Composable
fun HostMenu(code: MutableState<String?>, back: () -> Unit, play: (GameSetup) -> Unit, modifier: Modifier = Modifier) {
  val lobby = LocalOnlineLobby.current
  val context = LocalContext.current
  val showGame by rememberUpdatedState(play)

  var match by remember { mutableStateOf<OnlineMatch?>(null) }
  var isMaking by remember { mutableStateOf(false) }
  /// The board was opened for the game made here, which is then the game's to end. The page
  /// is made anew when the game is left, Game Code new again.
  var started by remember { mutableStateOf(false) }
  val error = remember { mutableStateOf<String?>(null) }
  /// The page has gone: a game the server makes after that is nobody's.
  val hasLeft = remember { mutableStateOf(false) }

  fun make() {
    if (isMaking) return
    isMaking = true
    Platform.scope.launch {
      try {
        val made = lobby.create()
        if (hasLeft.value) {
          lobby.discard(made)
          return@launch
        }
        // Listening from now, to know when a friend joins.
        made.begin()
        match = made
      } catch (cancelled: CancellationException) {
        throw cancelled
      } catch (failure: Exception) {
        error.value = failure.onlineMessage(otherwise = "Failed to create a game.")
      } finally {
        isMaking = false
      }
    }
  }

  fun start() {
    val made = match ?: return
    started = true
    showGame(GameSetup.online(made))
  }

  MenuButtonStack(modifier) {
    // Game Code, a spinner in its words' place while the server makes the game, then Share Code,
    // the game's code being in the title.
    val made = match
    if (made != null) {
      // The code in words, and the link that opens the game in the app (`GameLink`).
      MenuButton(
        L("Share Code"), modifier = Modifier.testTag(A11y.Online.shareCode).morphs(`as` = MenuSlot.featured),
        systemImage = "square.and.arrow.up",
      ) { HostMenu.share(made.code, from = context) }
    } else {
      MenuButton(
        L("Game Code"), modifier = Modifier.testTag(A11y.Online.gameCode).morphs(`as` = MenuSlot.featured),
        isWaiting = isMaking, action = ::make,
      )
    }

    // The row keeps its height while it is empty, so Game Code stands still as Start comes.
    MenuPair {
      MenuBackButton(action = back)
      if (made != null) {
        MenuButton(
          L("Start"), modifier = Modifier.testTag(A11y.Online.start).morphs(`as` = MenuSlot.trailing),
          size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined, action = ::start,
        )
      }
    }
  }

  OnlineErrorAlert(error)

  // A friend typed the code in: to the board.
  val opponentID = match?.opponentID
  LaunchedEffect(opponentID) {
    if (opponentID != null && !started) start()
  }
  // Into the title. A page made anew, after a game, clears the last one's code.
  val made = match?.code
  LaunchedEffect(made) { code.value = made }
  // Back, or another tab: a game nobody has joined is deleted, as when its board is left, so
  // nobody can join it later, and Game Code is new again for when the page is back.
  DisposableEffect(Unit) {
    onDispose {
      hasLeft.value = true
      val unused = match
      if (unused != null && !started) {
        lobby.discard(unused)
        match = null
        code.value = null
      }
    }
  }
}

/// What the Swift keeps on the view's type: `HostMenu.invitation(to:)`.
object HostMenu {
  /// What the code is shared as.
  fun invitation(to: String): String = L("Play Hex Chess with me! Press Online, then Join, and enter the code %@.", to)

  /// Hands the invitation and the game's link to whatever the player picks from Android's share
  /// sheet: the Swift's `ShareLink(item:message:)`.
  fun share(code: String, from: Context) {
    val send = Intent(Intent.ACTION_SEND).apply {
      type = "text/plain"
      putExtra(Intent.EXTRA_TEXT, invitation(to = code) + "\n" + GameLink.url(code))
    }
    val sheet = Intent.createChooser(send, null)
    val activity = Platform.currentActivity
    try {
      if (activity != null) activity.startActivity(sheet) else from.startActivity(sheet.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } catch (_: Exception) {
      // Nothing on the phone takes a text: nothing to open.
    }
  }
}
