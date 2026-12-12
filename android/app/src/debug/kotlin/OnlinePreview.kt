package com.owlorchard.hexchess

import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Paint
import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp
import java.io.ByteArrayOutputStream

// The online pages, to look at without a phone: `tools/preview.sh OnlinePreviewKt.<name> out.png`.

/// The board the iPhone's picture shows, a player with no picture among each few.
private val previewNames = listOf(
  Triple("Magda", "PL", true), Triple("hexmaster", "SE", true), Triple("Tomás Ribeiro", "BR", false), Triple("Yuki", "TR", true),
  Triple("Anneke de Vries", "CZ", true), Triple("bishop_of_bree", "GB", false), Triple("Leilani", "GH", true),
  Triple("Oskar", "KR", true), Triple("Priya Raman", "DK", false), Triple("Matteo", "JP", true), Triple("Chen Wei", "CN", true),
  Triple("Ingrid", "NO", false), Triple("Sofía", "ES", true), Triple("Olusegun", "NG", true), Triple("Amélie", "FR", false),
)

private val previewTints = listOf(0xFFBF5B5B, 0xFF63BE74, 0xFFC09F5E, 0xFF62BFB3, 0xFFA1BF5F, 0xFF5E8CC0, 0xFF7A5FC0)

/// A picture to stand in for a player's: their initial on a colour.
private fun previewPhoto(name: String, index: Int): PlayerPhoto? = try {
  val side = 160
  val bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
  val canvas = android.graphics.Canvas(bitmap)
  canvas.drawColor(previewTints[index % previewTints.size].toInt())
  val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
    color = android.graphics.Color.WHITE
    textSize = side * 0.5f
    textAlign = Paint.Align.CENTER
    isFakeBoldText = true
  }
  canvas.drawText(name.take(1), side / 2f, side / 2f - (paint.descent() + paint.ascent()) / 2, paint)
  val bytes = ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.JPEG, 90, it) }.toByteArray()
  if (bytes.isEmpty()) null else PlayerPhoto.jpeg(bytes)
} catch (_: Throwable) {
  null
}

/// Forty-five players, best first, the last of them the player.
private val previewEntries: List<LeaderboardEntry> = (0 until 45).map { index ->
  val (name, country, hasPhoto) = previewNames.getOrElse(index) { Triple("Player ${index + 1}", "", index % 3 != 0) }
  val elo = when (index) {
    0 -> 1980
    1 -> 1963
    44 -> 1233
    else -> 1946 - (index - 2) * 17
  }
  if (index == 44) {
    LeaderboardEntry(id = "you", name = "Robin", country = "CA", elo = elo, photo = null)
  } else {
    LeaderboardEntry(id = "p$index", name = name, country = country, elo = elo, photo = if (hasPhoto) previewPhoto(name, index) else null)
  }
}

@Composable
private fun LeaderboardTrial(board: LeaderboardBoard, playerID: String?) {
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  HexChessTheme {
    // Takes the preview's first focus, which would otherwise shade the close button.
    Box(Modifier.size(1.dp).focusable())
    LeaderboardPage(board = board, playerID = playerID, ownPlaceIsVisible = remember { mutableStateOf(true) }, dismiss = {}, tryAgain = {})
  }
}

/// The leaderboard, loaded, the player forty-fifth: their place pinned along the bottom.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun LeaderboardPreview() = LeaderboardTrial(LeaderboardBoard.loaded(previewEntries), playerID = "you")

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun LeaderboardDarkPreview() = LeaderboardTrial(LeaderboardBoard.loaded(previewEntries), playerID = "you")

/// The player on the podium, and fifth.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun LeaderboardOnPodiumPreview() = LeaderboardTrial(LeaderboardBoard.loaded(previewEntries), playerID = "p1")

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun LeaderboardFifthPreview() = LeaderboardTrial(LeaderboardBoard.loaded(previewEntries), playerID = "p4")

@Preview(widthDp = 411, heightDp = 700)
@Composable
fun LeaderboardLoadingPreview() = LeaderboardTrial(LeaderboardBoard.loading, playerID = null)

@Preview(widthDp = 411, heightDp = 700)
@Composable
fun LeaderboardFailedPreview() = LeaderboardTrial(LeaderboardBoard.failed, playerID = null)

