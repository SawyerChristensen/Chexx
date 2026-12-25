package com.owlorchard.hexchess

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.SportsEsports
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp

/// The profile of a guest: a player not signed in to Play Games. They play, online too, and earn
/// achievements, which stay on this device and their guest account until they sign in to Play
/// Games, when the guest account becomes the Play Games player's (`Account.adoptPlayGames`). Play
/// Games is the one way in that the Android app offers.
///
/// This is the top of a guest's profile, which stays in place as the achievements scroll
/// (`ProfileView`): the figure where a picture goes, and the card that asks them to sign in.
///
// ANDROID: the iPhone's "Signed in before 2.0?" (`ReturningSignIn`, `SignInForm`: Sign in with
// Apple and Google, for a 1.x account) is left out: 1.x was never on Android.
@Composable
fun GuestProfile(modifier: Modifier = Modifier) {
  Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp), horizontalAlignment = Alignment.CenterHorizontally) {
      ProfileAvatar(image = null, url = null, name = "", width = ProfileAvatar.width, modifier = Modifier.clearAndSetSemantics {})
      ProfileName(L("Guest"))
    }
    PlayGamesCard()
  }
}

/// Where to sign in to Play Games, where its own sign-in cannot be shown: over the profile, for
/// either sign-in button, a guest's card's and the one under the achievements.
@Composable
fun PlayGamesSignInHelp() {
  val playGames = LocalPlayGamesManager.current
  if (playGames.showsSignInHelp) {
    Alert(
      title = LPlayGames("Sign In to Game Center"),
      // ANDROID: words of Android's own, in English until they are translated.
      message = L("Open the Play Games app and sign in with your Google Account."),
      buttons = listOf(AlertButton(title = L("OK"), isCancel = true)),
      onDismiss = { playGames.showsSignInHelp = false },
    )
  }
}

/// The card that asks a guest to sign in: what it brings, after a game controller in the accent,
/// over the page's one filled button.
@Composable
private fun PlayGamesCard() {
  val playGames = LocalPlayGamesManager.current
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  Column(Modifier.fillMaxWidth().profileCard().padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
    // SwiftUI's `Label`: the symbol level with the words' first line, the words beside it.
    Row(horizontalArrangement = Arrangement.spacedBy(7.dp)) {
      Box(
        Modifier.width(28.dp).height(ProfileText.lineHeight(of = Font.subheadline, oneLine = false).dp),
        contentAlignment = Alignment.Center,
      ) {
        Icon(Icons.Rounded.SportsEsports, contentDescription = null, modifier = Modifier.requiredSize(28.dp), tint = theme.accent)
      }
      ProfileText(
        LPlayGames("Sign in to Game Center to get an Elo rating, a place on the leaderboard and your achievements on every device."),
        Font.subheadline, modifier = Modifier.weight(1f), color = SystemColors.secondaryLabel(dark),
      )
    }
    ProfileButton(
      LPlayGames("Sign In to Game Center"), onClick = { playGames.signIn() }, prominent = true,
      modifier = Modifier.fillMaxWidth().testTag(A11y.Profile.gameCenterSignIn),
    )
  }
}

/// One of the iPhone's lines about Game Center, in the player's language, about Play Games: every
/// translation keeps the words "Game Center" as they are, so the same line with "Play Games" in
/// their place is the Android's, with nothing new to translate.
fun LPlayGames(key: String, vararg args: Any?): String = L(key, *args).replace("Game Center", "Play Games")
