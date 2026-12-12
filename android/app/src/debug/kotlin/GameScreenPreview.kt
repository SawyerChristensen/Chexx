package com.owlorchard.hexchess

import android.content.res.Configuration
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.MaterialTheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.tooling.preview.Preview
import androidx.compose.ui.unit.dp

/// A game's screen as each window draws it (`GameTable`, `GameOverCard`), with room left where the
/// home screen has its bars: a phone upright, a foldable open flat and half open like a laptop, a
/// tablet on its side. A phone's are of a game against the CPU as the iPhone's pictures of it
/// are, to hold one beside the other: at its start, two moves in, asked whether to resign, and
/// over.

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameStartPreview() = GameScreenTrial(game = Game(Variant.glinski))

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameMovedPreview() = GameScreenTrial(game = movedGame())

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun GameMovedDarkPreview() = GameScreenTrial(game = movedGame())

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameResignPreview() = GameScreenTrial(game = movedGame(), asks = GameQuestion.resign)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun GameResignDarkPreview() = GameScreenTrial(game = movedGame(), asks = GameQuestion.resign)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameOverPreview() = GameScreenTrial(game = movedGame(), resigned = true)

@Preview(widthDp = 411, heightDp = 923, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun GameOverDarkPreview() = GameScreenTrial(game = movedGame(), resigned = true)

/// The finished game with its card put away: the score in each bar, and the checkered flag.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameReviewPreview() = GameScreenTrial(game = movedGame(), resigned = true, showsCard = false)

/// Wider than tall: the panel beside the board.
@Preview(widthDp = 840, heightDp = 600)
@Composable
fun GameWidePreview() = GameScreenTrial(rail = true, game = movedGame())

@Preview(widthDp = 840, heightDp = 600)
@Composable
fun GameWideOverPreview() = GameScreenTrial(rail = true, game = movedGame(), resigned = true)

/// The iPhone's own screen, 402 by 874 points, with its bars' room: to lay over its pictures.
@Preview(widthDp = 402, heightDp = 874)
@Composable
fun GameAsPhoneStartPreview() = GameScreenTrial(game = Game(Variant.glinski), top = 117, bottom = 82)

@Preview(widthDp = 402, heightDp = 874)
@Composable
fun GameAsPhoneMovedPreview() = GameScreenTrial(game = movedGame(), top = 117, bottom = 82)

@Preview(widthDp = 402, heightDp = 874)
@Composable
fun GameAsPhoneResignPreview() = GameScreenTrial(game = movedGame(), asks = GameQuestion.resign, top = 117, bottom = 82)

@Preview(widthDp = 402, heightDp = 874)
@Composable
fun GameAsPhoneOverPreview() = GameScreenTrial(game = movedGame(), resigned = true, top = 117, bottom = 82)

@Preview(widthDp = 412, heightDp = 915)
@Composable
fun GameScreenPreview() = GameScreenTrial()

@Preview(widthDp = 412, heightDp = 915, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun GameScreenDarkPreview() = GameScreenTrial()

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun GameScreenFoldablePreview() = GameScreenTrial(
  rail = true, fold = Fold(isVertical = true, isHalfOpen = false, boundsDp = Rect(336f, 0f, 337f, 841f)))

@Preview(widthDp = 673, heightDp = 841, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun GameScreenFoldableDarkPreview() = GameScreenTrial(
  rail = true, fold = Fold(isVertical = true, isHalfOpen = false, boundsDp = Rect(336f, 0f, 337f, 841f)))

@Preview(widthDp = 673, heightDp = 841)
@Composable
fun GameScreenLaptopPreview() = GameScreenTrial(
  rail = true, fold = Fold(isVertical = false, isHalfOpen = true, boundsDp = Rect(0f, 410f, 673f, 431f)))

/// A foldable whose open screen is wider than tall.
@Preview(widthDp = 841, heightDp = 701)
@Composable
fun GameScreenWideFoldablePreview() = GameScreenTrial(
  rail = true, fold = Fold(isVertical = true, isHalfOpen = false, boundsDp = Rect(420f, 0f, 421f, 701f)))

/// Half open like a book: a half either side of the fold.
@Preview(widthDp = 841, heightDp = 701)
@Composable
fun GameScreenBookPreview() = GameScreenTrial(
  rail = true, fold = Fold(isVertical = true, isHalfOpen = true, boundsDp = Rect(410f, 0f, 431f, 701f)))

@Preview(widthDp = 1280, heightDp = 800)
@Composable
fun GameScreenTabletPreview() = GameScreenTrial(rail = true)

@Preview(widthDp = 1280, heightDp = 800, uiMode = Configuration.UI_MODE_NIGHT_YES)
@Composable
fun GameScreenTabletDarkPreview() = GameScreenTrial(rail = true)

/// Online: both players named and rated, the ½ beside the flag, and at the end no rematch.
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameOnlinePreview() = GameScreenTrial(online = true)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameOnlineDrawPreview() = GameScreenTrial(online = true, asks = GameQuestion.answerDraw)

@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameOnlineOverPreview() = GameScreenTrial(online = true, resigned = true)

/// The two answers a question turns the row into: the way out beside the one that goes through.
@Preview(widthDp = 412)
@Composable
fun GameAnswersPreview() = HexChessTheme {
  Column(Modifier.background(MaterialTheme.colorScheme.background).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
    Row(Modifier.fillMaxWidth().height(GameControls.height.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      GameRowAnswer(L("Cancel"), identifier = "cancel", fill = GameColors.track(), words = GameColors.words(), action = {}, modifier = Modifier.weight(1f))
      GameRowAnswer(
        L("Resign"), identifier = "resign", fill = SystemColors.red(GameColors.isDark()), words = androidx.compose.ui.graphics.Color.White,
        action = {}, modifier = Modifier.weight(1f))
    }
    Row(Modifier.fillMaxWidth().height(GameControls.height.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      GameRowAnswer(L("Decline"), identifier = "decline", fill = GameColors.track(), words = GameColors.words(), action = {}, modifier = Modifier.weight(1f))
      GameRowAnswer(
        L("Accept Draw"), identifier = "accept", fill = LocalAppTheme.current.accent, words = GameColors.onAccent(),
        action = {}, modifier = Modifier.weight(1f))
    }
  }
}

/// - `top`, `bottom`: The room the home screen's top bar and its tabs take, a phone's status bar
///   and gesture bar with them.
@Composable
private fun GameScreenTrial(
  rail: Boolean = false, fold: Fold? = null, game: Game = trialGame(), online: Boolean = false, asks: GameQuestion? = null,
  resigned: Boolean = false, showsCard: Boolean = true, top: Int = if (rail) 40 else 92, bottom: Int = if (rail) 0 else 104,
) {
  // A preview has no application: the pieces' pictures are read through its own context.
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  HexChessTheme {
    ReadsWindowShape(pretend = fold) {
      // White, the player here, has given the game up.
      val outcome = if (resigned) Outcome.resignation(winner = Side.black) else null
      val played = if (outcome != null) game.ended(outcome)?.game ?: game else game
      val controller = remember { GameController(game = played, mode = TrialMode(online), reactions = emptyList()) }
      val seats = GameSeats(
        white = GameSeat(side = Side.white, name = if (online) "Sawyer 🇺🇸" else L("You"), rating = if (online) 1412 else null),
        black = if (online) GameSeat(side = Side.black, name = "Alexandria Whitcombe 🇳🇿", rating = 1398, isOpponentElsewhere = true)
        else GameSeat(side = Side.black, name = "Medium", isCPU = true))
      // Where the home screen has its top bar and its tabs: along the bottom of a phone, down the
      // side of anything wider.
      Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        Row(Modifier.fillMaxSize()) {
          if (rail) Spacer(Modifier.width(80.dp))
          Column(Modifier.weight(1f)) {
            Spacer(Modifier.height(top.dp))
            CompositionLocalProvider(LocalGameQuestionTrial provides asks) {
              GameTable(controller = controller, seats = seats, showResult = {}, modifier = Modifier.weight(1f))
            }
            Spacer(Modifier.height(bottom.dp))
          }
        }
        // Over the whole window, as `GameScreen` shows it, in the middle of the game's place.
        if (outcome != null && showsCard) {
          GameOverCard(
            result = outcome.resultText(played.variant, naming = if (online) seats else null), seats = seats, variant = played.variant,
            winner = Side.black, rating = if (online) "1412 → 1400 (-12)" else "",
            share = GameShare(link = "https://owlorchard.com/hexchess/game", subject = "Hex Chess"),
            rematch = if (online) null else ({}), newGame = {}, close = {},
            area = PaddingValues(start = if (rail) 80.dp else 0.dp, top = top.dp, bottom = bottom.dp))
        }
      }
    }
  }
}

/// Two moves in, as the iPhone's pictures are: 1. f6 c5.
private fun movedGame(): Game {
  var game = Game(Variant.glinski)
  for (wanted in listOf("f6", "c5")) {
    game = game.position.legalMoves().map { game.playing(it).game }.firstOrNull { it.lastMove?.notation == wanted } ?: break
  }
  return game
}

/// A game some moves in, with something taken on each side.
private fun trialGame(): Game {
  var game = Game(Variant.glinski)
  for (ply in 0 until 17) {
    val moves = game.position.legalMoves()
    if (moves.isEmpty()) break
    val next = moves.map { game.playing(it).game }
    game = next.firstOrNull { ply > 6 && it.lastMove?.captured != null && it.outcome == null }
      ?: next[(ply * 7 + 3) % next.size]
    if (game.outcome != null) break
  }
  return game
}

/// A person against the CPU, or against someone elsewhere, with nothing behind either.
private class TrialMode(val online: Boolean, base: GameMode = PassAndPlayMode()) : GameMode by base {
  override val players = Players(white = Players.Player.person, black = if (online) Players.Player.remote else Players.Player.cpu)
  override fun orientation(game: Game): Side = Side.white
  override val actions: List<GameAction> = if (online) listOf(GameAction.resign, GameAction.offerDraw) else listOf(GameAction.undo, GameAction.resign)
  override val canResign: Boolean get() = true
  override val canOfferDraw: Boolean get() = true
}

/// The whole screen, the card in its own window over it (`GameScreen`).
@Preview(widthDp = 411, heightDp = 923)
@Composable
fun GameScreenWholePreview() {
  val context = LocalContext.current
  remember { if (!Platform.isInstalled) Platform.install(context) }
  HexChessTheme {
    val account = remember { Account(backend = OfflineAccountBackend()) }
    val game = remember { movedGame().let { it.ended(Outcome.resignation(winner = Side.black))?.game ?: it } }
    val playing = remember { PlayingGame(setup = GameSetup.cpu(resume = false), controller = GameController(game = game, mode = TrialMode(false), reactions = emptyList())) }
    CompositionLocalProvider(LocalAccount provides account) {
      Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
        Spacer(Modifier.height(92.dp))
        GameScreen(game = playing, leave = {}, modifier = Modifier.weight(1f))
        Spacer(Modifier.height(104.dp))
      }
    }
  }
}