@Preview(widthDp = 411, heightDp = 700, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun LeaderboardEmptyDarkPreview() = LeaderboardTrial(LeaderboardBoard.loaded(emptyList()), playerID = null)

@Preview(widthDp = 1280, heightDp = 800)
@Composable
fun LeaderboardTabletPreview() = LeaderboardTrial(LeaderboardBoard.loaded(previewEntries), playerID = "you")

/// The Play tab on each of the online pages, as the phone shows them.
@Composable
private fun OnlineTrial(page: PlayTab.Page) {
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  val server = remember { InMemoryServer() }
  val lobby = remember {
    OnlineLobby(
      services = OnlineMatch.Services(
        server = server.session { Pair("preview", false) }, player = PreviewPlayer, achievements = PreviewAchievements,
        lastGame = LastOnlineGame.inMemory(),
      ),
    )
  }
  HexChessTheme {
    ReadsWindowShape(pretend = null) {
      val account = remember { Account(backend = OfflineAccountBackend()) }
      CompositionLocalProvider(
        LocalAccount provides account,
        LocalOnlineLobby provides lobby,
        LocalQuickActionManager provides remember { QuickActionManager() },
        LocalNearbyLobby provides remember { NearbyLobby.pretend() },
      ) {
        Box(Modifier.fillMaxSize()) { HomeView(opening = page) }
      }
    }
  }
}

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun OnlinePagePreview() = OnlineTrial(PlayTab.Page.online)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun OnlinePageDarkPreview() = OnlineTrial(PlayTab.Page.online)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun HostPagePreview() = OnlineTrial(PlayTab.Page.host)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun JoinPagePreview() = OnlineTrial(PlayTab.Page.join)

/// The wait for a stranger, as the sheet holds it.
@Preview(widthDp = 411)
@Composable
fun RandomMatchSheetPreview() {
  HexChessTheme {
    Box(Modifier.background(RandomMatchSheet.color(dark = isSystemInDarkTheme()))) { RandomMatchSheet(onCancel = {}) }
  }
}

@Preview(widthDp = 411, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun RandomMatchSheetDarkPreview() {
  HexChessTheme {
    Box(Modifier.background(RandomMatchSheet.color(dark = isSystemInDarkTheme()))) { RandomMatchSheet(onCancel = {}) }
  }
}

/// A code half typed, on Join's featured button.
@Preview(widthDp = 411)
@Composable
fun CodeSlotsPreview() {
  HexChessTheme {
    Box(Modifier.background(HexChessColors.page(isDark = isSystemInDarkTheme())).padding(16.dp)) {
      MenuButtonFace(style = MenuButtonLabel.Style.filled) { CodeSlots(code = "HEXA") }
    }
  }
}

/// The buttons of the three pages, one under another: Online's, Host's before and Join's while a
/// code is typed.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun OnlinePagesPreview() {
  val server = remember { InMemoryServer() }
  val lobby = remember {
    OnlineLobby(
      services = OnlineMatch.Services(
        server = server.session { Pair("preview", false) }, player = PreviewPlayer, achievements = PreviewAchievements,
        lastGame = LastOnlineGame.inMemory(),
      ),
    )
  }
  HexChessTheme {
    CompositionLocalProvider(
      LocalOnlineLobby provides lobby,
      LocalQuickActionManager provides remember { QuickActionManager() },
      LocalNearbyLobby provides remember { NearbyLobby.pretend() },
    ) {
      Column(
        Modifier.fillMaxSize().background(HexChessColors.page(isDark = isSystemInDarkTheme())).padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp),
      ) {
        Text("Online", style = MaterialTheme.typography.labelMedium)
        OnlineMenu(open = {}, play = {})
        Text("Host", style = MaterialTheme.typography.labelMedium)
        HostMenu(code = remember { mutableStateOf(null) }, back = {}, play = {})
        Text("Join", style = MaterialTheme.typography.labelMedium)
        JoinMenu(stage = remember { mutableStateOf(JoinMenu.Stage.choosing) }, back = {}, play = {})
        JoinMenu(stage = remember { mutableStateOf(JoinMenu.Stage.typing) }, back = {}, play = {})
      }
    }
  }
}

private object PreviewPlayer : OnlinePlayer {
  override val playerID: String? = "preview"
  override val isGuest: Boolean = false
  override suspend fun signedIn(): String? = playerID
  override fun ratingChanged(to: Int) {}
}

private object PreviewAchievements : AchievementService {
  override fun unlock(achievement: AchievementID) {}
  override fun recordWin(openingKey: String?) {}
}
