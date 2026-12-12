package com.owlorchard.hexchess

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.BasicText
import androidx.compose.material3.LocalContentColor
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/// The row's height (`GameControls.height`).
object GameControls {
  const val height = MoveSteps.height
  internal const val spacing = 8.0
}

/// The question the row has turned into.
internal enum class GameQuestion { resign, offerDraw, answerDraw }

/// A preview's row, turned into this question from the start: a still picture takes no press.
// ANDROID: no Swift original.
internal val LocalGameQuestionTrial = compositionLocalOf<GameQuestion?> { null }

/// Under the player's bar. Back to the start of the game, a move back, a move on, and on to the
/// newest move, as chess.com's ‹ and › step through a game (`MoveSteps`): the board shows that
/// move and takes none while it does (`GameController.show(ply:)`).
///
/// Before them, what the game's mode lets its players do to it besides move (`GameAction`).
/// Against the CPU and in pass and play, an arrow that takes the last move back, at one press:
/// playing the move again is all it costs. Against the CPU or someone on another device a flag that
/// gives the game up, and online a ½ that offers a draw. Neither of those acts at one press: the
/// row turns into the question, Cancel beside Resign, and the second press goes through with it. A
/// draw the opponent offers lights the ½, and pressing that turns the row into Decline beside
/// Accept Draw. The row never turns into a question by itself, so a button that ends the game
/// never arrives under a thumb on its way to ‹ or ›.
///
/// Once the game is over those are gone, and in their place is a checkered flag, which brings the
/// game-over card back over the board (`GameOverCard`): stepping through a finished game is its
/// review, and the card has what to do after it. It only shows the card, so it too may arrive
/// under a thumb.
///
/// ANDROID: no keyboard arrows. The row fades from its buttons to a question and back as one,
/// where the iPhone fades each button.
///
/// - `showResult`: Shows the game-over card again.
@Composable
fun GameControls(controller: GameController, showResult: () -> Unit, modifier: Modifier = Modifier) {
  var question by remember { mutableStateOf<GameQuestion?>(null) }
  // Counts the moves taken back, for the tap each gives.
  var undos by remember { mutableIntStateOf(0) }
  val arrangement = LocalBoardPageArrangement.current
  val theme = LocalAppTheme.current
  val track = GameColors.track()
  val onAccent = GameColors.onAccent()
  val words = GameColors.words()

  // A game that is over has nothing left to give up or take back.
  val isOver = controller.game.outcome != null
  val actions = if (isOver) emptyList() else controller.mode.actions
  val drawOffer = controller.drawOffer
  val outcome = controller.game.outcome

  SensoryFeedback(SensoryFeedback.selection, trigger = controller.shownPly)
  SensoryFeedback(SensoryFeedback.selection, trigger = question)
  SensoryFeedback(SensoryFeedback.impactLight, trigger = undos)
  // A draw has just been offered to the player here.
  SensoryFeedback(SensoryFeedback.impactMedium, trigger = drawOffer) { _, offer -> offer == DrawOffer.theirs }
  // What was being asked no longer stands: the offer was answered, withdrawn by a move, or
  // crossed by the opponent's own; or the game is over.
  LaunchedEffect(drawOffer, outcome) { question = null }

  val width = PlayerBar.portraitWidth(arrangement)
  Crossfade(
    LocalGameQuestionTrial.current ?: question, animationSpec = tween(200), label = "question",
    modifier = modifier
      .fillMaxWidth()
      .padding(horizontal = if (arrangement == BoardPageArrangement.stacked) 16.dp else 0.dp)
      .height(GameControls.height.dp),
  ) { asked ->
    Row(Modifier.fillMaxWidth().height(GameControls.height.dp), horizontalArrangement = Arrangement.spacedBy(GameControls.spacing.dp)) {
      // One answer, which also puts the question away.
      @Composable
      fun answer(title: String, identifier: String, fill: Color = track, color: Color = words, action: () -> Unit) {
        GameRowAnswer(title, identifier = identifier, fill = fill, words = color, action = {
          action()
          question = null
        }, modifier = Modifier.weight(1f))
      }
      // The two answers, in the row's place: the way out of it first, then, filled, the one that
      // goes through with it.
      when (asked) {
        GameQuestion.resign -> {
          answer(L("Cancel"), A11y.Game.cancel) {}
          answer(L("Resign"), A11y.Game.confirmResign, fill = SystemColors.red(GameColors.isDark()), color = Color.White) { controller.resign() }
        }
        GameQuestion.offerDraw -> {
          answer(L("Cancel"), A11y.Game.cancel) {}
          answer(L("Offer Draw"), A11y.Game.confirmDraw, fill = theme.accent, color = onAccent) { controller.offerDraw() }
        }
        GameQuestion.answerDraw -> {
          answer(L("Decline"), A11y.Game.declineDraw) { controller.answerDraw(accepting = false) }
          answer(L("Accept Draw"), A11y.Game.acceptDraw, fill = theme.accent, color = onAccent) { controller.answerDraw(accepting = true) }
        }
        null -> {
          // Taking a move back, giving the game up, and offering a draw: a hexagon of its own for
          // each, at the left of the steps, as wide as the picture in the bar over them: the
          // first stands right under it.
          for (action in actions) {
            when (action) {
              GameAction.undo -> GameRowHexagon(
                L("Undo"), identifier = A11y.Game.undo, width = width, isOn = controller.canUndo, track = track, wordsOnAccent = onAccent,
                action = {
                  controller.undo()
                  undos += 1
                }) { GameSymbol("arrow.uturn.backward", size = 16.0) }
              GameAction.resign -> GameRowHexagon(
                L("Resign"), identifier = A11y.Game.resign, width = width, isOn = controller.canResign, track = track, wordsOnAccent = onAccent,
                action = { question = GameQuestion.resign }) { GameSymbol("flag.fill", size = 16.0) }
              GameAction.offerDraw -> {
                // Lit while the opponent's offer waits for an answer.
                val isOffered = drawOffer == DrawOffer.theirs
                GameRowHexagon(
                  if (isOffered) L("Draw offered") else L("Offer Draw"), identifier = A11y.Game.draw, width = width,
                  isOn = isOffered || controller.canOfferDraw, isLit = isOffered, track = track, wordsOnAccent = onAccent,
                  action = { question = if (isOffered) GameQuestion.answerDraw else GameQuestion.offerDraw },
                ) { BasicText("½", style = GameLettering.serif(21.0, FontWeight.SemiBold, LocalContentColor.current)) }
              }
            }
          }
          // The finished game's card, back over the board.
          if (isOver) {
            GameRowHexagon(
              L("Game Over!"), identifier = A11y.Game.showResult, width = width, isOn = true, track = track, wordsOnAccent = onAccent,
              action = showResult) { GameSymbol("flag.checkered", size = 16.0) }
          }
          // The four steps, on one track (`MoveSteps`).
          MoveSteps(
            shownPly = controller.shownPly, count = controller.game.records.size, track = track,
            show = { controller.show(ply = it) }, modifier = Modifier.weight(1f))
        }
      }
    }
  }
}
