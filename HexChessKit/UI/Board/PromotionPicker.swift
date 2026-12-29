import HexChessCore
import SwiftUI

/// Asks what a pawn becomes. Covers the board until answered; touching outside takes the move back.
///
/// A card as the game-over card is (Sawyer, December 2026): raised off the page, white, or in dark
/// mode the grey iOS raises a sheet in; "Pawn Promotion!" small over the question; and the pieces
/// themselves to choose from, bare, with the white outline every piece has on the dark background
/// (`PieceOutline`). They stood on hexagons of the accent, which looked like buttons, not pieces.
struct PromotionPicker: View {
    let moves: [Move]
    let side: Side
    let variant: Variant
    let choose: (Move) -> Void
    let cancel: () -> Void

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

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
        VStack(spacing: 6) {
            Text(packageString("Pawn Promotion!"))
                .font(.phone(.subheadline, design: .serif, weight: .semibold))
                .textCase(.uppercase)
                .kerning(1.2)
                .foregroundStyle(theme.words(in: colorScheme))
            Text(packageString("Choose a piece to promote to:"))
                .font(.phone(.title3, design: .serif, weight: .semibold))
                .foregroundStyle(Color.primary)
                .accessibilityAddTraits(.isHeader)
                .takesVoiceOverFocus()
            HStack(spacing: 6) {
                ForEach(moves, id: \.self) { move in
                    button(for: move)
                }
            }
            .padding(.top, 10)
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 20)
        .padding(.top, 22)
        .padding(.bottom, 16)
        // The shadow from the card alone: the pieces on it cast none.
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(raised)
                .shadow(color: .black.opacity(0.14), radius: 24, y: 8)
        }
        .padding(8)
    }

    /// White, or in dark mode the dark grey iOS raises a sheet in (#1C1C1E), off the page's black;
    /// on a Mac its page's own colour, as the game-over card has it.
    private var raised: Color {
        guard colorScheme == .dark else { return .white }
        #if canImport(UIKit)
        return Color(uiColor: .systemGray6)
        #else
        return Color(nsColor: .controlBackgroundColor)
        #endif
    }

    @ViewBuilder private func button(for move: Move) -> some View {
        if let id = move.promotion, let kind = variant.kind(withID: id) {
            Button { choose(move) } label: {
                PieceImage(piece: Piece(side, id), variant: variant)
                    .modifier(PieceOutline(width: 1.2))
                    .frame(maxWidth: 56, maxHeight: 56)
                    .padding(8)
                    .contentShape(.rect)
            }
            .buttonStyle(PromotionChoiceStyle(track: theme.accent.opacity(colorScheme == .dark ? 0.18 : 0.13)))
            .accessibilityLabel(kind.localizedName)
            .accessibilityIdentifier(A11y.Board.promotion(kind.name))
        }
    }
}

/// A piece to promote to: while pressed, it sinks a little onto a pale tile of the accent.
private struct PromotionChoiceStyle: ButtonStyle {
    let track: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(track)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
