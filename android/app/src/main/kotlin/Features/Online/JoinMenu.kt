package com.owlorchard.hexchess

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.isImeVisible
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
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
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/// Join's page: the Online page's buttons become Enter Code and Bluetooth where they stand, with
/// the page's Back between them in the row where it has one (`MenuBackButton`).
///
/// Enter Code turns into the code's slots, with the keyboard up, and Bluetooth into Join, which
/// takes the game the code names; Back puts the code away again. Bluetooth looks for someone nearby
/// who pressed it too, with no code or internet (`NearbyMatch`), and says so on the featured
/// button meanwhile; Back stops looking. Either way the board opens as soon as there is a game.
/// An invite link opened (`GameLink`) types its code in and joins, as if the player had.
///
/// - Parameter stage: what the page is doing. `PlayTab` holds it, since Back first returns to
///   `choosing`. The Swift's `@Binding`.
/// - Parameter back: one page back, which first puts away a code or a search (`PlayTab`).
/// - Parameter play: shows a game in the menu's place (`PlayTab`).
///
/// ANDROID: the keyboard is the system's own, which its back gesture puts away: put away with
/// nothing typed, the page is Enter Code and Bluetooth again, as on the iPhone.
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun JoinMenu(stage: MutableState<JoinMenu.Stage>, back: () -> Unit, play: (GameSetup) -> Unit, modifier: Modifier = Modifier) {
  val lobby = LocalOnlineLobby.current
  val nearby = LocalNearbyLobby.current
  val quickActions = LocalQuickActionManager.current
  val showGame by rememberUpdatedState(play)
  val focus = LocalFocusManager.current
  val keyboard = LocalSoftwareKeyboardController.current
  val field = remember { FocusRequester() }

  /// As typed, of any case; `code` is what of it counts.
  var typed by remember { mutableStateOf("") }
  var isJoining by remember { mutableStateOf(false) }
  var nearbyMatch by remember { mutableStateOf<NearbyMatch?>(null) }
  /// A game was found and is on the board, the game's to end from now on. The page is made anew
  /// when the game is left, Enter Code and Bluetooth again.
  var started by remember { mutableStateOf(false) }
  val error = remember { mutableStateOf<String?>(null) }

  val code = CodeSlots.cleaned(typed)

  // MARK: - Doing

  fun showKeyboard() {
    try {
      field.requestFocus()
    } catch (_: Exception) {
      // The field is not on screen yet.
    }
    keyboard?.show()
  }

  fun hideKeyboard() {
    focus.clearFocus()
    keyboard?.hide()
  }

  /// The keyboard comes up once the page is typing (below): the field takes none before.
  fun enterCode() {
    stage.value = JoinMenu.Stage.typing
  }

  fun start(game: GameSetup) {
    if (started) return
    started = true
    showGame(game)
  }

  fun join() {
    val code = CodeSlots.cleaned(typed)
    if (code.length != CodeSlots.length || isJoining) return
    isJoining = true
    Platform.scope.launch {
      try {
        val match = lobby.join(code)
        hideKeyboard()
        start(GameSetup.online(match))
      } catch (cancelled: CancellationException) {
        throw cancelled
      } catch (failure: Exception) {
        error.value = when (failure) {
          OnlineLobbyFailure.noSuchGame -> L("No game has that code.")
          OnlineLobbyFailure.gameIsFull -> L("Someone has already joined that game.")
          else -> failure.onlineMessage(otherwise = "Failed to join the game.")
        }
      } finally {
        isJoining = false
      }
    }
  }

  fun search() {
    nearbyMatch = nearby.search()
    stage.value = JoinMenu.Stage.searching
  }

  /// Puts away the code and the search.
  fun reset() {
    hideKeyboard()
    nearbyMatch?.leave()
    nearbyMatch = null
    typed = ""
    stage.value = JoinMenu.Stage.choosing
  }

  // MARK: - The buttons

  Box(modifier) {
    // What the code is typed into. The slots show it, so the field itself is kept out of sight
    // behind them and only lends its keyboard: drawn clear rather than left out, which would take
    // it from TalkBack, which types into the field it is on, and from the UI tests.
    BasicTextField(
      value = typed,
      // Only what cannot be part of a code is taken out. Letters are left in the case they came
      // in, and made capitals in `code`.
      onValueChange = { typed = if (CodeSlots.cleaned(it) != it.uppercase()) CodeSlots.cleaned(it) else it },
      modifier = Modifier
        .size(1.dp)
        .alpha(0f)
        .focusRequester(field)
        .semantics { contentDescription = L("Game Code") }
        .testTag(A11y.Online.codeField),
      enabled = stage.value == JoinMenu.Stage.typing,
      singleLine = true,
      keyboardOptions = codeEntryKeyboard.copy(keyboardType = KeyboardType.Ascii, imeAction = ImeAction.Go),
      keyboardActions = KeyboardActions(onGo = { join() }),
    )

    MenuButtonStack {
      when (stage.value) {
        JoinMenu.Stage.choosing ->
          MenuButton(
            L("Enter Code"), modifier = Modifier.testTag(A11y.Online.enterCode).morphs(`as` = MenuSlot.featured),
            action = ::enterCode,
          )
        JoinMenu.Stage.typing ->
          // Pressed, it brings the keyboard back.
          MenuButton(
            action = ::showKeyboard,
            modifier = Modifier
              .testTag(A11y.Online.codeSlots)
              .morphs(`as` = MenuSlot.featured)
              .semantics {
                contentDescription = L("Enter Code")
                stateDescription = code
              },
          ) {
            MenuButtonFace(style = MenuButtonLabel.Style.filled) {
              CodeSlots(code = code, modifier = Modifier.alpha(if (isJoining) 0f else 1f))
              if (isJoining) MenuButtonSpinner()
            }
          }
        JoinMenu.Stage.searching ->
          NearbyStatus(match = nearbyMatch, modifier = Modifier.morphs(`as` = MenuSlot.featured))
      }

      MenuPair {
        MenuBackButton(action = back)
        when (stage.value) {
          JoinMenu.Stage.choosing ->
            MenuButton(
              L("Bluetooth"), modifier = Modifier.testTag(A11y.Online.bluetooth).morphs(`as` = MenuSlot.trailing),
              size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined, action = ::search,
            )
          JoinMenu.Stage.typing ->
            MenuButton(
              L("Join"), modifier = Modifier.testTag(A11y.Online.confirmJoin).morphs(`as` = MenuSlot.trailing),
              systemImage = "checkmark", size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined,
              enabled = code.length == CodeSlots.length && !isJoining, action = ::join,
            )
          JoinMenu.Stage.searching -> {}
        }
      }
    }
  }

  OnlineErrorAlert(error)

  // Someone nearby pressed Bluetooth too.
  val found = nearbyMatch
  val isPaired = found?.isPaired
  LaunchedEffect(isPaired) {
    if (found != null && found.isPaired) start(GameSetup.nearby(found))
  }
  // Back, with a code being typed or someone being looked for; never the game's own.
  val now = stage.value
  LaunchedEffect(now) {
    if (now == JoinMenu.Stage.choosing && !started) reset()
    // Enter Code was pressed. Not for an invite's code, which is joined at once.
    if (now == JoinMenu.Stage.typing && !started && !isJoining) showKeyboard()
  }
  // The keyboard put away with nothing typed: Enter Code and Bluetooth again.
  val keyboardIsUp = WindowInsets.isImeVisible
  OnChange(keyboardIsUp) { was, isUp ->
    if (was && !isUp && stage.value == JoinMenu.Stage.typing && typed.isEmpty() && !isJoining) {
      stage.value = JoinMenu.Stage.choosing
    }
  }
  // Another tab was opened while looking.
  DisposableEffect(Unit) {
    onDispose {
      if (!started) nearbyMatch?.leave()
    }
  }
  // An invite link's code (`GameLink`, sent here by `HomeView`): the slots show it, with the
  // spinner, and Join takes it, as if the player had typed it in. Looking nearby stops.
  val invited = quickActions.pendingInvite
  LaunchedEffect(invited) {
    invited ?: return@LaunchedEffect
    quickActions.pendingInvite = null
    if (started || isJoining) return@LaunchedEffect
    nearbyMatch?.leave()
    nearbyMatch = null
    typed = invited
    stage.value = JoinMenu.Stage.typing
    join()
  }
}

