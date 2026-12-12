package com.owlorchard.hexchess

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/// The player's preferences: the theme, what the board shows, what the app plays, and whether it
/// says when it is your turn online or the day's puzzle is ready. Grouped rows as the iPhone's
/// settings have them: white cards on the pop-up's grey, a symbol in the accent before each name.
///
/// The gear shows them in a pop-up over the menu (`SettingsPopup`).
///
/// `isCompact`: rows and gaps a little tighter, for a pop-up in half of a partly folded screen.
// ANDROID: the switches are Material's, in the theme's accent. Turned off in the system's
// settings since, the two notification switches are not shown off here as they are on the iPhone:
// `SettingsNotifications` has no way to ask.
@Composable
fun SettingsView(modifier: Modifier = Modifier, isCompact: Boolean = false) {
  val highlightEnabled = rememberSetting(SharedSetting.highlightEnabled)
  val lowMotionEnabled = rememberSetting(SharedSetting.lowMotionEnabled)
  val coordinatesEnabled = rememberSetting(SharedSetting.coordinatesEnabled)
  val backgroundMusicEnabled = rememberSetting(SettingsKey.backgroundMusicEnabled, default = true)
  val soundEffectsEnabled = rememberSetting(SharedSetting.soundEffectsEnabled)
  val playerTurnNotifEnabled = rememberSetting(SettingsKey.playerTurnNotifEnabled, default = false)
  val puzzleReminderEnabled = rememberSetting(SettingsKey.dailyPuzzleReminderEnabled, default = false)
  val theme = rememberTheme()
  val notifications = LocalSettingsNotifications.current

  // ANDROID: a card in half of a folded phone is narrower than any iPhone's: there the rows keep
  // less room at their sides and between their parts, so that the themes fit beside their name.
  BoxWithConstraints(modifier = modifier) {
    val row = if (maxWidth < SettingRowSizes.narrowUnder.dp) SettingRowSizes.narrow(isCompact) else SettingRowSizes.regular(isCompact)
    Column(verticalArrangement = Arrangement.spacedBy(if (isCompact) 12.dp else 20.dp)) {
      SettingsGroup {
        Row(
          modifier = Modifier.fillMaxWidth().heightIn(min = row.minHeight.dp).padding(horizontal = row.side.dp, vertical = 6.dp),
          horizontalArrangement = Arrangement.spacedBy(row.gap.dp),
          verticalAlignment = Alignment.CenterVertically,
        ) {
          SettingLabel(L("Theme"), systemImage = "paintpalette", row = row, modifier = Modifier.weight(1f), fitsOneLine = true)
          ThemePicker(selection = theme, spacing = row.swatchGap.dp)
        }
      }
      SettingsGroup {
        SettingRow(L("Show Legal Moves"), "hexagon", highlightEnabled, A11y.Settings.highlightToggle, row)
        RowSeparator(row)
        SettingRow(L("Show Coordinates"), "textformat.abc", coordinatesEnabled, A11y.Settings.coordinatesToggle, row)
        RowSeparator(row)
        SettingRow(L("Low Motion"), "tortoise", lowMotionEnabled, A11y.Settings.lowMotionToggle, row)
      }
      SettingsGroup {
        SettingRow(L("Background Music"), "music.note", backgroundMusicEnabled, A11y.Settings.backgroundMusicToggle, row)
        RowSeparator(row)
        SettingRow(L("Sound Effects"), "speaker.wave.2", soundEffectsEnabled, A11y.Settings.soundEffectsToggle, row)
      }
      SettingsGroup {
        SettingRow(L("Online Turn Notification"), "bell.badge", playerTurnNotifEnabled, A11y.Settings.turnNotificationToggle, row) { isOn ->
          // Off takes this device off the server's list; on puts it back. Turning it on asks for
          // the system's permission; refused, it goes back off.
          notifications.turnNotificationsChanged(isOn) { granted -> if (!granted) playerTurnNotifEnabled.value = false }
        }
        RowSeparator(row)
        SettingRow(L("Daily Puzzle Reminder"), "puzzlepiece", puzzleReminderEnabled, A11y.Settings.puzzleReminderToggle, row) { isOn ->
          notifications.puzzleReminderChanged(isOn) { granted -> if (!granted) puzzleReminderEnabled.value = false }
        }
      }
    }
  }
}

/// A row's sizes: the least it is tall, the room at its sides, and between its symbol, its name
/// and its switch.
data class SettingRowSizes(val minHeight: Double, val side: Double, val gap: Double, val swatchGap: Double) {
  companion object {
    /// The iPhone's: 50 tall, 44 where the card is closed up.
    fun regular(isCompact: Boolean) = SettingRowSizes(minHeight = if (isCompact) 44.0 else 50.0, side = 16.0, gap = 12.0, swatchGap = 12.0)

    fun narrow(isCompact: Boolean) = SettingRowSizes(minHeight = if (isCompact) 44.0 else 50.0, side = 12.0, gap = 8.0, swatchGap = 4.0)

    /// A card's rows are narrow under this width: the Theme row no longer fits at the iPhone's sizes.
    const val narrowUnder = 280.0

    /// The width every symbol is drawn in the middle of, so that the names line up.
    const val symbol = 28.0
  }
}

/// What the two notification switches ask of the rest of the app as they change: the system's
/// permission, the server's list, the week's reminders. `AppComposition` hands the live one down;
/// without one (a preview) a switch only keeps its choice.
interface SettingsNotifications {
  /// Online Turn Notification changed. `granted` hears false if the player refused notifications.
  fun turnNotificationsChanged(isOn: Boolean, granted: (Boolean) -> Unit) {}

  /// Daily Puzzle Reminder changed.
  fun puzzleReminderChanged(isOn: Boolean, granted: (Boolean) -> Unit) {}
}

