import HexChessCore
import SwiftUI

/// The pieces a side has taken, small, the pieces of a kind overlapping as chess.com's do, and
/// after them how far ahead the side is: "+3".
public struct TakenPieces: View {
    let pieces: [Piece]
    let lead: Int?
    let variant: Variant
    let size: CGFloat

    /// - Parameters:
    ///   - pieces: What the side has taken, the least valuable first (`GameMaterial.taken(by:)`).
    ///   - lead: By how much the side is ahead on the board, if it is.
    ///   - size: A piece's height, and the row's: larger beside the larger name of a Mac's panel.
    public init(pieces: [Piece], lead: Int?, variant: Variant, size: CGFloat = 17) {
        self.pieces = pieces
        self.lead = lead
        self.variant = variant
        self.size = size
    }

    public var body: some View {
        // Smaller where a long game's takings would not fit beside the name.
        ViewThatFits(in: .horizontal) {
            row(size: size)
            row(size: size * 13 / 17)
        }
        .frame(height: size, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(packageString("Captured")): \(spoken)"))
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
                                .modifier(PieceOutline(width: 0.6 * size / 17))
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

    /// For VoiceOver, after "Captured": "Pawn, Pawn, Knight, +2".
    private var spoken: String {
        let names = pieces.compactMap { variant.kind(withID: $0.kind)?.localizedName }
        return (names + (lead.map { ["+\($0)"] } ?? [])).joined(separator: ", ")
    }
}
