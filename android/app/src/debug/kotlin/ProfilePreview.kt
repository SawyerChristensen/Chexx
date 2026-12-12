package com.owlorchard.hexchess

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp

// The Profile tab, to look at: `tools/preview.sh ProfilePreviewKt.ProfileGuestPreview /tmp/profile.png`.

/// Who the page is drawn for.
private enum class ProfilePreviewPlayer { guest, playGames, legacy }

@Composable
private fun ProfilePage(who: ProfilePreviewPlayer, content: @Composable () -> Unit = { ProfileTab() }) {
  val context = LocalContext.current
  if (!Platform.isInstalled) Platform.install(context)
  HexChessTheme {
    val defaults = remember { UserDefaults.suite("preview.profile.$who") }
    val earned = listOf("hexceptional_win", "hex_machina", "hextra_power")
    val player = ServerPlayer(
      id = "p1", name = "Sawyer", country = "US", elo = 1184,
      providers = setOf(if (who == ProfilePreviewPlayer.legacy) AccountProvider.google else AccountProvider.playGames),
      achievements = earned.associateWith { true },
    )
    val account = remember {
      val signedIn = who != ProfilePreviewPlayer.guest
      Account(backend = if (signedIn) OfflineAccountBackend(player = player) else OfflineAccountBackend(), defaults = defaults).also {
        if (signedIn) it.adopt(player = player)
      }
    }
    val playGames = remember { PlayGamesManager() }
    val achievements = remember {
      AchievementManager(account = account, playGames = playGames).also {
        if (who != ProfilePreviewPlayer.guest) earned.forEach(it::unlockAchievement)
      }
    }
    BoxWithConstraints(Modifier.fillMaxSize().background(HexChessColors.page(isDark = isSystemInDarkTheme()))) {
      CompositionLocalProvider(
        LocalAccount provides account,
        LocalPlayGamesManager provides playGames,
        LocalAchievementManager provides achievements,
        LocalWindowShape provides WindowShape(widthDp = maxWidth.value, heightDp = maxHeight.value),
      ) {
        // Takes the preview's first focus, which would otherwise shade the page's first button.
        Box(Modifier.size(1.dp).focusable())
        content()
      }
    }
  }
}

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun ProfileGuestPreview() = ProfilePage(ProfilePreviewPlayer.guest)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun ProfileGuestDarkPreview() = ProfilePage(ProfilePreviewPlayer.guest)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun ProfileSignedInPreview() = ProfilePage(ProfilePreviewPlayer.playGames)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun ProfileSignedInDarkPreview() = ProfilePage(ProfilePreviewPlayer.playGames)

/// A player with no Play Games: the pencil beside their name, and Sign Out and Delete Account.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun ProfileLegacyPreview() = ProfilePage(ProfilePreviewPlayer.legacy)

@Preview(widthDp = 900, heightDp = 600)
@Composable
fun ProfileWidePreview() = ProfilePage(ProfilePreviewPlayer.playGames)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun CountryPickerPreview() = ProfilePage(ProfilePreviewPlayer.playGames) {
  Box(Modifier.fillMaxSize().background(SystemColors.systemGroupedBackground(isSystemInDarkTheme()))) {
    CountryPickerPage(
      countries = Country.sortedByName, selection = Country.withCode("US"), searchText = "", onSearch = {}, select = {}, cancel = {},
    )
  }
}

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun CountryPickerDarkPreview() = ProfilePage(ProfilePreviewPlayer.playGames) {
  Box(Modifier.fillMaxSize().background(SystemColors.systemGroupedBackground(isSystemInDarkTheme()))) {
    CountryPickerPage(
      countries = Country.sortedByName, selection = Country.withCode("US"), searchText = "", onSearch = {}, select = {}, cancel = {},
    )
  }
}

/// The buttons under the achievements: a Play Games player's, and a player's without it.
@Composable
private fun AccountButtons() {
  Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
    ProfileButton(LPlayGames("View in Game Center"), onClick = {}, systemImage = "gamecontroller.fill")
    ProfileAccountButtons()
  }
}

@Preview(widthDp = 411, heightDp = 260)
@Composable
fun ProfileButtonsPreview() = ProfilePage(ProfilePreviewPlayer.playGames) { AccountButtons() }

@Preview(widthDp = 411, heightDp = 260, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun ProfileButtonsDarkPreview() = ProfilePage(ProfilePreviewPlayer.legacy) { AccountButtons() }
