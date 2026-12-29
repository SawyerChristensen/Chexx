import HexChessCore
import HexChessUI
import SwiftUI

/// The card over the board when a game in Messages ends, as the app has it: who won and how, the
/// two players either side of the score, and what to do next on the menu's own buttons. A tap
/// outside it puts it away, as View Board does.
struct MessagesGameOverCard: View {
    /// For example "White wins by Checkmate!".
    let result: String
    let variant: Variant
    /// Nil for a draw.
    let winner: Side?
    /// The side played on this device.
    let side: Side
    let window: TableWindow
    /// An invitation to another game, for the person to send.
    let rematch: () -> Void
    let close: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            CardPlace(window: window, margin: 28) {
                card
                    .padding(.horizontal, 28)
            }
        }
        // Over the board, which VoiceOver leaves alone until the card is put away.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var card: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Game Over!")
                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                    .textCase(.uppercase)
                    .kerning(1.2)
                    .foregroundStyle(theme.words(in: colorScheme))
                Text(verbatim: result)
                    .font(.system(.title2, design: .serif).weight(.semibold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(A11y.GameOver.result)
                    .takesVoiceOverFocus()
            }
            score
            buttons
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: 360)
        .background(MessagesPage.raised(colorScheme), in: .rect(cornerRadius: 26, style: .continuous))
        // As the app's card's (`GameOverCard`): fainter than it was, as wide (Sawyer, December
        // 2026).
        .shadow(color: .black.opacity(0.14), radius: 24, y: 8)
    }

    /// The two players, White at the left, either side of the score.
    private var score: some View {
        HStack(alignment: .top, spacing: 8) {
            player(.white)
            Text(verbatim: scoreText)
                .font(.system(.title, design: .serif).weight(.bold).monospacedDigit())
                .fixedSize()
                .frame(height: 56 * CGFloat(3).squareRoot() / 2)
            player(.black)
        }
        // "1 – 0" is White's then Black's in every language, so the players keep their sides.
        .neverMirrored()
        // Room for the winner's crown, which stands over the row, clear of the headline.
        .padding(.top, 14)
    }

    private var scoreText: String {
        switch winner {
        case .white: "1 – 0"
        case .black: "0 – 1"
        case nil: "½ – ½"
        }
    }

    private func player(_ seat: Side) -> some View {
        VStack(spacing: 6) {
            PieceImage(piece: Piece(seat, .king), variant: variant)
                .modifier(PieceOutline(width: 1.2))
                .frame(width: 56, height: 56 * CGFloat(3).squareRoot() / 2)
                .overlay(alignment: .top) {
                    if seat == winner {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(theme.accent)
                            .offset(y: -17)
                    }
                }
                .accessibilityHidden(true)
            Text(seat == side ? "You" : "Opponent")
                .font(.system(.footnote, design: .serif).weight(.semibold))
                .foregroundStyle(seat == winner ? Color.primary : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    /// One filled button, the thing to do next, over an outlined one.
    private var buttons: some View {
        VStack(spacing: 10) {
            Button {
                close()
                rematch()
            } label: {
                MessagesButtonLabel("Rematch")
            }
            .accessibilityIdentifier(A11y.GameOver.rematch)
            Button(action: close) {
                MessagesButtonLabel("View Board", style: .outlined)
            }
            .accessibilityIdentifier(A11y.GameOver.viewBoard)
        }
        .buttonStyle(MessagesButtonPress())
        .environment(\.messagesIsRaised, true)
        .padding(.top, 4)
    }
}