/// What the Swift keeps on the view's type: `JoinMenu.Stage`.
object JoinMenu {
  /// What the page is doing. `PlayTab` holds it, since Back first returns to `choosing`.
  enum class Stage {
    /// Enter Code or Bluetooth.
    choosing,
    typing,
    searching,
  }
}

/// Join's featured button while Bluetooth looks for someone: what it is doing, or why it cannot.
@Composable
private fun NearbyStatus(match: NearbyMatch?, modifier: Modifier = Modifier) {
  val trouble = match?.trouble
  val title = when (trouble) {
    null -> L("Searching Nearby")
    NearbyTrouble.off -> L("Bluetooth Is Off")
    NearbyTrouble.denied -> L("Bluetooth Not Allowed")
    // A FaceTime call's alone (`NearbyTrouble.ended`), which Bluetooth never says.
    NearbyTrouble.unsupported, NearbyTrouble.ended -> L("No Bluetooth")
  }
  val caption = when (trouble) {
    null -> L("Ask a friend to press Bluetooth too")
    // ANDROID: the catalogs' words name the iPhone's Control Center; Android's Quick Settings
    // have no line of their own there yet.
    NearbyTrouble.off -> L("Turn it on in Control Center")
    NearbyTrouble.denied -> L("Allow it for Hex Chess in Settings")
    NearbyTrouble.unsupported, NearbyTrouble.ended -> L("This device can't play nearby")
  }
  MenuStatusFace(
    title = title, caption = caption, isBusy = trouble == null,
    modifier = modifier.testTag(A11y.Online.nearbyStatus).semantics { contentDescription = "$title, $caption" },
  )
}
