import HexChessCore
import HexChessUI
import SwiftUI

/// The card over the board when a game ends, as chess.com has it: who won and how, the two players
/// (their kings, or their photos) either side of the score, online what the game did to the player's rating, and what to do next
/// on the menu's own buttons. A tap outside it puts it away, as View Board does.
struct GameOverCard: View {
    /// For example "White wins by Checkmate!".
    let result: String
    let seats: GameSeats
    let variant: Variant
    /// Nil for a draw.
    let winner: Side?
    /// Online, what the game did to the player's rating; empty until the server has said, and
    /// where no rating is at stake.
    let rating: String
    /// Starts the game again with the same players. Nil online and nearby, which have no rematch
    /// and offer the way out of the game instead.
    let rematch: (() -> Void)?
    /// Out of the game, back to the menu.
    let leave: () -> Void
    let close: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture(perform: close)
                .accessibilityHidden(true)
            card
                .padding(.horizontal, 28)
        }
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
            }
            score
            if !rating.isEmpty {
                Text(verbatim: rating)
                    .font(.system(.subheadline, design: .serif))
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.center)
            }
            buttons
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: 360)
        .background(MenuBackground.color(colorScheme), in: .rect(cornerRadius: 26, style: .continuous))
        // No compositing group, on purpose: the shadow falls from the card and from everything on
        // it, the buttons most of all. Sawyer likes that (December 2026), and the Play pages'
        // buttons have a lighter one of their own (`LogoAndButtons`).
        .shadow(color: .black.opacity(0.25), radius: 24, y: 8)
    }

    /// The two players, White at the left, either side of the score.
    private var score: some View {
        HStack(alignment: .top, spacing: 8) {
            player(seats.white)
            Text(verbatim: scoreText)
                .font(.system(.title, design: .serif).weight(.bold).monospacedDigit())
                .fixedSize()
                .frame(height: 56 * CGFloat(3).squareRoot() / 2)
                .accessibilityLabel(Text(verbatim: scoreText))
            player(seats.black)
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

    private func player(_ seat: GameSeat) -> some View {
        VStack(spacing: 6) {
            SeatPortrait(seat: seat, variant: variant, width: 56)
                .overlay(alignment: .top) {
                    if seat.side == winner {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(theme.accent)
                            .offset(y: -17)
                            .accessibilityHidden(true)
                    }
                }
            Text(verbatim: seat.name)
                .font(.system(.footnote, design: .serif).weight(.semibold))
                .foregroundStyle(seat.side == winner ? Color.primary : Color.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    /// One filled button, the thing to do next, over an outlined one.
    private var buttons: some View {
        VStack(spacing: 10) {
            if let rematch {
                button("Rematch", .filled, A11y.GameOver.rematch) {
                    rematch()
                    close()
                }
                button("View Board", .outlined, A11y.GameOver.viewBoard, action: close)
            } else {
                button("View Board", .filled, A11y.GameOver.viewBoard, action: close)
                button("Main Menu", .outlined, A11y.GameOver.mainMenu, action: leave)
            }
        }
        // The menu's buttons, a little smaller than on a page of their own.
        .environment(\.menuScale, 0.8)
        .padding(.top, 4)
    }

    private func button(
        _ title: LocalizedStringKey, _ style: MenuButtonLabel.Style, _ identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            MenuButtonLabel(title, size: .regular, style: style)
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(identifier)
    }
}

extension Outcome {
    /// For example "White wins by Checkmate!", by the scoring of `variant`; with `seats`, the
    /// winner by name, "Sam wins by Checkmate!".
    func resultText(in variant: Variant, naming seats: GameSeats? = nil) -> String {
        let method = NSLocalizedString(methodName, comment: "Winning method (Checkmate, etc.)")
        guard let winner = variant.winner(of: self) else {
            // A draw has no winner, so it has a line of its own.
            return String(
                format: NSLocalizedString("Draw by %@!", comment: "Game over message: Draw by {Method}!"), method)
        }
        return String(
            format: NSLocalizedString("%@ wins by %@!", comment: "Game over message: {Winner Color} wins by {Method}!"),
            seats?[winner].name ?? GameSeats.name(of: winner), method)
    }
}
