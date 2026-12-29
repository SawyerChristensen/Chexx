import HexChessCore
import HexChessFormats
import HexChessUI
import SwiftUI

/// A past game in the list: the king of the side the player had, whom it was against, how and when
/// it was played, and how it came out for them. The whole row opens the game.
struct GameHistoryRow: View {
    let record: GameRecord
    let open: () -> Void

    @ScaledMetric(relativeTo: .body) private var kingHeight: CGFloat = 36

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                kings
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: record.opponentName)
                        .font(.phone(.body, design: .serif, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    details
                        .font(.phone(.footnote))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                result
                Image(systemName: "chevron.forward")
                    .font(.phone(.caption2, weight: .bold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(.rect)
        }
        .buttonStyle(CardRowPress())
        // The side they had, which the king shows.
        .accessibilityValue(Text(verbatim: record.side.map(GameSeats.name(of:)) ?? ""))
    }

    /// The king of the player's side; where they played both, White's over Black's.
    private var kings: some View {
        ZStack {
            if let side = record.side {
                king(side)
            } else {
                king(.black).offset(x: kingHeight * 0.2)
                king(.white).offset(x: -kingHeight * 0.2)
            }
        }
        .frame(width: kingHeight * 1.2, height: kingHeight)
        .accessibilityHidden(true)
    }

    private func king(_ side: Side) -> some View {
        PieceImage(piece: Piece(side, .king), variant: Variant.withID(record.variant) ?? .glinski)
            .modifier(PieceOutline(width: 1))
    }

    /// "Random Match · Today", or the day alone. On a small phone, in a language with long words for
    /// it, the day is on a line of its own.
    @ViewBuilder
    private var details: some View {
        if let kind = record.kind {
            ViewThatFits(in: .horizontal) {
                Text(verbatim: "\(kind) · \(record.day)")
                    .lineLimit(1)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: kind)
                    Text(verbatim: record.day)
                }
            }
        } else {
            Text(verbatim: record.day)
        }
    }

    private var result: some View {
        Group {
            switch record.result {
            case .won: Text("Won").foregroundStyle(.primary)
            case .lost: Text("Lost").foregroundStyle(.secondary)
            case .drawn: Text("Draw").foregroundStyle(.secondary)
            case .unfinished: Text("Unfinished").foregroundStyle(.secondary)
            case .score(let score, let words):
                Text(verbatim: score).foregroundStyle(.secondary).accessibilityLabel(Text(verbatim: words))
            }
        }
        .font(.phone(.subheadline, design: .serif, weight: record.result == .won ? .bold : .regular))
        .lineLimit(1)
        .fixedSize()
    }
}
