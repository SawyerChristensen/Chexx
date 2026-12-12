package com.owlorchard.hexchess

import androidx.compose.animation.core.Animatable
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.toSize
import kotlin.math.abs

/// One of the menu's buttons: its face (`MenuButtonLabel`, or anything in a `MenuButtonFace`) and
/// how it answers a press, the Swift's `Button { action } label: { … }` under
/// `MenuButtonPressStyle`: pressed in a little as the finger goes down, and, as the button goes
/// off, the knock of a piece put down and a tap (`MenuPressFeedback`). Nothing else is drawn for a
/// press: no ripple crosses a hexagon button.
///
///     MenuButton(action = { play(GameSetup.cpu(resume = false)) }, modifier = Modifier.testTag(A11y.Menu.newGame)) {
///       MenuButtonLabel(L("New Game"))
///     }
///
/// A button that cannot be pressed (`enabled` false) is faded, as Join's is until its code is
/// whole.
@Composable
fun MenuButton(action: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true, label: @Composable () -> Unit) {
  val feedback = LocalMenuPressFeedback.current
  val interaction = remember { MutableInteractionSource() }
  val isPressed by interaction.collectIsPressedAsState()
  val pressedIn = remember { Animatable(1f) }
  LaunchedEffect(isPressed) {
    if (isPressed) feedback?.warmUp()
    pressedIn.animateTo(if (isPressed) MenuButtonPress.pressedScale else 1f, MenuButtonPress.pace.spec())
  }
  Box(
    modifier = modifier
      // Drawn smaller, not laid out or placed smaller: where the button stands is what a page's
      // turn goes by (`MenuMorph`).
      .drawWithContent {
        val pressed = pressedIn.value
        if (pressed == 1f) drawContent() else scale(pressed) { this@drawWithContent.drawContent() }
      }
      .then(if (enabled) Modifier else Modifier.alpha(MenuButtonPress.disabledOpacity))
      // The press area is the hexagon's (the Swift's `contentShape`): a touch in a corner the
      // pointed ends leave empty presses nothing.
      .pointerInput(Unit) {
        awaitPointerEventScope {
          while (true) {
            awaitPointerEvent(PointerEventPass.Initial).changes.forEach { touch ->
              if (touch.changedToDown() && !MenuButtonPress.isOnHexagon(touch.position, size.toSize())) touch.consume()
            }
          }
        }
      }
      .clickable(interactionSource = interaction, indication = null, enabled = enabled, role = Role.Button) {
        HapticManager.playImpact(HapticManager.ImpactStyle.medium)
        feedback?.play()
        action()
      },
    propagateMinConstraints = true,
  ) {
    label()
  }
}

/// The same, for a button that is only its words:
/// `MenuButton(L("Online"), size = MenuButtonLabel.Size.regular, style = MenuButtonLabel.Style.outlined) { open(Page.online) }`.
@Composable
fun MenuButton(
  title: String,
  modifier: Modifier = Modifier,
  systemImage: String? = null,
  size: MenuButtonLabel.Size = MenuButtonLabel.Size.large,
  style: MenuButtonLabel.Style = MenuButtonLabel.Style.filled,
  isWaiting: Boolean = false,
  enabled: Boolean = true,
  action: () -> Unit,
) {
  MenuButton(action = action, modifier = modifier, enabled = enabled) {
    MenuButtonLabel(title, systemImage = systemImage, size = size, style = style, isWaiting = isWaiting)
  }
}

/// The measures of a press (`MenuButtonPressStyle`'s `PressedIn`).
object MenuButtonPress {
  /// How far in a button goes while a finger is on it.
  const val pressedScale: Float = 0.97f

  /// How it goes in and comes back.
  val pace: Animation get() = Animation.snappy(duration = 0.15)

  /// How much of a button that cannot be pressed shows (the Swift's Join, short of its code).
  const val disabledOpacity: Float = 0.45f

  /// Whether `point` is on a button of `size`'s shape (`HexagonEdgeRectangleShape`), not in one of
  /// the corners its pointed ends leave empty: an end slopes in by half of how far the point is
  /// from the button's middle line.
  internal fun isOnHexagon(point: Offset, size: Size): Boolean {
    val slope = abs(point.y - size.height / 2) / 2
    return point.y in 0f..size.height && point.x >= slope && point.x <= size.width - slope
  }
}

/// What a press of one of the menu's buttons sounds like: the knock of a piece put down (the
/// board's move sound, quiet with Settings ▸ Sound Effects off). The medium tap that goes with it
/// is `MenuButton`'s (`HapticManager`), whoever the knock is.
///
/// One for the app, from `AppComposition`, playing on the app's `SoundEffects`: `knock` is
/// `{ sounds.play(.move) }`.
class MenuPressFeedback(private val knock: () -> Unit, private val settings: UserDefaults = UserDefaults.standard) {
  /// A finger went down on a button. Nothing to ready on Android.
  fun warmUp() {}

  /// The button went off.
  fun play() {
    // Read each time, so turning sounds off takes effect at once. On by default, as the
    // settings switch shows it.
    if (!settings.isOn(SharedSetting.soundEffectsEnabled)) return
    knock()
  }
}

/// The knock of the menu's buttons. Without one (a preview) they are silent.
val LocalMenuPressFeedback = compositionLocalOf<MenuPressFeedback?> { null }
