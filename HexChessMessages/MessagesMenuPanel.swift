import HexChessUI
import SwiftUI

/// The king and "Hex Chess": small at the top left in the keyboard's place, large over the menu
/// at the window's full height. One view, so that it grows and moves from one to the other.
struct MessagesTitle: View {
    let isLarge: Bool

    /// How much smaller it is drawn in the keyboard's place.
    private static let smallScale: CGFloat = 0.64
    /// The king's height: in the keyboard's place, before it is drawn smaller, it is the taller,
    /// so that the king is large beside its name there (Sawyer, December 2026).
    private static let kingHeight: CGFloat = 46
    private static let smallKingHeight: CGFloat = 64
    /// How tall it is as drawn in the keyboard's place: the king's height.
    static let smallHeight = smallKingHeight * smallScale

    var body: some View {
        HStack(spacing: 8) {
            Image("white_king_logo")
                .resizable()
                .scaledToFit()
                .frame(height: isLarge ? Self.kingHeight : Self.smallKingHeight)
                .accessibilityHidden(true)
            Text("Hex Chess")
                .font(.system(size: 36, weight: .semibold, design: .serif))
                .lineLimit(1)
                .fixedSize()
        }
        .scaleEffect(isLarge ? 1 : Self.smallScale, anchor: isLarge ? .top : .topLeading)
        .accessibilityAddTraits(.isHeader)
    }
}

/// After a move is sent: "Waiting for opponent" and its dots, typed one after another. Over the
/// menu's button at the window's full height; in the keyboard's place it is in the middle of the
/// window, over the board and the menu both (`MessagesLayout.waitingLine`).
struct MessagesWaitingLine: View {
    /// Two at full height, where a long language's words may need them.
    var lineLimit = 1

    var body: some View {
        WaitingWords(lineLimit: lineLimit)
            .font(.system(.title3, design: .serif).weight(.medium))
            .foregroundStyle(Color.secondary)
            .minimumScaleFactor(0.7)
            // The room is the keyboard's: the largest text sizes are held to what fits it.
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// The iMessage app's menu: one large button, the thing to do next, and a line or two with it.
/// Start Game and the wins when no game is on the table; with one, whose move it is over the way
/// to its board. Beside the board in the keyboard's place, under the name at full height.
///
/// Only what can be pressed is drawn as a button. Whose move it is is said in words beside a dot,
/// with the move just made under them: on a filled shape over View Board it was taken for a
/// second button (Sawyer, December 2026).
struct MessagesMenuPanel: View {
    let menu: MessagesMenu
    let wins: Int
    /// The last move of the game on the table, in words.
    let lastMove: String?
    /// At the window's full height.
    let isLarge: Bool
    /// Start Game, New Game and Rematch.
    let start: () -> Void
    /// The board, at the window's full height.
    let open: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(spacing: isLarge ? 14 : 9) {
            switch menu {
            case .start:
                button("Start Game!", A11y.Messages.start, action: start)
                winsLine
            case .invitationWaits:
                button("Start Game!", A11y.Messages.start, action: start)
                hint
            case .yourTurn:
                status(Text("Your turn"), dot: theme.accent, words: .primary)
                board
            case .check:
                status(Text("Check!"), dot: .red, words: .red)
                board
            case .waiting:
                // In the keyboard's place the line is the window's, not this column's.
                if isLarge {
                    MessagesWaitingLine(lineLimit: 2)
                        .padding(.bottom, 3)
                }
                board
            case .over(let result):
                line(Text(verbatim: result), color: .primary)
                button("Rematch", A11y.GameOver.rematch, action: start)
                small("View Board", A11y.GameOver.viewBoard, action: open)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: menu)
        // The room is the keyboard's: the largest text sizes are held to what fits it.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// A game going on: the way to its board, and under it the way to another game.
    @ViewBuilder
    private var board: some View {
        button("View Board", A11y.Messages.openBoard, action: open)
        small("New Game", A11y.Messages.start, action: start)
    }

    private func button(_ title: LocalizedStringKey, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            MessagesButtonLabel(title, size: isLarge ? .large : .regular)
        }
        .buttonStyle(MessagesButtonPress())
        // Stands off the page on a soft shadow, as the app's menu buttons do.
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.3 : 0.14), radius: 8, y: 3)
        .accessibilityIdentifier(identifier)
    }

    /// A second thing to do, in words alone: there is one button to a menu. Not much smaller than
    /// the button's own words, as the wins are not (Sawyer, December 2026).
    private func small(_ title: LocalizedStringKey, _ identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(theme.words(in: colorScheme))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .contentShape(.rect)
        }
        .buttonStyle(MessagesButtonPress())
        .accessibilityIdentifier(identifier)
    }

    /// What the game on the table says of the person here: a dot and words, and under them the
    /// move the other person just made.
    private func status(_ words: Text, dot: Color, words color: Color) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 7) {
                Circle()
                    .fill(dot)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                words
                    .font(.system(isLarge ? .title3 : .body, design: .serif).weight(.semibold))
                    .foregroundStyle(color)
            }
            if let lastMove {
                Text(verbatim: lastMove)
                    .font(.system(isLarge ? .body : .subheadline, design: .serif))
                    .foregroundStyle(Color.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.bottom, 3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11y.Game.status)
    }

    private var winsLine: some View {
        HStack(spacing: 5) {
            Image(systemName: "trophy.fill")
                .foregroundStyle(theme.accent)
                .accessibilityHidden(true)
            Text("Total Wins: \(wins)")
                .foregroundStyle(Color.secondary)
        }
        // Larger than the menu's other lines, and not much smaller than the button's own words:
        // at theirs it was small under the button (Sawyer, December 2026).
        .font(.system(.title3, design: .serif))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11y.Messages.wins)
    }

    /// After Start Game: the invitation is in the message field, over this, and is the person's
    /// to send.
    private var hint: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.up.circle.fill")
                .accessibilityHidden(true)
            Text("Send the invitation")
        }
        .font(.system(isLarge ? .body : .subheadline, design: .serif).weight(.semibold))
        .foregroundStyle(theme.words(in: colorScheme))
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.7)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11y.Messages.hint)
    }

    private func line(_ words: Text, color: Color) -> some View {
        words
            .font(.system(isLarge ? .body : .subheadline, design: .serif).weight(.medium))
            .foregroundStyle(color)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.7)
    }
}
