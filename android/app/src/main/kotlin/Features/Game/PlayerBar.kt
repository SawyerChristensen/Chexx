package com.owlorchard.hexchess

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.GenericShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import kotlin.math.min
import kotlin.math.sqrt

/// What a `PlayerBar` is laid out by, which the row under the player's bar shares.
object PlayerBar {
  /// The picture's width. The buttons at the left of the row under the player's bar are as wide
  /// (`GameControls`), so that the picture stands right over the first of them.
  fun portraitWidth(arrangement: BoardPageArrangement): Double = when (arrangement) {
    BoardPageArrangement.column, BoardPageArrangement.narrowPanel -> 48.0
    BoardPageArrangement.stacked -> 56.0
    BoardPageArrangement.panel -> 64.0
  }

  /// Between the picture and the words.
  internal const val spacing = 10.0
  /// Between the name and the line under it.
  internal const val lineSpacing = 2.0
}

/// One player of a game, in a bar against the board, as chess.com has them: the opponent's over
/// it and the player's under it. Their king or their photo, their name with their flag, under the
/// name their rating, the pieces they have taken and how far ahead they are, and at the right,
/// where chess.com has the clock, what the game says of them (`PlayerNote`): that it is their
/// turn, that they are thinking or awaited, that they are in check, and at the end their score.
/// The picture and the name are large: who you are playing matters (Sawyer, December 2026). In the
/// column or the narrow panel beside a board, they are a size smaller; in the panel where there is
/// room (a tablet on its side), a size larger.
///
/// Under the board, a name too long to fit whole beside the note has the bar's whole width, and
/// the note goes toward the corner of the board's frame next to the bar, which the hexagon leaves
/// empty, at the right: just under the opponent's name, beside the rating, and over the player's
/// bar (`PlayerBarLayout`). Each bar decides for itself.
///
/// The name is never shrunk, and has the same room at every move (`PlayerNote` keeps the note's):
/// a long one that does not fit even so is cut short. The rating is under it, where a long name
/// leaves it room (Sawyer, December 2026).
///
/// - `taken`: The pieces this side has taken, the least valuable first.
/// - `lead`: By how much this side is ahead on the board, if it is.
/// - `turnNote`: What the note says at each of this side's turns: `yourTurn`, `thinking` or
///   `waiting`.
/// - `laterNotes`: What else the note may come to say in this game, which the large panel keeps
///   room for.
/// - `boardEdge`: Which side of the bar the board is on: under the opponent's (`Edge.bottom`),
///   over the player's (`Edge.top`).
@Composable
fun PlayerBar(
  seat: GameSeat,
  variant: Variant,
  taken: List<Piece>,
  lead: Int?,
  note: PlayerNote.Kind,
  turnNote: PlayerNote.Kind,
  laterNotes: List<PlayerNote.Kind> = emptyList(),
  boardEdge: Edge,
  modifier: Modifier = Modifier,
) {
  val arrangement = LocalBoardPageArrangement.current
  // The bar's height: in the large panel, for its larger picture and name.
  val height = if (arrangement == BoardPageArrangement.panel) 64.0 else 52.0
  // There are pieces taken, or a lead, to show under the name.
  val hasTaken = taken.isNotEmpty() || lead != null
  // There is something to show under the name: the rating, or what has been taken.
  val hasSecondLine = seat.rating != null || hasTaken
  val portrait = PlayerBar.portraitWidth(arrangement)

  PlayerBarLayout(
    boardEdge = boardEdge, noteMayMove = arrangement == BoardPageArrangement.stacked,
    // ANDROID: in the column too (a foldable half open like a laptop), whose bars are as narrow.
    growsForNote = arrangement.isNarrow, rowHeight = height,
    beforeName = portrait + PlayerBar.spacing, lineSpacing = PlayerBar.lineSpacing,
    // In from the edges as far as the board's widest row; the column beside a board and the
    // panels have their own margins.
    modifier = modifier
      .padding(horizontal = if (arrangement == BoardPageArrangement.stacked) 16.dp else 0.dp)
      .testTag(A11y.Game.playerBar(seat.side))
      .semantics { contentDescription = seat.name },
  ) {
    Row(horizontalArrangement = Arrangement.spacedBy(PlayerBar.spacing.dp), verticalAlignment = Alignment.CenterVertically) {
      SeatPortrait(seat = seat, variant = variant, width = portrait, isBesideWords = true)
      // All the room the note leaves: the name is level with the picture until there is a line
      // under it, then makes room.
      Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(PlayerBar.lineSpacing.dp)) {
        Name(seat, arrangement)
        AnimatedVisibility(hasSecondLine, enter = fadeIn(), exit = fadeOut()) { UnderName(seat, taken, lead, variant, arrangement) }
      }
    }
    // The name and the line under it as long as they are, drawn nowhere: whether the note fits
    // beside the one, and in the corner beside the other.
    Box(Modifier.clearAndSetSemantics {}) { Name(seat, arrangement) }
    Box(Modifier.clearAndSetSemantics {}) { if (hasSecondLine) UnderName(seat, taken, lead, variant, arrangement) }
    // It takes no touches: in the board's corner, one there still reaches the board.
    PlayerNote(kind = note, turn = turnNote, later = laterNotes)
  }
}

