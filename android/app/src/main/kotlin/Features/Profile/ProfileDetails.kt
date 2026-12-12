package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.isSpecified
import androidx.compose.ui.layout.AlignmentLine
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.LastBaseline
import androidx.compose.ui.layout.layout
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/// The top of a signed-in player's profile, which stays in place as the achievements scroll
/// (`ProfileView`): their picture and name, and their rating and flag side by side.
@Composable
fun ProfileDetails(
  /// Shown when no Google account gives the player a picture.
  playGamesImage: PlatformImage?,
  modifier: Modifier = Modifier,
) {
  Column(modifier, verticalArrangement = Arrangement.spacedBy(24.dp)) {
    ProfileHeader(playGamesImage = playGamesImage)
    ProfileStats()
  }
}

/// What a signed-in player can do with their account, under their achievements. For a player
/// without Play Games (an account from an iPhone, reached some other way), signing out and
/// deleting the account. A Play Games player signs out with Play Games and has the account Play
/// Games gave them, so they get neither.
@Composable
fun ProfileAccountButtons(modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  if (account.isPlayGamesAccount) {
    PlayGamesNote(modifier)
  } else {
    LegacyAccountButtons(modifier)
  }
}

/// Word of how a Play Games player is signed in, and of a Google account linked to the account.
///
// ANDROID: the iPhone's "Link Google Account" stands here, so that a Game Center player reaches
// the same account on Android. Linking a Google account for players coming from an iPhone is
// still to do: it needs Google's sign-in sheet (Credential Manager), which `Account.linkGoogle`
// waits for, and Play Games' proof asked with the `openid` scope (`PlayGamesManager.identityProof`).
@Composable
private fun PlayGamesNote(modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    ProfileLabel(LPlayGames("Signed in with Game Center"), systemImage = "gamecontroller.fill")
    if (account.hasGoogle) ProfileLabel(L("Google Account Linked"), systemImage = "checkmark.circle.fill")
    ProfileError()
  }
}

/// A line of small quiet words after a symbol: SwiftUI's `Label`, at `.footnote`.
@Composable
private fun ProfileLabel(text: String, systemImage: String) {
  val quiet = SystemColors.secondaryLabel(isSystemInDarkTheme())
  Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
    Symbol(systemImage, size = Font.footnote.size, color = quiet)
    ProfileText(text, Font.footnote, color = quiet)
  }
}

/// Signing out and deleting the account: for a player who signed in with Apple, Google or an
/// email address and has not moved to Play Games.
@Composable
private fun LegacyAccountButtons(modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  var confirmsDeletion by remember { mutableStateOf(false) }
  Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    Row(Modifier.widthIn(max = MenuButtonLabel.width.dp).fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
      ProfileButton(L("Sign Out"), onClick = { account.signOut() }, modifier = Modifier.weight(1f).testTag(A11y.Profile.signOut))
      ProfileButton(
        L("Delete Account"), onClick = { confirmsDeletion = true }, destructive = true,
        modifier = Modifier.weight(1f).testTag(A11y.Profile.deleteAccount),
      )
    }
    ProfileError()
  }
  if (confirmsDeletion) {
    Alert(
      title = L("Delete Account"),
      message = L("Are you sure you want to delete your account? This action cannot be undone."),
      buttons = listOf(AlertButton(L("Delete")) { account.deleteAccount() }, AlertButton(L("Cancel"), isCancel = true)),
      onDismiss = { confirmsDeletion = false },
    )
  }
}

/// What went wrong signing in or linking, if anything.
@Composable
fun ProfileError(modifier: Modifier = Modifier) {
  val account = LocalAccount.current
  if (account.errorMessage.isNotEmpty()) {
    ProfileText(
      account.errorMessage, Font.footnote, modifier = modifier,
      color = SystemColors.red(isSystemInDarkTheme()), alignment = TextAlign.Center,
    )
  }
}

// MARK: - The profile's look

/// One of the profile's cards: a step off the menu's white, or its dark page, with round corners,
/// like the leaderboard's list.
fun Modifier.profileCard(): Modifier = composed {
  val shape = RoundedRectangle(20.0)
  clip(shape).background(LeaderboardList.card(dark = isSystemInDarkTheme()), shape)
}

/// SwiftUI's `Divider`: a hairline in the system's separator colour, across what it is given, or
/// down it (`vertical`).
@Composable
fun ProfileDivider(modifier: Modifier = Modifier, vertical: Boolean = false) {
  val hairline = with(LocalDensity.current) { 1.toDp() }
  val line = if (vertical) modifier.fillMaxHeight().width(hairline) else modifier.fillMaxWidth().height(hairline)
  Box(line.background(SystemColors.separator(isSystemInDarkTheme())))
}

