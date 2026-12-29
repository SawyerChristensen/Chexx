import HexChessCore
import HexChessUI
import SwiftUI

/// The pages of the rules, in order: Gliński's game from the pieces' moves to the credits, a topic
/// to a page, so that a page needs no turning partway through. Each text is the 1.x tutorial's,
/// under the same key, so every translation still applies.
enum RulesPage: Int, CaseIterable, Identifiable {
    case introduction, rook, bishop, queen, king, knight, pawn, differences, acknowledgements

    var id: Int { rawValue }

    /// Its number at the foot of the page, from 1.
    var number: Int { rawValue + 1 }

    /// Its line in the table of contents.
    var title: LocalizedStringKey {
        switch self {
        case .introduction: "1. Introduction"
        case .rook: "The Rook"
        case .bishop: "The Bishop"
        case .queen: "The Queen"
        case .king: "The King"
        case .knight: "The Knight"
        case .pawn: "The Pawn"
        case .differences: "3. Other Differences"
        case .acknowledgements: "4. Acknowledgements"
        }
    }

    /// Whether the page has a diagram, which takes the room its text leaves; on a page without one,
    /// the text sits in the middle of the page.
    var hasPicture: Bool {
        self != .introduction && self != .acknowledgements
    }

    /// The pages of part 2, Piece Movement, one for each piece.
    static let pieces: [RulesPage] = [.rook, .bishop, .queen, .king, .knight, .pawn]

    /// Whether the page's diagram is drawn the same size as the other pieces' on a page of its own
    /// (`BookGeometry.pictureHeight`): a piece's moves, on the same board, page after page. The
    /// game under part 3's longer text is drawn as large as its page allows.
    var sharesPictureSize: Bool {
        Self.pieces.contains(self)
    }
}

/// What is on a page of the rules: its headings, paragraphs and picture.
struct RulesPageContent: View {
    let page: RulesPage

    var body: some View {
        switch page {
        case .introduction:
            RulesTitle()
            PartHeading("1. Introduction")
            Paragraph("      The most popular form of hexagonal chess was created by Władysław Gliński in 1936. During its peak in Eastern Europe there were once more than half a million players of Gliński's game. While many variants have since been created, Gliński's remains the most popular. It is played similarly to regular chess, albeit with some notable differences.")
        case .rook:
            PartHeading("2. Piece Movement")
            PieceHeading("The Rook")
            Paragraph("      The rook moves orthogonally in straight lines. This means the rook moves across the edges of each tile. Because a hexagon has six edges instead of a square's four, there are six possible directions the rook can move in hexagonal chess.",
                // The first board that moves: an invitation, which the others need no longer.
                then: "Try moving it here:")
            RulesPicture(.moves(.rook))
        case .bishop:
            PieceHeading("The Bishop")
            Paragraph("      The bishop moves along the diagonals (towards the corners of its tile rather than its edges) and always stays on its color. Since a hexagon has six corners, there are six possible diagonal directions. Note that in hexagonal chess, the corners of hexagons diagonal to each other do not touch.")
            RulesPicture(.moves(.bishop))
        case .queen:
            PieceHeading("The Queen")
            Paragraph("      The queen combines the orthogonal movement of the rook with the diagonal movement of the bishop, granting her a total of 12 possible directions. As in standard chess, the queen remains the most dangerous and valuable piece on the board.")
            RulesPicture(.moves(.queen))
        case .king:
            PieceHeading("The King")
            Paragraph("      The king moves similarly to the queen, but can only move one tile in any direction. A beginner's mistake is forgetting about the one-tile diagonal movement, as those tiles do not share an edge with the king's tile.")
            RulesPicture(.moves(.king))
        case .knight:
            PieceHeading("The Knight")
            Paragraph("      The knight moves in a slightly obtuse L-shape. It travels two tiles orthogonally (across edges) and then one tile to the left or right. The knight is the only piece that can jump over other pieces to reach its destination.")
            RulesPicture(.moves(.knight))
        case .pawn:
            PieceHeading("The Pawn")
            Paragraph("      The pawn advances one tile at a time along the columns, with the option to advance two tiles on its first move. It can still be captured en passant. It captures pieces to its immediate left and right (not \"diagonally\" in the hexagonal sense) and can be promoted to any other piece upon reaching the last row.")
            RulesPicture(.moves(.pawn))
        case .differences:
            PartHeading("3. Other Differences")
            Paragraph("      There is no castling in hexagonal chess. There are also nine pawns instead of eight, as well as three bishops (one for each color) instead of the usual two.")
            RulesPicture(.game)
            Paragraph("      All legal moves are highlighted by default when playing in any mode. To disable this, simply toggle the \"Show Legal Moves\" option in settings. When playing in the \"Pass & Play\" mode, the board rotates after each player's turn. To make this rotation instant, enable the \"Low Motion\" option in settings.")
                .font(.phone(.footnote))
        case .acknowledgements:
            PartHeading("4. Acknowledgements")
            Credit("      Original Rules by Władysław Gliński")
            Credit("      App by Sawyer Christensen")
            Credit("      Pieces by Cburnett, CC BY-SA 3.0, via Wikimedia Commons")
            Credit("      Main Menu Theme - Habanera by Georges Bizet, via the YouTube Audio Library")
        }
    }
}

