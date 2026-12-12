package com.owlorchard.hexchess

import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.ripple
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.layoutId
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlin.math.max
import kotlin.math.roundToInt

/// The bar across the top of each tab: at the left what the tab shows there (`leading`, the puzzle
/// streak) or its buttons (`leadingButtons`, the trophy or the way back, Learn's contents); at the
/// right its own buttons (`trailingButtons`) and the settings button, which every tab has there;
/// in the middle what is shown for information (`middle`, the main menu's rating).
///
/// The buttons are drawn bare, large and in the accent colour, where the iPhone's navigation bar
/// puts its own (`TopBarInset`): their middles 30 points under the status bar, the first 57 in
/// from the leading edge and the gear 60 from the trailing one. A tab starts with it:
/// `Column { HomeTopBar(…); page }`.
///
/// ANDROID: on an iPhone Duo the system moves the bar's buttons down the side or beside the tab
/// bar, in Liquid Glass, and a page hears of it (`leadingButtonsMoved`). Here they are always
/// along the top, beside a `NavigationRail` too, and `leadingButtonsMoved` stays false. `middle` is
/// in the middle of the row in every window: no tabs run along the top of a tablet here.
@Composable
fun HomeTopBar(
  modifier: Modifier = Modifier,
  leadingButtonsMoved: MutableState<Boolean>? = null,
  leading: (@Composable () -> Unit)? = null,
  leadingButtons: (@Composable () -> Unit)? = null,
  trailingButtons: (@Composable () -> Unit)? = null,
  middle: (@Composable () -> Unit)? = null,
) {
  val theme = LocalAppTheme.current
  // The home screen shows the settings over everything, the tab bar too (`SettingsPopup`).
  val shared = LocalSettingsPopup.current
  val own = remember { mutableStateOf(false) }
  val isShowingSettings = shared ?: own
  if (leadingButtonsMoved != null) SideEffect { if (leadingButtonsMoved.value) leadingButtonsMoved.value = false }
  val isTablet = LocalWindowShape.current.widthClass == WindowClass.expanded

  CompositionLocalProvider(
    LocalTopBarIconSize provides if (isTablet) TopBarInset.iconOnIPad else null,
    // A bare item's colour: the theme's accent.
    LocalContentColor provides theme.accent,
  ) {
    Layout(
      content = {
        Box(Modifier.layoutId(Slot.leadingButtons)) { leadingButtons?.invoke() }
        Box(Modifier.layoutId(Slot.leading)) { leading?.invoke() }
        Box(Modifier.layoutId(Slot.middle)) { middle?.invoke() }
        Row(Modifier.layoutId(Slot.trailingButtons), verticalAlignment = Alignment.CenterVertically) { trailingButtons?.invoke() }
        Box(Modifier.layoutId(Slot.settings)) { SettingsButton(isShowingSettings = isShowingSettings) }
      },
      modifier = modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top)),
    ) { measurables, constraints ->
      // Each as large as it likes.
      val free = Constraints(maxWidth = constraints.maxWidth)
      val placed = measurables.associate { it.layoutId to it.measure(free) }
      val width = constraints.maxWidth
      val middleY = TopBarInset.iconMiddle.dp.toPx().roundToInt()
      fun dp(value: Double) = value.dp.toPx().roundToInt()
      layout(width, HomeTopBar.height.dp.roundToPx()) {
        val buttons = placed.getValue(Slot.leadingButtons)
        val shown = placed.getValue(Slot.leading)
        val centre = placed.getValue(Slot.middle)
        val others = placed.getValue(Slot.trailingButtons)
        val settings = placed.getValue(Slot.settings)
        // The first leading button's icon has its middle where the iPhone's has: a button is as
        // wide as the largest of the icons (`TopCornerIcon`), so each stands where the last stood.
        val buttonsX = max(0, dp(TopBarInset.leadingMiddle) - buttons.width / 2)
        buttons.placeRelative(buttonsX, middleY - buttons.height / 2)
        // What is shown for information is the outermost only where no buttons are before it.
        val shownX = if (buttons.width > 0) buttonsX + buttons.width + dp(TopBarInset.gap) else dp(TopBarInset.leading)
        shown.placeRelative(shownX, middleY - shown.height / 2)
        centre.placeRelative((width - centre.width) / 2, middleY - centre.height / 2)
        val settingsX = width - dp(TopBarInset.trailingMiddle) - settings.width / 2
        settings.placeRelative(settingsX, middleY - settings.height / 2)
        others.placeRelative(settingsX - dp(TopBarInset.gap) - others.width, middleY - others.height / 2)
      }
    }
  }

  // Outside the home screen (a tab drawn alone) the bar shows the settings itself.
  if (shared == null && own.value) {
    Dialog(onDismissRequest = { own.value = false }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
      SettingsPopup(isPresented = own, dimsScreen = false)
    }
  }
}