/// The name, which ends in the flag (`Country.name`), and before it the CPU's chip, a little
/// smaller than the name.
/// The chip stands a little into the gap before the words, as the king's picture has room of its
/// own at its sides, and close to the name: its trailing padding was 3 points more, which Sawyer
/// found too far from the name (December 2026).
@Composable
private fun Name(seat: GameSeat, arrangement: BoardPageArrangement) {
  val isNarrow = arrangement.isNarrow
  val isDark = GameColors.isDark()
  // The name's: a headline, a third title or a second, in the serif.
  val size = when (arrangement) {
    BoardPageArrangement.column, BoardPageArrangement.narrowPanel -> 17.0
    BoardPageArrangement.stacked -> 20.0
    BoardPageArrangement.panel -> 22.0
  }
  // The CPU's chip's, a little smaller than the name.
  val chip = when (arrangement) {
    BoardPageArrangement.column, BoardPageArrangement.narrowPanel -> 15.0
    BoardPageArrangement.stacked -> 17.0
    BoardPageArrangement.panel -> 20.0
  }
  val quiet = SystemColors.secondaryLabel(isDark)
  Row(horizontalArrangement = Arrangement.spacedBy(if (isNarrow) 5.dp else 6.dp), verticalAlignment = Alignment.CenterVertically) {
    if (seat.isCPU) {
      // The room the iPhone's symbol takes, 1.28 of its size, less what it stands into the gap
      // before it, and the chip in the middle of that room.
      val leading = if (isNarrow) -5.0 else -4.5
      val trailing = if (isNarrow) 4.0 else 5.5
      Box(Modifier.width((chip * ChipRoom + leading + trailing).dp)) {
        GameSymbol("cpu", size = chip, color = quiet, modifier = Modifier.offset(x = (leading + chip * (ChipRoom - 0.99) / 2).dp))
      }
    }
    BasicText(
      seat.name,
      style = GameLettering.serif(size, FontWeight.SemiBold, if (seat.isEmpty) quiet else SystemColors.label(isDark)),
      maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis,
      // What UI tests know a joined opponent by; an empty seat is nobody's.
      modifier = if (seat.isOpponentElsewhere) Modifier.testTag(A11y.Online.opponent) else Modifier,
    )
  }
}

/// How wide the iPhone's chip symbol stands, for each point of its size.
private const val ChipRoom = 1.28

/// Under the name: the rating, then the pieces taken and the lead.
@Composable
private fun UnderName(seat: GameSeat, taken: List<Piece>, lead: Int?, variant: Variant, arrangement: BoardPageArrangement) {
  val isLarge = arrangement == BoardPageArrangement.panel
  Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
    val rating = seat.rating
    if (rating != null) {
      BasicText(
        "($rating)",
        style = GameLettering.serif(if (isLarge) 17.0 else 15.0, color = SystemColors.secondaryLabel(GameColors.isDark()), monospacedDigit = true),
        maxLines = 1, softWrap = false)
    }
    if (taken.isNotEmpty() || lead != null) {
      TakenPieces(pieces = taken, lead = lead, variant = variant, size = if (isLarge) 24.0 else 17.0)
    }
  }
}

/// A seat's picture: its own king, standing on the page with no tile behind it (Sawyer, December
/// 2026), which also says which side it is. A player with a photo has that instead, in a hexagon
/// like the board's tiles, as the leaderboard and the profile draw one, and the king until the
/// photo has loaded.
///
/// - `width`: The room it takes is a tile's, this wide; the king is as tall as that.
/// - `isBesideWords`: It stands beside a line of words, as in a `PlayerBar`: the king is then put
///   by its weight and not by its picture. Its cross is thin and stands over a heavy crown, so a
///   king whose picture is level with the words looks lower than they are (Sawyer, December 2026).
@Composable
fun SeatPortrait(seat: GameSeat, variant: Variant, width: Double, isBesideWords: Boolean = false, modifier: Modifier = Modifier) {
  val height = width * sqrt(3.0) / 2
  val accent = LocalAppTheme.current.accent
  val king = @Composable {
    val piece = Piece(seat.side, PieceKind.ID.king)
    PieceOutline(width = 1.2, modifier = Modifier.fillMaxSize().offset(y = (if (isBesideWords) -height * SeatKingsWeight else 0.0).dp)) {
      PieceImage(piece = piece, variant = variant, modifier = Modifier.fillMaxSize())
    }
  }
  Box(
    modifier.size(width.dp, height.dp).alpha(if (seat.isEmpty) 0.45f else 1f).clearAndSetSemantics {},
    contentAlignment = Alignment.Center,
  ) {
    val photo = seat.photo
    if (photo != null) {
      PlayerPhotoView(
        photo = photo,
        content = { image ->
          Image(
            platformImage = image, contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxSize().clip(SeatHexagon).border(1.5.dp, accent, SeatHexagon))
        },
        placeholder = king,
      )
    } else {
      king()
    }
  }
}

/// How far under the middle of the king's picture the middle of its weight is, for each point of
/// the picture's height: measured from the artwork, white's and black's alike.
private const val SeatKingsWeight = 0.067

/// A regular hexagon, flat on top like the board's tiles, as large as fits (`FlatHexagon`).
private val SeatHexagon: Shape = GenericShape { size, _ ->
  val radius = min(size.width / 2, size.height / sqrt(3f))
  val half = radius * sqrt(3f) / 2
  val x = size.width / 2
  val y = size.height / 2
  moveTo(x - radius, y)
  lineTo(x - radius / 2, y - half)
  lineTo(x + radius / 2, y - half)
  lineTo(x + radius, y)
  lineTo(x + radius / 2, y + half)
  lineTo(x - radius / 2, y + half)
  close()
}