// MARK: - Parts of a page

/// The title page's heading: the book's name and the variant's, over a rule. On a page of its own
/// (`isBookPage`), under the menu's king.
private struct RulesTitle: View {
    @Environment(\.isBookPage) private var isBookPage

    var body: some View {
        VStack(spacing: 10) {
            if isBookPage {
                // Smaller where the page is short of room, before the text is.
                Image("white_king_logo")
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 96)
                    .padding(.top, 10)
                    .layoutPriority(-1)
                    .accessibilityHidden(true)
            }
            Text("How to Play Hexagonal Chess")
                .font(.phone(.largeTitle))
                .fontWeight(.semibold)
                .multilineTextAlignment(.center)
                .padding(.top, 20)
                .accessibilityAddTraits(.isHeader)
            // The key misspells Gliński; its English translation does not.
            Text("Glińkski's Variant")
                .font(.phone(.title3))
                .fontWeight(.medium)
                .italic()
            Divider()
                .padding(10)
        }
    }
}

/// A numbered part of the rules.
private struct PartHeading: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.phone(.title2))
            .fontWeight(.medium)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 5)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A piece's name, over how it moves.
private struct PieceHeading: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.phone(.title2))
            .italic()
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Body text, its first line indented by the spaces its key begins with. A sentence of its own key
/// may end it (`then`), so that each keeps its translations.
private struct Paragraph: View {
    let text: LocalizedStringKey
    let ending: LocalizedStringKey?

    init(_ text: LocalizedStringKey, then ending: LocalizedStringKey? = nil) {
        self.text = text
        self.ending = ending
    }

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        paragraph
            // In dark mode a little softer than the headings' white, as a book read at night is:
            // pure white on black glares in a long read (Sawyer, December 2026).
            .foregroundStyle(colorScheme == .dark ? Color(white: 0.86) : Color.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var paragraph: Text {
        if let ending {
            Text("\(Text(text)) \(Text(ending))")
        } else {
            Text(text)
        }
    }
}

/// A line of the acknowledgements.
private struct Credit: View {
    let text: LocalizedStringKey

    init(_ text: LocalizedStringKey) {
        self.text = text
    }

    var body: some View {
        Paragraph(text)
            .italic()
    }
}

/// A diagram of the board, drawn in the player's theme as a game's board is. In a column it is as
/// wide as the text. On a page of its own (`isBookPage`) it is right under its text, and the room
/// its text leaves beyond it is at the foot of the page (Sawyer, December 2026: set at the foot of
/// that room, so that facing diagrams lined up, a board stood far below a shorter page's text). A
/// piece's diagram is drawn at the height the six share (`bookPictureHeight`), any other as large as
/// the room its text leaves allows. Either is drawn smaller where its text needs the room.
private struct RulesPicture: View {
    enum Diagram {
        /// The piece alone, every tile it may go to lit, to be moved about (`LessonBoard`).
        case moves(PieceKind.ID)
        /// A game from the start, to play both sides of (`PracticeBoard`).
        case game
    }

    let diagram: Diagram

    @Environment(\.isBookPage) private var fitsPage
    @Environment(\.bookPictureHeight) private var sharedHeight
    @Environment(\.omitsPictures) private var isOmitted
    @Environment(\.pageVisit) private var visit

    init(_ diagram: Diagram) {
        self.diagram = diagram
    }

    var body: some View {
        if isOmitted {
            // Nothing, but the space above it is kept: what is measured is the page around it.
            Color.clear
                .frame(height: 0)
        } else if fitsPage, let sharedHeight {
            image
                .frame(maxHeight: sharedHeight)
                .layoutPriority(-1)
        } else if fitsPage {
            // Only as tall as the board drawn in the room: a board as wide as the text, in a window
            // taller than it needs, would otherwise stand in the middle of the room, apart from both.
            image
                .layoutPriority(-1)
        } else {
            image
        }
    }

    /// The board keeps a tile's width clear at its sides itself.
    @ViewBuilder private var image: some View {
        switch diagram {
        case .moves(let kind):
            LessonBoard(kind)
                // Made again, its pieces back where they started, each time the page comes back.
                .id(visit)
                .padding(.vertical, 10)
        case .game:
            PracticeBoard()
                // Made again, back at the start, each time the page comes back.
                .id(visit)
                .padding(.vertical, 10)
        }
    }
}

extension EnvironmentValues {
    /// A page of the rules is drawn on its own, in a frame it fills, rather than in a column: its
    /// pictures shrink to leave its text room, and the title page has the king (`RulesPageView`).
    @Entry var isBookPage = false
    /// On a page of its own, the height a piece's diagram is drawn at (`BookGeometry.pictureHeight`);
    /// nil for the size its text leaves it.
    @Entry var bookPictureHeight: CGFloat?
    /// The page is being measured without its diagrams, to size them (`RulesPageText`).
    @Entry var omitsPictures = false
    /// How many times the page has left the screen: a reader counts one more each time, once it is
    /// out of sight, and the page's board starts again (`LessonBoard`, `PracticeBoard`), so that a
    /// page turned back to shows its pieces where they started.
    @Entry var pageVisit = 0
}
