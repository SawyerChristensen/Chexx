package com.owlorchard.hexchess

import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.layoutId
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/// The pages of the rules, in order: Gliński's game from the pieces' moves to the credits, a topic
/// to a page, so that a page needs no turning partway through. Each text is the 1.x tutorial's,
/// under the same key, so every translation still applies.
enum class RulesPage(val rawValue: Int) {
  introduction(0), rook(1), bishop(2), queen(3), king(4), knight(5), pawn(6), differences(7), acknowledgements(8);

  val id: Int get() = rawValue

  /// Its number at the foot of the page, from 1.
  val number: Int get() = rawValue + 1

  /// Its line in the table of contents.
  val title: String
    get() = when (this) {
      introduction -> L("1. Introduction")
      rook -> L("The Rook")
      bishop -> L("The Bishop")
      queen -> L("The Queen")
      king -> L("The King")
      knight -> L("The Knight")
      pawn -> L("The Pawn")
      differences -> L("3. Other Differences")
      acknowledgements -> L("4. Acknowledgements")
    }

  /// Whether the page has a diagram, which takes the room its text leaves; on a page without one,
  /// the text sits in the middle of the page.
  val hasPicture: Boolean get() = this != introduction && this != acknowledgements

  /// Whether the page's diagram is drawn the same size as the other pieces' on a page of its own:
  /// a piece's moves, on the same board, page after page. The game under part 3's longer text is
  /// drawn as large as its page allows.
  val sharesPictureSize: Boolean get() = pieces.contains(this)

  companion object {
    val allCases: List<RulesPage> get() = entries

    fun fromRaw(rawValue: Int): RulesPage? = entries.getOrNull(rawValue)

    /// The pages of part 2, Piece Movement, one for each piece.
    val pieces: List<RulesPage> = listOf(rook, bishop, queen, king, knight, pawn)
  }
}

/// What is on a page of the rules: its headings, paragraphs and picture, one after another in the
/// column they are put in (`RulesPageView`).
@Composable
fun RulesPageContent(page: RulesPage) {
  when (page) {
    RulesPage.introduction -> {
      RulesTitle()
      PartHeading(L("1. Introduction"))
      Paragraph(L("      The most popular form of hexagonal chess was created by Władysław Gliński in 1936. During its peak in Eastern Europe there were once more than half a million players of Gliński's game. While many variants have since been created, Gliński's remains the most popular. It is played similarly to regular chess, albeit with some notable differences."))
    }
    RulesPage.rook -> {
      PartHeading(L("2. Piece Movement"))
      PieceHeading(L("The Rook"))
      Paragraph(
        L("      The rook moves orthogonally in straight lines. This means the rook moves across the edges of each tile. Because a hexagon has six edges instead of a square's four, there are six possible directions the rook can move in hexagonal chess."),
        // The first board that moves: an invitation, which the others need no longer.
        then = L("Try moving it here:"),
      )
      RulesPicture(Diagram.moves(PieceKind.ID.rook))
    }
    RulesPage.bishop -> {
      PieceHeading(L("The Bishop"))
      Paragraph(L("      The bishop moves along the diagonals (towards the corners of its tile rather than its edges) and always stays on its color. Since a hexagon has six corners, there are six possible diagonal directions. Note that in hexagonal chess, the corners of hexagons diagonal to each other do not touch."))
      RulesPicture(Diagram.moves(PieceKind.ID.bishop))
    }
    RulesPage.queen -> {
      PieceHeading(L("The Queen"))
      Paragraph(L("      The queen combines the orthogonal movement of the rook with the diagonal movement of the bishop, granting her a total of 12 possible directions. As in standard chess, the queen remains the most dangerous and valuable piece on the board."))
      RulesPicture(Diagram.moves(PieceKind.ID.queen))
    }
    RulesPage.king -> {
      PieceHeading(L("The King"))
      Paragraph(L("      The king moves similarly to the queen, but can only move one tile in any direction. A beginner's mistake is forgetting about the one-tile diagonal movement, as those tiles do not share an edge with the king's tile."))
      RulesPicture(Diagram.moves(PieceKind.ID.king))
    }
    RulesPage.knight -> {
      PieceHeading(L("The Knight"))
      Paragraph(L("      The knight moves in a slightly obtuse L-shape. It travels two tiles orthogonally (across edges) and then one tile to the left or right. The knight is the only piece that can jump over other pieces to reach its destination."))
      RulesPicture(Diagram.moves(PieceKind.ID.knight))
    }
    RulesPage.pawn -> {
      PieceHeading(L("The Pawn"))
      Paragraph(L("      The pawn advances one tile at a time along the columns, with the option to advance two tiles on its first move. It can still be captured en passant. It captures pieces to its immediate left and right (not \"diagonally\" in the hexagonal sense) and can be promoted to any other piece upon reaching the last row."))
      RulesPicture(Diagram.moves(PieceKind.ID.pawn))
    }
    RulesPage.differences -> {
      PartHeading(L("3. Other Differences"))
      Paragraph(L("      There is no castling in hexagonal chess. There are also nine pawns instead of eight, as well as three bishops (one for each color) instead of the usual two."))
      RulesPicture(Diagram.game)
      Paragraph(
        L("      All legal moves are highlighted by default when playing in any mode. To disable this, simply toggle the \"Show Legal Moves\" option in settings. When playing in the \"Pass & Play\" mode, the board rotates after each player's turn. To make this rotation instant, enable the \"Low Motion\" option in settings."),
        type = PhoneType.footnote,
      )
    }
    RulesPage.acknowledgements -> {
      PartHeading(L("4. Acknowledgements"))
      Credit(L("      Original Rules by Władysław Gliński"))
      Credit(L("      App by Sawyer Christensen"))
      Credit(L("      Pieces by Cburnett, CC BY-SA 3.0, via Wikimedia Commons"))
      Credit(L("      Main Menu Theme - Habanera by Georges Bizet, via the YouTube Audio Library"))
    }
  }
}