object HomeTopBar {
  /// The bar's height under the status bar, which the page starts under.
  // ANDROID: the iPhone's navigation bar is 44 tall and its large icons reach 9 past its foot,
  // over the page. Here the bar is tall enough to hold them, so a press anywhere on an icon is in
  // the bar, and a page under it starts clear of them.
  const val height: Double = 56.0
}

private enum class Slot { leadingButtons, leading, middle, trailingButtons, settings }

/// The name of the tab or page at the left of the top bar, the same size on every tab.
@Composable
fun TopBarTitle(title: String, modifier: Modifier = Modifier) {
  val style = TextStyle(
    color = SystemColors.label(SystemColors.current), fontSize = 26.sp, fontWeight = FontWeight.SemiBold, fontFamily = FontFamily.Serif,
  )
  BasicText(
    title, modifier, style, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
    autoSize = TextAutoSize.StepBased(minFontSize = (26 * 0.7).sp, maxFontSize = 26.sp, stepSize = 0.5.sp),
  )
}

/// A plain icon for a top-bar button: bare and large, in the colour around it, the accent
/// (`HomeGlyph` draws it, at the iPhone's size).
///
/// `sizedFor`: symbols that take this one's place where it stands: the Play tab's trophy and its
/// way back, and the other tabs' icons at the top left (`TopCornerIcon`). The icon is as wide and
/// as tall as the largest of them, so that each stands where the last stood.
@Composable
fun TopBarIcon(
  systemName: String,
  modifier: Modifier = Modifier,
  sizedFor: List<String> = emptyList(),
  color: Color = LocalContentColor.current,
) {
  val scale = (LocalTopBarIconSize.current ?: TopBarIcon.size) / TopBarIcon.size
  var width = 44.0
  var height = 44.0
  for (symbol in sizedFor + systemName) {
    val extent = HomeGlyphs.size(symbol)
    width = max(width, extent.width * scale)
    height = max(height, extent.height * scale)
  }
  Box(modifier.size(width.dp, height.dp), contentAlignment = Alignment.Center) {
    HomeGlyph(systemName, scale = scale, color = color)
  }
}

object TopBarIcon {
  /// The icon's font size on the iPhone, bare: its glyph stands about 45 points tall.
  const val size: Double = 34.0
}

/// The gear, which opens the settings: a pop-up over whatever is showing (`SettingsPopup`).
@Composable
private fun SettingsButton(isShowingSettings: MutableState<Boolean>) {
  val label = L("Settings")
  Box(
    modifier = Modifier
      .testTag(A11y.Menu.settings)
      .semantics { contentDescription = label }
      .clickable(
        interactionSource = remember { MutableInteractionSource() },
        indication = ripple(bounded = false, radius = 30.dp),
        role = Role.Button,
      ) { isShowingSettings.value = true },
    contentAlignment = Alignment.Center,
  ) {
    TopBarIcon(systemName = "gearshape.fill")
  }
}
