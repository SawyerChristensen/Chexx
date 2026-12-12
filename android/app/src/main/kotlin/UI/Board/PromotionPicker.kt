package com.owlorchard.hexchess

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/// Asks what a pawn becomes. Covers the board until answered; touching outside, or the system's
/// way back, takes the move back.
///
/// A card as the game-over card is (Sawyer, December 2026): raised off the page, white, or in dark
/// mode a dark grey; "Pawn Promotion!" small over the question; and the pieces themselves to
/// choose from, bare, with the white outline every piece has on the dark background
/// (`PieceOutline`). They stood on hexagons of the accent, which looked like buttons, not pieces.
@Composable
internal fun PromotionPicker(
  moves: List<Move>, side: Side, variant: Variant, choose: (Move) -> Unit, cancel: () -> Unit, modifier: Modifier = Modifier,
) {
  BackHandler(onBack = cancel)
  BoxWithConstraints(
    modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { cancel() } },
    contentAlignment = Alignment.Center,
  ) {
    // A piece is 56 points across in 8 of padding, or as much of that as the board's width leaves.
    val count = moves.size.coerceAtLeast(1)
    val room = (maxWidth - 16.dp - 40.dp - 6.dp * (count - 1)) / count
    PromotionPanel(moves = moves, side = side, variant = variant, choose = choose, pieceSide = minOf(72.dp, room).coerceAtLeast(24.dp))
  }
}

@Composable
private fun PromotionPanel(moves: List<Move>, side: Side, variant: Variant, choose: (Move) -> Unit, pieceSide: Dp) {
  val theme = LocalAppTheme.current
  val dark = isSystemInDarkTheme()
  /// White, or in dark mode the dark grey iOS raises a sheet in (#1C1C1E), off the page's black.
  val raised = if (dark) Color(0xFF1C1C1E) else Color.White
  val serif = TextStyle(fontFamily = FontFamily.Serif, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
  Box(
    Modifier
      .padding(8.dp)
      // A touch on the card is not a touch outside it.
      .pointerInput(Unit) { detectTapGestures { } },
  ) {
    // The shadow from the card alone: the pieces on it cast none.
    Box(
      Modifier.matchParentSize()
        .shadow(color = Color.Black.copy(alpha = 0.14f), radius = 24.0, y = 8.0)
        .background(raised, RoundedCornerShape(26.dp)),
    )
    Column(
      Modifier.padding(start = 20.dp, end = 20.dp, top = 22.dp, bottom = 16.dp),
      verticalArrangement = Arrangement.spacedBy(6.dp), horizontalAlignment = Alignment.CenterHorizontally,
    ) {
      Text(
        L("Pawn Promotion!").uppercase(), color = theme.words(dark = dark),
        style = serif.copy(fontSize = 15.sp, letterSpacing = 1.2.sp),
      )
      Text(
        L("Choose a piece to promote to:"), color = if (dark) Color.White else Color.Black,
        style = serif.copy(fontSize = 20.sp),
      )
      Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        for (move in moves) {
          val id = move.promotion ?: continue
          val kind = variant.kind(withID = id) ?: continue
          PromotionChoice(
            image = pieceImageName(piece = Piece(side, id), variant = variant), dark = dark,
            track = theme.accent.copy(alpha = if (dark) 0.18f else 0.13f),
            action = { choose(move) },
            modifier = Modifier.size(pieceSide)
              .testTag(A11y.Board.promotion(kind.name))
              .semantics {
                contentDescription = BoardAccessibility.kindLabel(kind)
                role = Role.Button
              },
          )
        }
      }
    }
  }
}

/// A piece to promote to: while pressed, it sinks a little onto a pale tile of the accent.
@Composable
private fun PromotionChoice(image: String, dark: Boolean, track: Color, action: () -> Unit, modifier: Modifier = Modifier) {
  PressableButton(action = action, modifier = modifier) { isPressed ->
    val sunk by animated(if (isPressed) 0.92f else 1f, Animation.snappy(duration = 0.15))
    val lit by animated(if (isPressed) 1f else 0f, Animation.snappy(duration = 0.15))
    Box(
      Modifier.fillMaxSize()
        .graphicsLayer {
          scaleX = sunk
          scaleY = sunk
        }
        .background(track.copy(alpha = track.alpha * lit), RoundedCornerShape(14.dp))
        .padding(8.dp),
    ) {
      // The white line every piece has on a dark background (`PieceOutline(width: 1.2)`): the
      // piece's shape, white, at eight points round it.
      if (dark) {
        for (step in 0 until 8) {
          val angle = step / 8.0 * 2 * PI
          Image(
            image, Modifier.fillMaxSize().graphicsLayer {
              translationX = (1.2 * cos(angle) * density).toFloat()
              translationY = (1.2 * sin(angle) * density).toFloat()
            },
            template = Color.White,
          )
        }
      }
      Image(image, Modifier.fillMaxSize())
    }
  }
}
