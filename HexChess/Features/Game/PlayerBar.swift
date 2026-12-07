import HexChessCore
import HexChessUI
import SwiftUI

/// One player of a game, in a bar against the board, as chess.com has them: the opponent's over
/// it and the player's under it. Their king or their photo, their name with their flag and
/// rating, under the name the pieces they have taken and how far ahead they are, and at the right,
/// where chess.com has the clock, what the game says of them (`PlayerNote`): that it is their
/// turn, that they are thinking, that they are in check, and at the end their score. The picture
/// and the name are large: who you are playing matters (Sawyer, December 2026). In the column
/// beside a board, which is narrow, they are a size smaller: at the larger a CPU's name had to
/// shrink to make room for "Thinking..." and grow back after it, at every move.
struct PlayerBar: View {
    let seat: GameSeat
    let variant: Variant
    /// The pieces this side has taken, the least valuable first.
    let taken: [Piece]
    /// By how much this side is ahead on the board, if it is.
    let lead: Int?
    let note: PlayerNote.Kind

    @Environment(\.boardPageArrangement) private var arrangement

    static let height: CGFloat = 52

    /// The picture's width. The buttons at the left of the row under the player's bar are as wide
    /// (`GameControls`), so that the picture stands right over the first of them.
    static func portraitWidth(in arrangement: BoardPageArrangement) -> CGFloat {
        arrangement == .column ? 48 : 56
    }

    /// There is something to show under the name.
    private var hasTaken: Bool { !taken.isEmpty || lead != nil }

    /// In the column beside a board.
    private var isNarrow: Bool { arrangement == .column }

    /// The name's.
    private var nameFont: Font {
        isNarrow ? .system(.headline, design: .serif) : .system(.title3, design: .serif).weight(.semibold)
    }

    var body: some View {
        HStack(spacing: 10) {
            SeatPortrait(
                seat: seat, variant: variant, width: Self.portraitWidth(in: arrangement), isBesideWords: true)
            VStack(alignment: .leading, spacing: 2) {
                name
                if hasTaken {
                    TakenPieces(pieces: taken, lead: lead, variant: variant)
                        .transition(.opacity)
                }
            }
            // The name is level with the picture until something is taken, then makes room.
            .animation(.easeInOut(duration: 0.25), value: hasTaken)
            Spacer(minLength: 6)
            PlayerNote(kind: note)
                .layoutPriority(1)
        }
        .frame(height: Self.height)
        // In from the edges as far as the board's widest row; the column beside a board has its
        // own margins.
        .padding(.horizontal, isNarrow ? 0 : 16)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: seat.name))
        .accessibilityIdentifier(A11y.Game.playerBar(seat.side))
    }

    /// The name, before it the CPU's chip, a little smaller than the name, and after it the flag
    /// and the rating. The chip is half way between the king and the name as they are seen: the
    /// king's picture has room of its own at its sides, so the chip stands a little into the gap
    /// before the words and further from the name.
    private var name: some View {
        HStack(spacing: isNarrow ? 5 : 6) {
            if seat.isCPU {
                Image(systemName: "cpu")
                    .font(isNarrow ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(Color.secondary)
                    .padding(.leading, isNarrow ? -5 : -4.5)
                    .padding(.trailing, isNarrow ? 7 : 8.5)
                    .accessibilityHidden(true)
            }
            Text(verbatim: seat.name)
                .font(nameFont)
                .foregroundStyle(seat.isEmpty ? Color.secondary : Color.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // What UI tests know a joined opponent by; an empty seat is nobody's.
                .accessibilityIdentifier(seat.isOpponentElsewhere ? A11y.Online.opponent : "")
            if let flag = Country.flagEmoji(forCode: seat.country) {
                Text(verbatim: flag)
                    .font(.subheadline)
                    .fixedSize()
                    .accessibilityHidden(true)
            }
            if let rating = seat.rating {
                Text(verbatim: "(\(rating))")
                    .font(.system(.subheadline, design: .serif).monospacedDigit())
                    .foregroundStyle(Color.secondary)
                    .fixedSize()
            }
        }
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

/// The pieces a side has taken, small, the pieces of a kind overlapping as chess.com's do, and
/// after them how far ahead the side is: "+3".
struct TakenPieces: View {
    let pieces: [Piece]
    let lead: Int?
    let variant: Variant

    var body: some View {
        // Smaller where a long game's takings would not fit beside the name.
        ViewThatFits(in: .horizontal) {
            row(size: 17)
            row(size: 13)
        }
        .frame(height: 17, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
        .accessibilityHidden(pieces.isEmpty && lead == nil)
    }

    private func row(size: CGFloat) -> some View {
        HStack(spacing: 4) {
            HStack(spacing: 2) {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    HStack(spacing: -size * 0.52) {
                        ForEach(0..<group.count, id: \.self) { _ in
                            PieceImage(piece: group.piece, variant: variant)
                                .frame(width: size, height: size)
                                .modifier(PieceOutline(width: 0.6))
                        }
                    }
                }
            }
            if let lead {
                Text(verbatim: "+\(lead)")
                    .font(.system(size: size * 0.76, weight: .semibold, design: .serif).monospacedDigit())
                    .foregroundStyle(Color.secondary)
            }
        }
        .fixedSize()
    }

    /// The pieces of a kind together, in the order given.
    private var groups: [(piece: Piece, count: Int)] {
        var groups: [(piece: Piece, count: Int)] = []
        for piece in pieces {
            if let last = groups.last, last.piece == piece {
                groups[groups.count - 1].count += 1
            } else {
                groups.append((piece, 1))
            }
        }
        return groups
    }

    /// For VoiceOver: "Pawn, Pawn, Knight, +2".
    private var spoken: String {
        let names = pieces.compactMap { variant.kind(withID: $0.kind)?.localizedName }
        return (names + (lead.map { ["+\($0)"] } ?? [])).joined(separator: ", ")
    }
}
