package com.owlorchard.hexchess

import android.content.res.Configuration
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview

// The Puzzles tab, to look at beside the iPhone's (`ios-puzzles.png`):
// `tools/preview.sh PuzzlesTabPreviewKt.PuzzlesTabPreview /tmp/puzzles.png`.

/// The day's own puzzle, as the tab opens on it (on 11 December 2026 the mate in two of the
/// iPhone's reference picture), with no streak yet; or solved, with a streak of four.
private fun previewSession(solved: Boolean = false): PuzzleSession? {
  val day = DailyPuzzles.day(System.currentTimeMillis() / 1000.0)
  val store = object : PuzzleStreakStore {
    override var puzzleStreak = if (solved) (3 downTo 0).fold(PuzzleStreak()) { streak, ago -> streak.solve(on = day - ago) } else PuzzleStreak()
  }
  return PuzzleSession.today(streakStore = store)
}

@Composable
private fun PuzzlesTabPage(shape: WindowShape, solved: Boolean = false) {
  // A preview has no application: the pieces' pictures are read through its own context.
  val context = LocalContext.current
  remember {
    if (!Platform.isInstalled) Platform.install(context)
    // Nor has it a system to post a reminder with, or to ask whether it may.
    PuzzleReminders.poster = null
  }
  HexChessTheme {
    CompositionLocalProvider(LocalWindowShape provides shape) {
      Box(modifier = Modifier.fillMaxSize()) {
        MenuBackground()
        val session = remember { mutableStateOf(previewSession(solved = solved)) }
        PuzzlesTab(session = session)
      }
    }
  }
}

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun PuzzlesTabPreview() = PuzzlesTabPage(WindowShape(widthDp = 411f, heightDp = 923f))

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun PuzzlesTabDarkPreview() = PuzzlesTabPage(WindowShape(widthDp = 411f, heightDp = 923f))

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun PuzzlesTabSolvedPreview() = PuzzlesTabPage(WindowShape(widthDp = 411f, heightDp = 923f), solved = true)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun PuzzlesTabSolvedDarkPreview() = PuzzlesTabPage(WindowShape(widthDp = 411f, heightDp = 923f), solved = true)

/// A foldable open: the streak over the heading, and the column beside the board.
@Preview(widthDp = 840, heightDp = 900)
@Composable
fun PuzzlesTabOpenPreview() = PuzzlesTabPage(WindowShape(widthDp = 840f, heightDp = 900f))

/// The offer of a reminder under a solved puzzle, which the tab's previews cannot ask for.
@Composable
private fun RemindMePage() = HexChessTheme {
  Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
    MenuBackground()
    RemindMe(onPress = {})
  }
}

@Preview(widthDp = 411, heightDp = 80)
@Composable
fun PuzzleRemindMePreview() = RemindMePage()

@Preview(widthDp = 411, heightDp = 80, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun PuzzleRemindMeDarkPreview() = RemindMePage()
