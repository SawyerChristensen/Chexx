import HexChessCore
import HexChessUI
import SwiftUI

/// One player of a game, in a bar against the board, as chess.com has them: the opponent's over
/// it and the player's under it. Their king or their photo, their name with their flag, under the
/// name their rating, the pieces they have taken and how far ahead they are, and at the right,
/// where chess.com has the clock, what the game says of them (`PlayerNote`): that it is their
/// turn, that they are thinking or awaited, that they are in check, and at the end their score.
/// The picture and the name are large: who you are playing matters (Sawyer, December 2026). In the
/// column or the narrow panel beside a board, they are a size smaller; in the panel where there is
/// room (a Mac, an iPad on its side), a size larger.
///
/// Under the board, a name too long to fit whole beside the note has the bar's whole width, and
/// the note goes toward the corner of the board's frame next to the bar, which the hexagon leaves
/// empty, at the right: just under the opponent's name, beside the rating, and over the player's
/// bar (`PlayerBarLayout`). Each bar decides for itself.
///
/// The name is never shrunk, and has the same room at every move (`PlayerNote` keeps the note's):
/// a long one that does not fit even so is cut short. It shrank to make room for "Your turn" and
/// "Thinking...", and grew back after them, at every move. The rating is under it, where a long
/// name leaves it room (Sawyer, December 2026).
struct PlayerBar: View {
    let seat: GameSeat
    let variant: Variant
    /// The pieces this side has taken, the least valuable first.
    let taken: [Piece]
    /// By how much this side is ahead on the board, if it is.
    let lead: Int?
    let note: PlayerNote.Kind
    /// What the note says at each of this side's turns: `.yourTurn`, `.thinking` or `.waiting`.
    let turnNote: PlayerNote.Kind
    /// What else the note may come to say in this game, which the large panel keeps room for.
    var laterNotes: [PlayerNote.Kind] = []
    /// Which side of the bar the board is on: under the opponent's, over the player's.
    let boardEdge: VerticalEdge

    @Environment(\.boardPageArrangement) private var arrangement

    /// The bar's height: in the large panel, for its larger picture and name.
    private var height: CGFloat { arrangement == .panel ? 64 : 52 }

    /// Between the picture and the words.
    private static let spacing: CGFloat = 10
    /// Between the name and the line under it.
    private static let lineSpacing: CGFloat = 2

    /// The picture's width. The buttons at the left of the row under the player's bar are as wide
    /// (`GameControls`), so that the picture stands right over the first of them.
    static func portraitWidth(in arrangement: BoardPageArrangement) -> CGFloat {
        switch arrangement {
        case .column, .narrowPanel: 48
        case .stacked: 56
        case .panel: 64
        }
    }

    /// There are pieces taken, or a lead, to show under the name.
    private var hasTaken: Bool { !taken.isEmpty || lead != nil }

    /// There is something to show under the name: the rating, or what has been taken.
    private var hasSecondLine: Bool { seat.rating != nil || hasTaken }

    /// In the column or the narrow panel beside a board.
    private var isNarrow: Bool { arrangement.isNarrow }

    /// The name's.
    private var nameFont: Font {
        switch arrangement {
        case .column, .narrowPanel: .phone(.headline, design: .serif)
        case .stacked: .phone(.title3, design: .serif, weight: .semibold)
        case .panel: .phone(.title2, design: .serif, weight: .semibold)
        }
    }

    var body: some View {
        PlayerBarLayout(
            boardEdge: boardEdge, noteMayMove: arrangement == .stacked,
            growsForNote: arrangement == .narrowPanel, rowHeight: height,
            beforeName: Self.portraitWidth(in: arrangement) + Self.spacing, lineSpacing: Self.lineSpacing
        ) {
            HStack(spacing: Self.spacing) {
                SeatPortrait(
                    seat: seat, variant: variant, width: Self.portraitWidth(in: arrangement),
                    isBesideWords: true)
                VStack(alignment: .leading, spacing: Self.lineSpacing) {
                    name
                    if hasSecondLine {
                        underName
                            .transition(.opacity)
                    }
                }
                // The name is level with the picture until there is a line under it, then makes room.
                .animation(.easeInOut(duration: 0.25), value: hasSecondLine)
                // All the room the note leaves: a spacer beside the name took half of it, and the
                // name was cut short with room to spare.
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The name and the line under it as long as they are, drawn nowhere: whether the note
            // fits beside the one, and in the corner beside the other.
            name
                .hidden()
                .accessibilityHidden(true)
            ZStack { if hasSecondLine { underName } }
                .hidden()
                .accessibilityHidden(true)
            // It takes no touches: in the board's corner, one there still reaches the board.
            PlayerNote(kind: note, turn: turnNote, later: laterNotes)
                .allowsHitTesting(false)
        }
        // In the narrow panel, a line taller where the name does not fit beside the note
        // (`PlayerBarLayout.growsForNote`).
        .frame(height: arrangement == .narrowPanel ? nil : height)
        // The note in the corner rises and falls with the line under the name.
        .animation(.easeInOut(duration: 0.25), value: hasSecondLine)
        // In from the edges as far as the board's widest row; the column beside a board and the
        // panels have their own margins.
        .padding(.horizontal, arrangement == .stacked ? 16 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: seat.name))
        .accessibilityIdentifier(A11y.Game.playerBar(seat.side))
    }

