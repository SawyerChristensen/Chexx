import HexChessCore
import HexChessUI
import SwiftUI

/// The card over the board when a game ends, as chess.com has it: who won and how, the two players
/// (their kings, or their photos) either side of the score, online what the game did to the
/// player's rating, and what to do next on the menu's own buttons: Rematch, where the same players
/// can start again, New Game, back to the menu page the game came from, and View Board, which
/// puts the card away to step back through the game. At its top corner, Share: the game's link
/// (`GameShare`), which a message shows as a picture of the finished board. A tap outside the
/// card puts it away, as View Board does, and the checkered flag under the board brings it back
/// (`GameControls`).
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
    /// What Share sends: the game's link. Nil for a game no link carries, which has no Share.
    let share: GameShare?
    /// Starts the game again with the same players. Nil online and nearby, which have no rematch.
    let rematch: (() -> Void)?
    /// Out of the game, back to the menu page it was started from, to start another.
    let newGame: () -> Void
    let close: () -> Void

    /// Where the share sheet opens from: the arrow at the card's corner.
    @State private var shareAnchor = ShareAnchor()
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
        // Over the board, which VoiceOver leaves alone until the card is put away.
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, close)
    }

    private var card: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Text("Game Over!")
                    .font(.phone(.subheadline, design: .serif, weight: .semibold))
                    .textCase(.uppercase)
                    .kerning(1.2)
                    .foregroundStyle(theme.words(in: colorScheme))
                Text(verbatim: result)
                    .font(.phone(.title2, design: .serif, weight: .semibold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(A11y.GameOver.result)
                    .takesVoiceOverFocus()
            }
            score
            if !rating.isEmpty {
                Text(verbatim: rating)
                    .font(.phone(.subheadline, design: .serif))
                    .foregroundStyle(Color.secondary)
                    .multilineTextAlignment(.center)
            }
            buttons
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: 360)
        .background(MenuBackground.raised(colorScheme), in: .rect(cornerRadius: 26, style: .continuous))
        .overlay(alignment: .topTrailing) {
            if let share { shareButton(share) }
        }
        // No compositing group, on purpose: the shadow falls from the card and from everything on
        // it, the buttons most of all. Sawyer likes that (December 2026), and the Play pages'
        // buttons have a lighter one of their own (`LogoAndButtons`). As wide as it was, but
        // fainter: at 0.25 it was too dark (Sawyer, December 2026).
        .shadow(color: .black.opacity(0.14), radius: 24, y: 8)
    }

    /// The two players, White at the left, either side of the score.
    private var score: some View {
        HStack(alignment: .top, spacing: 8) {
            player(seats.white)
            Text(verbatim: scoreText)
                .font(.phone(.title, design: .serif, weight: .bold).monospacedDigit())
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

    /// The players' names under their pictures, a headline's size (Sawyer, December 2026: at a
    /// footnote's, after their flags, they were minuscule). On a phone one line, shrunk before it
    /// is cut short; on the Mac over two lines where one is too short, rather than shrunk.
    private static let nameFont = Font.phone(.headline, design: .serif, weight: .semibold)
    #if os(macOS)
    private static let nameLines = 2
    #else
    private static let nameLines = 1
    #endif

    /// The name alone under the picture, and the flag that ends it (`Country.name`) on the
    /// picture's lower corner, as a badge, rather than taking the name's room (Sawyer, December
    /// 2026).
    private func player(_ seat: GameSeat) -> some View {
        let (name, flag) = Country.split(seat.name)
        return VStack(spacing: 6) {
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
                .overlay(alignment: .bottomTrailing) {
                    if let flag {
                        // Off the hexagon's corner, over its slanted edge, on a photo; further in
                        // on a king, whose foot fills the corner, so that it overlaps the king
                        // a little more than it hangs off him (Sawyer, December 2026). Low on the
                        // corner, toward the name, but moved, not laid out: the name stays put.
                        Text(verbatim: flag)
                            .font(.system(size: 20))
                            .offset(x: seat.photo == nil ? -1 : 5, y: seat.photo == nil ? 6 : 8)
                            .accessibilityHidden(true)
                    }
                }
            Text(verbatim: name)
                .font(Self.nameFont)
                .foregroundStyle(seat.side == winner ? Color.primary : Color.secondary)
                .lineLimit(Self.nameLines)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.7)
                // Shrunk only for its width: the card over a short board is offered little more
                // than its own height, and the name took the shortfall, every name at its
                // smallest, a short one too.
                .fixedSize(horizontal: false, vertical: true)
                // A little wider than its column, under the score, which has nothing under it,
                // and toward the card's edge: room the column does not count, so the two names
                // never push the score or the pictures about.
                .padding(.horizontal, -12)
                // VoiceOver hears the flag with the name, as the bars say it.
                .accessibilityLabel(Text(verbatim: seat.name))
        }
        .frame(maxWidth: .infinity)
    }

    /// At the card's top corner, level with "Game Over!", as chess.com has it: the game's link, to
    /// the system's share sheet (`GameShare`). The symbol is the system's own for sharing, which
    /// VoiceOver names in the player's language.
    private func shareButton(_ share: GameShare) -> some View {
        Button {
            shareAnchor.open(share)
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .background { ShareAnchor.Marker(anchor: shareAnchor).accessibilityHidden(true) }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .padding(.top, 12)
        .padding(.trailing, 8)
        .accessibilityIdentifier(A11y.GameOver.share)
    }

    /// One filled button, the thing to do next, over the rest, outlined: a pair, as a Play page
    /// has under its featured button, or where there is no rematch New Game alone.
    private var buttons: some View {
        VStack(spacing: 10) {
            if let rematch {
                button("Rematch", .filled, A11y.GameOver.rematch) {
                    rematch()
                    close()
                }
                MenuPair {
                    button("New Game", .outlined, A11y.GameOver.newGame, action: newGame)
                    button("View Board", .outlined, A11y.GameOver.viewBoard, action: close)
                }
            } else {
                button("View Board", .filled, A11y.GameOver.viewBoard, action: close)
                button("New Game", .outlined, A11y.GameOver.newGame, action: newGame)
            }
        }
        // The menu's buttons, a little smaller than on a page of their own, and on the card's grey.
        .environment(\.menuScale, 0.8)
        .environment(\.menuIsRaised, true)
        .padding(.top, 4)
    }

    private func button(
        _ title: LocalizedStringKey, _ style: MenuButtonLabel.Style, _ identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            // The filled one's words a size larger, as a Play page's featured button has them
            // over its pair (Sawyer, December 2026).
            MenuButtonLabel(title, size: style == .filled ? .large : .regular, style: style)
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(identifier)
    }
}

extension Outcome {
    /// For example "White wins by Checkmate!", by the scoring of `variant`; with `seats`, the
    /// winner by name without their flag, "Sam wins by Checkmate!", since the card under it
    /// shows the flag on their picture (Sawyer, December 2026).
    func resultText(in variant: Variant, naming seats: GameSeats? = nil) -> String {
        let method = NSLocalizedString(methodName, comment: "Winning method (Checkmate, etc.)")
        guard let winner = variant.winner(of: self) else {
            // A draw has no winner, so it has a line of its own.
            return String(
                format: NSLocalizedString("Draw by %@!", comment: "Game over message: Draw by {Method}!"), method)
        }
        return String(
            format: NSLocalizedString("%@ wins by %@!", comment: "Game over message: {Winner Color} wins by {Method}!"),
            seats.map { Country.split($0[winner].name).name } ?? GameSeats.name(of: winner), method)
    }
}
