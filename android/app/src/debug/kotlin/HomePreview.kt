package com.owlorchard.hexchess

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp

/// The home screen with the Play tab's menu, as each window draws it: a phone upright, light and
/// dark, the smallest phone the menu must fit (360 × 640), a foldable open flat and half open, a
/// tablet on its side.

@Preview(widthDp = 412, heightDp = 915)
@Composable
fun MainMenuPreview() = HomeTrial()

@Preview(widthDp = 412, heightDp = 915, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun MainMenuDarkPreview() = HomeTrial()

@Preview(widthDp = 412, heightDp = 915)
@Composable
fun SinglePlayerPreview() = HomeTrial(page = PlayTab.Page.singlePlayer)

@Preview(widthDp = 412, heightDp = 915, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun SinglePlayerDarkPreview() = HomeTrial(page = PlayTab.Page.singlePlayer)

@Preview(widthDp = 360, heightDp = 640)
@Composable
fun MainMenuSmallPreview() = HomeTrial()

@Preview(widthDp = 360, heightDp = 640)
@Composable
fun SinglePlayerSmallPreview() = HomeTrial(page = PlayTab.Page.singlePlayer)

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun MainMenuFoldablePreview() = HomeTrial(fold = Fold(isVertical = true, isHalfOpen = false, boundsDp = Rect(336f, 0f, 337f, 841f)))

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun SinglePlayerFoldablePreview() =
  HomeTrial(page = PlayTab.Page.singlePlayer, fold = Fold(isVertical = true, isHalfOpen = false, boundsDp = Rect(336f, 0f, 337f, 841f)))

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun SinglePlayerLaptopPreview() =
  HomeTrial(page = PlayTab.Page.singlePlayer, fold = Fold(isVertical = false, isHalfOpen = true, boundsDp = Rect(0f, 410f, 673f, 431f)))

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun MainMenuBookPreview() = HomeTrial(fold = Fold(isVertical = true, isHalfOpen = true, boundsDp = Rect(326f, 0f, 347f, 841f)))

@Preview(widthDp = 1280, heightDp = 800)
@Composable
fun MainMenuTabletPreview() = HomeTrial()

@Preview(widthDp = 1280, heightDp = 800, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun SinglePlayerTabletDarkPreview() = HomeTrial(page = PlayTab.Page.singlePlayer)

@Preview(widthDp = 800, heightDp = 360)
@Composable
fun SinglePlayerPhoneOnItsSidePreview() = HomeTrial(page = PlayTab.Page.singlePlayer)

/// The settings' card over the Profile tab, as the gear shows it.
@Preview(widthDp = 402, heightDp = 874)
@Composable
fun SettingsPreview() = HomeTrial(tab = HomeTab.profile, statusBar = 62, showsSettings = true)

@Preview(widthDp = 402, heightDp = 874, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun SettingsDarkPreview() = HomeTrial(tab = HomeTab.profile, statusBar = 62, showsSettings = true)

@Preview(widthDp = 360, heightDp = 560)
@Composable
fun SettingsSmallPreview() = HomeTrial(showsSettings = true)

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun SettingsBookPreview() =
  HomeTrial(fold = Fold(isVertical = true, isHalfOpen = true, boundsDp = Rect(326f, 0f, 347f, 841f)), showsSettings = true)

/// Each tab on a window the iPhone 17 Pro's size, its status bar's room kept, to lay beside the
/// iPhone's own pictures.
@Preview(widthDp = 402, heightDp = 874)
@Composable
fun MainMenuIPhonePreview() = HomeTrial(statusBar = 62)

@Preview(widthDp = 402, heightDp = 874)
@Composable
fun SinglePlayerIPhonePreview() = HomeTrial(page = PlayTab.Page.singlePlayer, statusBar = 62)

@Preview(widthDp = 402, heightDp = 874)
@Composable
fun LearnIPhonePreview() = HomeTrial(tab = HomeTab.learn, statusBar = 62)

@Preview(widthDp = 402, heightDp = 874)
@Composable
fun ProfileIPhonePreview() = HomeTrial(tab = HomeTab.profile, statusBar = 62)

@Preview(widthDp = 402, heightDp = 874, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun LearnIPhoneDarkPreview() = HomeTrial(tab = HomeTab.learn, statusBar = 62)

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun LearnFoldablePreview() = HomeTrial(tab = HomeTab.learn, fold = Fold(isVertical = true, isHalfOpen = false, boundsDp = Rect(336f, 0f, 337f, 841f)))

/// The Puzzles tab's streak where the trophy is, drawn over the tabs as the trophy is
/// (`TopCornerOverlay`), once its tab hands the count over (`TopCornerItem`'s `streak`).
@Preview(widthDp = 402, heightDp = 200)
@Composable
fun StreakCornerPreview() = HexChessTheme {
  val corner = remember { TopCorner().apply { show(HomeTab.puzzles) } }
  CompositionLocalProvider(LocalTopCorner provides corner) {
    Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(top = 62.dp)) {
      HomeTopBar(
        leading = {
          TopCornerItem(tab = HomeTab.puzzles, symbol = StreakBadge.symbol, streak = TopCorner.Streak(count = 3, isLit = false), isButtonLabel = false) { isClear ->
            StreakBadge(count = 3, isLit = false, isClear = isClear)
          }
        },
      )
      TopCornerOverlay(corner = corner)
    }
  }
}

/// Every glyph of the bars and the settings' rows, large, to look at.
@OptIn(ExperimentalLayoutApi::class)
@Preview(widthDp = 420, heightDp = 330)
@Composable
fun HomeGlyphsPreview() = HexChessTheme {
  val names = listOf(
    "trophy.fill", "gearshape.fill", "chevron.backward", "list.bullet", "gamecontroller.fill", "crown.fill", "puzzlepiece.fill",
    "text.book.closed.fill", "person.crop.circle.fill", "xmark", "paintpalette", "hexagon", "tortoise", "music.note", "speaker.wave.2",
    "bell.badge", "puzzlepiece",
  )
  Surface(color = Color.White) {
    FlowRow(Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(18.dp), verticalArrangement = Arrangement.spacedBy(18.dp)) {
      for (name in names) HomeGlyph(name, scale = 2.0, color = LocalAppTheme.current.accent)
    }
  }
}

/// The home screen with a guest's account and nothing behind it: no server, no saved games.
/// `statusBar` keeps that much room at the top, as a phone's status bar does.
@Composable
private fun HomeTrial(
  page: PlayTab.Page = PlayTab.Page.main, fold: Fold? = null, tab: HomeTab = HomeTab.play, statusBar: Int = 0, showsSettings: Boolean = false,
) {
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  HexChessTheme {
    ReadsWindowShape(pretend = fold) {
      val account = remember { Account(backend = OfflineAccountBackend()) }
      val playGames = remember { PlayGamesManager() }
      val achievements = remember { AchievementManager(account = account, playGames = playGames) }
      CompositionLocalProvider(
        LocalAccount provides account, LocalPlayGamesManager provides playGames, LocalAchievementManager provides achievements,
      ) {
        Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background).padding(top = statusBar.dp)) {
          HomeView(opening = page, openingTab = tab, showsSettings = showsSettings)
        }
      }
    }
  }
}