    /// The name, which ends in the flag (`Country.name`), and before it the CPU's chip, a little
    /// smaller than the name.
    /// The chip stands a little into the gap before the words, as the king's picture has room of its
    /// own at its sides, and close to the name: its trailing padding was 3 points more, which Sawyer
    /// found too far from the name (December 2026).
    private var name: some View {
        HStack(spacing: isNarrow ? 5 : 6) {
            if seat.isCPU {
                Image(systemName: "cpu")
                    .font(chipFont)
                    .foregroundStyle(Color.secondary)
                    .padding(.leading, isNarrow ? -5 : -4.5)
                    .padding(.trailing, isNarrow ? 4 : 5.5)
            }
            Text(verbatim: seat.name)
                .font(nameFont)
                .foregroundStyle(seat.isEmpty ? Color.secondary : Color.primary)
                .lineLimit(1)
        }
        // The name alone, not the chip, which would be read out as "Cpu Chip", and the side they play,
        // which the king beside it shows. Two people at one device are named by their sides already.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: seat.name))
        .accessibilityValue(Text(verbatim: seat.name == sideName ? "" : sideName))
        .accessibilityAddTraits(.isStaticText)
        // What UI tests know a joined opponent by; an empty seat is nobody's.
        .accessibilityIdentifier(seat.isOpponentElsewhere ? A11y.Online.opponent : "")
    }

    private var sideName: String { GameSeats.name(of: seat.side) }

    /// The CPU's chip's, a little smaller than the name.
    private var chipFont: Font {
        switch arrangement {
        case .column, .narrowPanel: .phone(.subheadline, weight: .semibold)
        case .stacked: .phone(.headline)
        case .panel: .phone(.title3, weight: .semibold)
        }
    }

    /// Under the name: the rating, then the pieces taken and the lead.
    private var underName: some View {
        HStack(spacing: 8) {
            if let rating = seat.rating {
                Text(verbatim: "(\(rating))")
                    .font(.phone(arrangement == .panel ? .body : .subheadline, design: .serif).monospacedDigit())
                    .foregroundStyle(Color.secondary)
                    .fixedSize()
                    .accessibilityLabel(Text("Elo: \(String(rating))"))
            }
            if hasTaken {
                TakenPieces(pieces: taken, lead: lead, variant: variant, size: arrangement == .panel ? 24 : 17)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: hasTaken)
    }
}

/// A seat's picture: its own king, standing on the page with no tile behind it (Sawyer, December
/// 2026), which also says which side it is. A player with a photo has that instead, in a hexagon
/// like the board's tiles, as the leaderboard and the profile draw one, and the king until the
/// photo has loaded.
struct SeatPortrait: View {
    let seat: GameSeat
    let variant: Variant
    /// The room it takes is a tile's, this wide; the king is as tall as that.
    let width: CGFloat
    /// It stands beside a line of words, as in a `PlayerBar`: the king is then put by its weight
    /// and not by its picture. Its cross is thin and stands over a heavy crown, so a king whose
    /// picture is level with the words looks lower than they are (Sawyer, December 2026).
    var isBesideWords = false

    @Environment(\.appTheme) private var theme

    /// How far under the middle of the king's picture the middle of its weight is, for each point
    /// of the picture's height: measured from the artwork, white's and black's alike.
    private static let kingsWeight: CGFloat = 0.067

    private var height: CGFloat { width * CGFloat(3).squareRoot() / 2 }

    var body: some View {
        Group {
            if let photo = seat.photo {
                PlayerPhotoView(photo: photo) { image in
                    image
                        .resizable()
                        .scaledToFill()
                        .frame(width: width, height: height)
                        .clipShape(FlatHexagon())
                        .overlay {
                            FlatHexagon()
                                .stroke(theme.accent, lineWidth: 1.5)
                                .padding(0.75)
                        }
                } placeholder: {
                    king
                }
            } else {
                king
            }
        }
        .frame(width: width, height: height)
        .opacity(seat.isEmpty ? 0.45 : 1)
        .accessibilityHidden(true)
    }

    private var king: some View {
        let piece = Piece(seat.side, .king)
        return PieceImage(piece: piece, variant: variant)
            .modifier(PieceOutline(width: 1.2))
            .offset(y: isBesideWords ? -height * Self.kingsWeight : 0)
    }
}