// MARK: - Parts of a page

/// The title page's heading: the book's name and the variant's, over a rule. On a page of its own
/// (`LocalIsBookPage`), under the menu's king.
@Composable
private fun RulesTitle() {
  if (LocalIsBookPage.current) {
    // Smaller where the page is short of room, before the text is: a part of the page by itself
    // (`GivesWay`), the page's parts being as far apart as the title's.
    val drawn = AppleImages.size("white_king_logo")
    val shape = if (drawn != null && drawn.height > 0) (drawn.width / drawn.height).toFloat() else 1f
    Image(
      "white_king_logo", contentScale = ContentScale.Fit,
      modifier = Modifier
        .layoutId(GivesWay)
        .padding(top = 10.dp)
        .heightIn(max = RulesTitle.kingHeight.dp)
        .aspectRatio(shape, matchHeightConstraintsFirst = true),
    )
  }
  Column(
    modifier = Modifier.fillMaxWidth(),
    verticalArrangement = Arrangement.spacedBy(RulesPageView.spacing.dp), horizontalAlignment = Alignment.CenterHorizontally,
  ) {
    PhoneWords(
      text = L("How to Play Hexagonal Chess"), type = PhoneType.largeTitle, weight = FontWeight.SemiBold,
      modifier = Modifier.padding(top = 20.dp).semantics { heading() },
    )
    // The key misspells Gliński; its English translation does not.
    PhoneWords(text = L("Glińkski's Variant"), type = PhoneType.title3, weight = FontWeight.Medium, italic = true)
    RulesDivider(modifier = Modifier.padding(10.dp))
  }
}

private object RulesTitle {
  /// The tallest the king over the title is drawn.
  const val kingHeight = 96.0
}

/// A rule across the column: the iPhone's `Divider`, a pixel of its separator's grey.
@Composable
internal fun RulesDivider(modifier: Modifier = Modifier) {
  Box(modifier.fillMaxWidth().height((1 / LocalDensity.current.density).dp).background(SystemColors.separator(isSystemInDarkTheme())))
}

/// A numbered part of the rules.
@Composable
private fun PartHeading(text: String) {
  PhoneWords(
    text = text, type = PhoneType.title2, weight = FontWeight.Medium, alignment = TextAlign.Start,
    modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp).semantics { heading() },
  )
}

/// A piece's name, over how it moves.
@Composable
private fun PieceHeading(text: String) {
  PhoneWords(text = text, type = PhoneType.title2, italic = true, modifier = Modifier.semantics { heading() })
}