/// One of the profile's buttons: the iPhone's large capsule (`profileButtonStyle(prominent:)`,
/// glass there). A `prominent` one, the thing to press, is filled with the accent under white
/// words. The rest stand off the page as the iPhone's glass does: the raised colour inside a
/// hairline, their words in the accent's, or red for a `destructive` one.
@Composable
fun ProfileButton(
  text: String,
  onClick: () -> Unit,
  modifier: Modifier = Modifier,
  prominent: Boolean = false,
  destructive: Boolean = false,
  /// A symbol before the words (a `Label`'s).
  systemImage: String? = null,
) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  val words = when {
    prominent -> Color.White
    destructive -> SystemColors.red(dark)
    else -> theme.words(dark = dark)
  }
  val face = when {
    prominent -> Modifier.background(theme.accent, Capsule)
    else -> Modifier
      .background(if (dark) SystemColors.systemGray5(dark = true) else Color.White, Capsule)
      .border(Dp.Hairline, SystemColors.separator(dark), Capsule)
  }
  Box(
    modifier
      // Fainter than the game-over card's, as every button's shadow is.
      .shadow(color = Color.Black.opacity(if (prominent) 0.08 else 0.06), radius = 8.0, y = 2.0)
      .clip(Capsule)
      .then(face)
      .clickable(role = Role.Button, onClick = onClick)
      .height(ProfileButton.height.dp)
      .padding(horizontal = 20.dp),
    contentAlignment = Alignment.Center,
  ) {
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
      if (systemImage != null) Symbol(systemImage, size = Font.body.size, color = words)
      ProfileText(
        text, Font.body, weight = if (prominent) Font.Weight.semibold else Font.Weight.medium, color = words,
        alignment = TextAlign.Center, lineLimit = 1, minimumScaleFactor = 0.7,
      )
    }
  }
}

object ProfileButton {
  /// As tall as the iPhone's large button.
  const val height: Double = 50.0
}

/// Words on the profile and the leaderboard, in one of the iPhone's text styles, at the iPhone's
/// size: the Swift's `Text(…).font(.phone(.title, design: .serif, weight: .semibold))` is
/// `ProfileText(…, Font.title, design = Font.Design.serif, weight = Font.Weight.semibold)`. A line
/// stands as tall as it does there, whatever Android's own font would give it, so that what is
/// stacked comes out where the iPhone has it. In the page's ink unless a `color` is given.
@Composable
fun ProfileText(
  text: String,
  font: Font,
  modifier: Modifier = Modifier,
  design: Font.Design = font.design,
  weight: Font.Weight = font.weight,
  color: Color = Color.Unspecified,
  alignment: TextAlign? = null,
  lineLimit: Int = Int.MAX_VALUE,
  minimumScaleFactor: Double = 1.0,
  monospacedDigit: Boolean = font.monospacedDigits,
  /// Extra room between letters, in points.
  tracking: Double = 0.0,
) {
  val ink = if (color.isSpecified) color else SystemColors.label(isSystemInDarkTheme())
  val shaped = font.copy(design = design)
  // A text style follows the phone's text size, as it does on the iPhone; a size given outright
  // (`Font.system`), a letter in a shape, stays what it is.
  val size = if (font.isTextStyle) font.size.sp else with(LocalDensity.current) { font.size.dp.toSp() }
  val style = TextStyle(
    color = ink,
    fontSize = size,
    fontFamily = shaped.fontFamily,
    fontWeight = FontWeight(weight.value),
    fontFeatureSettings = if (monospacedDigit) "tnum" else null,
    letterSpacing = if (tracking != 0.0) tracking.sp else TextUnit.Unspecified,
    lineHeight = size * (ProfileText.lineHeight(of = font, oneLine = lineLimit == 1) / font.size),
    lineHeightStyle = LineHeightStyle(alignment = LineHeightStyle.Alignment.Center, trim = LineHeightStyle.Trim.None),
    platformStyle = PlatformTextStyle(includeFontPadding = false),
    textAlign = alignment ?: TextAlign.Unspecified,
  )
  // A paragraph's lines are a leading apart, but it stands only as tall as the iPhone has it: its
  // first and last lines as close to what is above and below as a line alone.
  val spare = if (lineLimit == 1) 0.0 else ProfileText.lineHeight(of = font, oneLine = false) - ProfileText.lineHeight(of = font, oneLine = true)
  val trimmed = if (spare <= 0) modifier else modifier.layout { measurable, constraints ->
    val placeable = measurable.measure(constraints)
    val cut = (size * (spare / font.size)).roundToPx()
    val lines = buildMap<AlignmentLine, Int> {
      for (line in listOf(FirstBaseline, LastBaseline)) {
        val at = placeable[line]
        if (at != AlignmentLine.Unspecified) put(line, at - cut / 2)
      }
    }
    layout(placeable.width, placeable.height - cut, alignmentLines = lines) { placeable.place(0, -cut / 2) }
  }
  BasicText(
    text = text, modifier = trimmed, style = style,
    maxLines = lineLimit, softWrap = lineLimit != 1, overflow = TextOverflow.Ellipsis,
    autoSize = if (minimumScaleFactor < 1.0) {
      TextAutoSize.StepBased(minFontSize = size * minimumScaleFactor, maxFontSize = size, stepSize = 0.5.sp)
    } else {
      null
    },
  )
}

object ProfileText {
  /// How tall the iPhone stands a line of `of`: one line alone (`IosLineHeight`), or each line of
  /// a paragraph, which it spaces by the text style's leading.
  fun lineHeight(of: Font, oneLine: Boolean): Double {
    val alone = of.size * 1.193
    if (!of.isTextStyle) return alone
    if (oneLine) return IosLineHeight.of(of) ?: alone
    return when (of.size) {
      34.0 -> 41.0
      28.0 -> 34.0
      22.0 -> 28.0
      20.0 -> 25.0
      17.0 -> 22.0
      16.0 -> 21.0
      15.0 -> 20.0
      13.0 -> 18.0
      12.0 -> 16.0
      11.0 -> 13.0
      else -> alone
    }
  }
}
