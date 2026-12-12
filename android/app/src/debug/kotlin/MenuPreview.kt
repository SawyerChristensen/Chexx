package com.owlorchard.hexchess

import android.content.res.Configuration
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview

// The Play tab's menu beside the iPhone's, to look at without a phone:
// `tools/preview.sh MenuPreviewKt.<name> out.png`. A phone of 411 × 923 dp, light and dark, and a
// page's turn held part of the way (`MenuTurnHeld`).

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuMainPreview() = MenuTrial()

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun MenuMainDarkPreview() = MenuTrial()

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuSinglePlayerPreview() = MenuTrial(page = PlayTab.Page.singlePlayer)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun MenuSinglePlayerDarkPreview() = MenuTrial(page = PlayTab.Page.singlePlayer)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuOnlinePreview() = MenuTrial(page = PlayTab.Page.online)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuJoinPreview() = MenuTrial(page = PlayTab.Page.join)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun MenuJoinDarkPreview() = MenuTrial(page = PlayTab.Page.join)

/// The main menu turning into the single-player page: a little way in, half way, nearly there.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuTurnEarlyPreview() = MenuTrial(page = PlayTab.Page.singlePlayer, held = MenuTurnHeld(from = PlayTab.Page.main, at = 0.05))

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuTurnHalfPreview() = MenuTrial(page = PlayTab.Page.singlePlayer, held = MenuTurnHeld(from = PlayTab.Page.main, at = 0.1))

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuTurnLatePreview() = MenuTrial(page = PlayTab.Page.singlePlayer, held = MenuTurnHeld(from = PlayTab.Page.main, at = 0.2))

/// Online turning into Join: Random Match into Enter Code, Join into Bluetooth, in the middle.
@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun MenuTurnJoinPreview() = MenuTrial(page = PlayTab.Page.join, held = MenuTurnHeld(from = PlayTab.Page.online, at = 0.1))

/// Coming back: Join into Online.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun MenuTurnBackPreview() = MenuTrial(page = PlayTab.Page.online, held = MenuTurnHeld(from = PlayTab.Page.join, at = 0.12))

/// The home screen on the Play tab with a guest's account and nothing behind it: no saved games,
/// and a server in memory.
@Composable
private fun MenuTrial(page: PlayTab.Page = PlayTab.Page.main, held: MenuTurnHeld? = null) {
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  val lobby = remember {
    OnlineLobby(
      services = OnlineMatch.Services(
        server = InMemoryServer().session { Pair("preview", false) }, player = MenuTrialPlayer, achievements = MenuTrialAchievements,
        lastGame = LastOnlineGame.inMemory(),
      ),
    )
  }
  HexChessTheme {
    ReadsWindowShape {
      val account = remember { Account(backend = OfflineAccountBackend()) }
      CompositionLocalProvider(
        LocalAccount provides account,
        LocalOnlineLobby provides lobby,
        LocalQuickActionManager provides remember { QuickActionManager() },
        LocalNearbyLobby provides remember { NearbyLobby.pretend() },
        LocalMenuTurnHeld provides held,
      ) {
        Box(Modifier.fillMaxSize()) { HomeView(opening = page) }
      }
    }
  }
}

private object MenuTrialPlayer : OnlinePlayer {
  override val playerID: String? = "preview"
  override val isGuest: Boolean = false
  override suspend fun signedIn(): String? = playerID
  override fun ratingChanged(to: Int) {}
}

private object MenuTrialAchievements : AchievementService {
  override fun unlock(achievement: AchievementID) {}
  override fun recordWin(openingKey: String?) {}
}