/// Body text, its first line indented by the spaces its key begins with. A sentence of its own key
/// may end it (`then`), so that each keeps its translations.
@Composable
private fun Paragraph(text: String, then: String? = null, type: PhoneType = PhoneType.body, italic: Boolean = false) {
  PhoneWords(
    text = if (then != null) L("%@ %@", text, then) else text,
    type = type, italic = italic,
    // In dark mode a little softer than the headings' white, as a book read at night is: pure
    // white on black glares in a long read (Sawyer, December 2026).
    color = if (isSystemInDarkTheme()) Color(white = 0.86) else SystemColors.label(dark = false),
    alignment = TextAlign.Start,
    modifier = Modifier.fillMaxWidth(),
  )
}

/// A line of the acknowledgements.
@Composable
private fun Credit(text: String) {
  Paragraph(text, italic = true)
}

/// What a page's diagram shows.
internal sealed interface Diagram {
  /// The piece alone, every tile it may go to lit, to be moved about (`LessonBoard`).
  data class moves(val kind: PieceKind.ID) : Diagram

  /// A game from the start, to play both sides of (`PracticeBoard`).
  data object game : Diagram
}

/// A diagram of the board, drawn in the player's theme as a game's board is. In a column it is as
/// wide as the text. On a page of its own (`LocalIsBookPage`) it is right under its text, and the
/// room its text leaves beyond it is at the foot of the page (Sawyer, December 2026: set at the
/// foot of that room, so that facing diagrams lined up, a board stood far below a shorter page's
/// text). A piece's diagram is drawn at the height the six share (`LocalBookPictureHeight`), any
/// other as large as the room its text leaves allows. Either is drawn smaller where its text needs
/// the room.
@Composable
private fun RulesPicture(diagram: Diagram) {
  val fitsPage = LocalIsBookPage.current
  val sharedHeight = LocalBookPictureHeight.current
  val visit = LocalPageVisit.current
  if (LocalOmitsPictures.current) {
    // Nothing, but the space above it is kept: what is measured is the page around it.
    Spacer(Modifier.height(0.dp))
    return
  }
  val room = when {
    fitsPage && sharedHeight != null -> Modifier.layoutId(GivesWay).heightIn(max = sharedHeight.dp)
    // Only as tall as the board drawn in the room: a board as wide as the text, in a window taller
    // than it needs, would otherwise stand in the middle of the room, apart from both.
    fitsPage -> Modifier.layoutId(GivesWay)
    // ANDROID: in a column, no taller than the window it scrolls in (`ScrollReader`), so that a
    // phone on its side shows all of a board at once.
    else -> LocalColumnPictureHeight.current?.let { Modifier.heightIn(max = it.dp) } ?: Modifier
  }
  // The board keeps a tile's width clear at its sides itself.
  when (diagram) {
    is Diagram.moves ->
      // Made again, its pieces back where they started, each time the page comes back.
      key(visit) { LessonBoard(diagram.kind, modifier = room.padding(vertical = 10.dp)) }
    Diagram.game ->
      // Made again, back at the start, each time the page comes back.
      key(visit) { PracticeBoard(modifier = room.padding(vertical = 10.dp)) }
  }
}

/// A page of the rules is drawn on its own, in a frame it fills, rather than in a column: its
/// pictures shrink to leave its text room, and the title page has the king (`RulesPageView`).
val LocalIsBookPage = compositionLocalOf { false }

/// On a page of its own, the height a piece's diagram is drawn at (`BookGeometry.pictureHeight`);
/// nil for the size its text leaves it.
val LocalBookPictureHeight = compositionLocalOf<Double?> { null }

/// In a column, the tallest a diagram is drawn: the window it scrolls in; nil for as wide as the
/// text.
val LocalColumnPictureHeight = compositionLocalOf<Double?> { null }

/// The page is being measured without its diagrams, to size them (`RulesPageText`).
val LocalOmitsPictures = compositionLocalOf { false }

/// How many times the page has left the screen: a reader counts one more each time, once it is
/// out of sight, and the page's board starts again (`LessonBoard`, `PracticeBoard`), so that a
/// page turned back to shows its pieces where they started.
val LocalPageVisit = compositionLocalOf { 0 }