val LocalSettingsNotifications = staticCompositionLocalOf<SettingsNotifications> { object : SettingsNotifications {} }

/// Rows on one rounded card, as a grouped list draws a section.
@Composable
private fun SettingsGroup(content: @Composable ColumnScope.() -> Unit) {
  val shape = RoundedRectangle(cornerRadius = 14.0)
  Column(
    modifier = Modifier.fillMaxWidth().clip(shape).background(SystemColors.tertiarySystemBackground(SystemColors.current)),
    content = content,
  )
}

/// The hairline between two rows of a group, starting where their names do: 56 in at the iPhone's
/// sizes.
@Composable
private fun RowSeparator(row: SettingRowSizes) {
  val hairline = (1f / LocalDensity.current.density).coerceAtLeast(0.33f).dp
  val start = (row.side + SettingRowSizes.symbol + row.gap).dp
  Box(Modifier.padding(start = start).fillMaxWidth().height(hairline).background(SystemColors.separator(SystemColors.current)))
}

/// A switch's row: the whole row takes the press.
@Composable
private fun SettingRow(
  title: String, systemImage: String, isOn: MutableState<Boolean>, identifier: String, row: SettingRowSizes,
  onChange: (Boolean) -> Unit = {},
) {
  Row(
    modifier = Modifier
      .fillMaxWidth()
      .toggleable(value = isOn.value, role = Role.Switch) {
        isOn.value = it
        onChange(it)
      }
      .testTag(identifier)
      .heightIn(min = row.minHeight.dp)
      // A name over two lines keeps clear of the hairlines.
      .padding(horizontal = row.side.dp, vertical = 3.dp),
    horizontalArrangement = Arrangement.spacedBy(row.gap.dp),
    verticalAlignment = Alignment.CenterVertically,
  ) {
    SettingLabel(title, systemImage = systemImage, row = row, modifier = Modifier.weight(1f))
    SettingSwitch(isOn = isOn.value)
  }
}

/// A switch the iPhone's shape: a capsule, the theme's accent while on and grey while off, and in
/// it a white capsule that slides across. The row it is in takes the press and says what it is.
// ANDROID: Material's switch has a thumb that grows and shrinks and an outline while off; Sawyer
// wanted the iPhone's look (December 2026).
@Composable
private fun SettingSwitch(isOn: Boolean, modifier: Modifier = Modifier) {
  val theme = LocalAppTheme.current
  val dark = SystemColors.current
  val lowMotionEnabled by rememberSetting(SharedSetting.lowMotionEnabled)
  val isStill = lowMotionEnabled || LocalReduceMotion.current
  val slide by animateFloatAsState(
    targetValue = if (isOn) 1f else 0f,
    animationSpec = if (isStill) snap() else spring(dampingRatio = 0.8f, stiffness = 500f),
    label = "switch",
  )
  val track = lerp(SystemColors.systemGray3(dark), theme.accent, slide.coerceIn(0f, 1f))
  val isRightToLeft = LocalLayoutDirection.current == LayoutDirection.Rtl
  Canvas(modifier.size(width = 64.dp, height = 28.dp)) {
    drawRoundRect(track, cornerRadius = CornerRadius(size.height / 2))
    val inset = 2.dp.toPx()
    val thumb = Size(38.dp.toPx(), size.height - inset * 2)
    val travel = size.width - inset * 2 - thumb.width
    val along = if (isRightToLeft) 1f - slide else slide
    val corner = Offset(inset + travel * along, inset)
    val round = CornerRadius(thumb.height / 2)
    // The thumb stands a little off its track.
    drawRoundRect(Color.Black.copy(alpha = 0.1f), topLeft = corner + Offset(0f, 1.dp.toPx()), size = thumb, cornerRadius = round)
    drawRoundRect(Color.White, topLeft = corner, size = thumb, cornerRadius = round)
  }
}

/// A setting's name with its symbol in the accent color. The symbols share one width, so the
/// names line up however wide each symbol is.
///
/// `fitsOneLine`: the name is made smaller rather than broken, where what is beside it leaves it
/// little room.
@Composable
private fun SettingLabel(title: String, systemImage: String, row: SettingRowSizes, modifier: Modifier = Modifier, fitsOneLine: Boolean = false) {
  val theme = LocalAppTheme.current
  Row(modifier = modifier, horizontalArrangement = Arrangement.spacedBy(row.gap.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.width(SettingRowSizes.symbol.dp), contentAlignment = Alignment.Center) {
      if (systemImage == "textformat.abc") {
        // The symbol is the three letters themselves.
        Text("Abc", style = TextStyle(color = theme.accent, fontSize = 16.sp), maxLines = 1, softWrap = false, modifier = Modifier.wrapContentWidth(unbounded = true))
      } else {
        HomeGlyph(systemImage, color = theme.accent, modifier = Modifier.wrapContentWidth(unbounded = true))
      }
    }
    if (fitsOneLine) {
      Text(
        title, style = SettingsText.body, color = SystemColors.label(SystemColors.current), maxLines = 1, softWrap = false,
        autoSize = TextAutoSize.StepBased(minFontSize = 11.sp, maxFontSize = SettingsText.body.fontSize, stepSize = 0.5.sp),
      )
    } else {
      Text(title, style = SettingsText.body, color = SystemColors.label(SystemColors.current))
    }
  }
}

/// The settings' words: the iPhone's body and headline, in the phone's own face.
object SettingsText {
  val body = TextStyle(fontSize = 17.sp, lineHeight = 22.sp)
  val headline = TextStyle(fontSize = 17.sp, lineHeight = 22.sp, fontWeight = FontWeight.SemiBold)
}
