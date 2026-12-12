package com.owlorchard.hexchess

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawOutline
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.sqrt

/// The top of the profile: the player's picture in a hexagon, as the leaderboard shows it, and
/// their name under it.
///
/// A Play Games player's name is their Play Games name (the server names them at sign-in), with
/// nothing to edit; that they signed in with Play Games is said under the achievements
/// (`ProfileAccountButtons`). Their picture opens their achievements in Play Games. A player
/// without Play Games names themself, with the pencil beside it.
@Composable
fun ProfileHeader(
  /// Shown when no Google account gives the player a picture.
  playGamesImage: PlatformImage?,
  modifier: Modifier = Modifier,
) {
  val account = LocalAccount.current
  val playGames = LocalPlayGamesManager.current
  Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    // The picture; for a Play Games player, the way to Play Games. Only the hexagon takes the tap,
    // not the corners of its frame.
    val label = "Play Games"
    ProfileAvatar(
      image = playGamesImage, url = account.profileImageURL, name = account.displayName, width = ProfileAvatar.width,
      modifier = if (account.isPlayGamesAccount) {
        Modifier.clip(FlatHexagon).clickable(role = Role.Button) { playGames.showAchievements() }
          .semantics { contentDescription = label }.testTag(A11y.Profile.picture)
      } else {
        Modifier.clearAndSetSemantics {}
      },
    )
    if (account.isPlayGamesAccount) ProfileName(account.displayName) else EditableName()
  }
}

/// A player's name under their picture, in the menu's serif.
@Composable
fun ProfileName(name: String, modifier: Modifier = Modifier) {
  ProfileText(
    name, Font.title, modifier = modifier.testTag(A11y.Profile.name),
    design = Font.Design.serif, weight = Font.Weight.semibold, alignment = TextAlign.Center,
    lineLimit = 1, minimumScaleFactor = 0.6,
  )
}

/// A player's own name, where Play Games gives none, and the pencil that turns it into a field to
/// change it.
@Composable
private fun EditableName() {
  val account = LocalAccount.current
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  val track = MenuBackground.track(dark = dark, theme = theme)
  var isEditing by remember { mutableStateOf(false) }
  var newName by remember { mutableStateOf("") }
  if (isEditing) {
    val focus = remember { FocusRequester() }
    var hadFocus by remember { mutableStateOf(false) }
    val finish = {
      val name = newName.trim()
      if (name.isNotEmpty()) account.rename(to = name)
      isEditing = false
    }
    val style = TextStyle(
      color = SystemColors.label(dark), fontSize = Font.title3.size.sp, fontFamily = FontFamily.Serif, textAlign = TextAlign.Center,
    )
    BasicTextField(
      value = newName,
      onValueChange = { newName = it },
      modifier = Modifier.widthIn(max = 300.dp).fillMaxWidth().focusRequester(focus).onFocusChanged {
        // Tapping away leaves the name as it was.
        if (it.isFocused) hadFocus = true else if (hadFocus) isEditing = false
      },
      textStyle = style,
      singleLine = true,
      cursorBrush = SolidColor(theme.words(dark = dark)),
      keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words, autoCorrectEnabled = false, imeAction = ImeAction.Done),
      keyboardActions = KeyboardActions(onDone = { finish() }),
      decorationBox = { field ->
        Box(Modifier.background(track, Capsule).padding(horizontal = 16.dp, vertical = 10.dp), contentAlignment = Alignment.Center) {
          if (newName.isEmpty()) {
            ProfileText(
              L("Enter new display name"), Font.title3, design = Font.Design.serif,
              color = SystemColors.tertiaryLabel(dark), alignment = TextAlign.Center, lineLimit = 1, minimumScaleFactor = 0.6,
            )
          }
          field()
        }
      },
    )
    LaunchedEffect(Unit) { focus.requestFocus() }
  } else {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
      ProfileName(account.displayName, Modifier.weight(1f, fill = false))
      val label = L("Enter new display name")
      Box(
        Modifier
          .clip(CircleShape)
          .background(track)
          .clickable(role = Role.Button) {
            newName = account.displayName
            isEditing = true
          }
          .semantics { contentDescription = label }
          .testTag(A11y.Profile.editName)
          .padding(8.dp),
      ) {
        // SF's pencil at `.body`, semibold.
        Icon(Icons.Rounded.Edit, contentDescription = null, modifier = Modifier.size(20.dp), tint = SystemColors.secondaryLabel(dark))
      }
    }
  }
}

/// The widest picture `ProfileAvatar` draws by itself (`ProfileAvatar.width`).
object ProfileAvatar {
  /// The profile's own picture's width.
  const val width: Double = 116.0
}

/// The player's picture in a hexagon edged with the accent: Google's, else Play Games' (as
/// `Account.picture` has them), else their initial, else (a guest's) a figure.
@Composable
fun ProfileAvatar(image: PlatformImage?, url: String?, name: String, width: Double, modifier: Modifier = Modifier) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  val height = width * sqrt(3.0) / 2
  Box(modifier.size(width = width.dp, height = height.dp), contentAlignment = Alignment.Center) {
    Box(Modifier.fillMaxSize().clip(FlatHexagon).background(MenuBackground.track(dark = dark, theme = theme)), contentAlignment = Alignment.Center) {
      val stand: @Composable () -> Unit = {
        if (image != null) Image(platformImage = image, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop) else Initial(name, width)
      }
      if (url != null) {
        CachedAsyncImage(
          url = url.sharperPicture,
          content = { Image(platformImage = it, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop) },
          placeholder = stand,
        )
      } else {
        stand()
      }
    }
    val accent = theme.accent
    Canvas(Modifier.fillMaxSize()) {
      // Three points of the accent round the edge, inside it.
      inset(1.5.dp.toPx()) {
        drawOutline(FlatHexagon.createOutline(size, layoutDirection, this), color = accent, style = Stroke(width = 3.dp.toPx()))
      }
    }
  }
}

/// The name's first letter where there is no picture; a figure where there is no name either.
@Composable
private fun Initial(name: String, width: Double) {
  val words = LocalAppTheme.current.words(dark = isSystemInDarkTheme())
  val initial = name.trim().firstOrNull()
  if (initial != null) {
    ProfileText(initial.uppercase(), Font.system(width * 0.38, Font.Weight.semibold, Font.Design.serif), color = words, lineLimit = 1)
  } else {
    // SF's `person.fill` at 0.34 of the width: a figure about 0.29 of it across.
    Icon(Icons.Rounded.Person, contentDescription = null, modifier = Modifier.size((width * 0.43).dp), tint = words)
  }
}
