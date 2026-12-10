import HexChessCore
import SwiftUI

/// Asks what a pawn becomes. Covers the board until answered; touching outside takes the move back.
struct PromotionPicker: View {
    let moves: [Move]
    let side: Side
    let variant: Variant
    let choose: (Move) -> Void
    let cancel: () -> Void

    @Environment(\.appTheme) private var theme

    var body: some View {
        ZStack {
            Color.clear
                .contentShape(.rect)
                .onTapGesture(perform: cancel)
                .accessibilityHidden(true)
            panel
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, cancel)
    }

    private var panel: some View {
        VStack(spacing: 12) {
            Text(packageString("Pawn Promotion!"))
                .font(.phone(.title, design: .serif, weight: .semibold))
            Text(packageString("Choose a piece to promote to:"))
                .font(.phone(.callout, design: .serif, weight: .light))
            HStack(spacing: 10) {
                ForEach(moves, id: \.self) { move in
                    button(for: move)
                }
            }
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .padding(20)
        // Whatever colour the screen behind uses for its text.
        .foregroundStyle(Color.primary)
        .background {
            RoundedRectangle(cornerRadius: 16).fill(.background).shadow(color: .black.opacity(0.32), radius: 8)
        }
        .padding(8)
    }

    @ViewBuilder private func button(for move: Move) -> some View {
        if let id = move.promotion, let kind = variant.kind(withID: id) {
            Button { choose(move) } label: {
                PieceImage(piece: Piece(side, id), variant: variant)
                    .padding(9)
                    .frame(maxWidth: 64)
                    .aspectRatio(2 / CGFloat(3).squareRoot(), contentMode: .fit)
                    .background(theme.accent, in: Hexagon())
                    .contentShape(Hexagon())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(kind.localizedName)
            .accessibilityIdentifier(A11y.Board.promotion(kind.name))
        }
    }
}
