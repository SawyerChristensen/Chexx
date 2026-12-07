import HexChessUI
import SwiftUI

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
/// second button (Sawyer, December 2026). In the keyboard's place those words stand in the middle
/// of the window, as the waiting line does, not over the button (Sawyer, December 2026).
struct MessagesMenuPanel: View {
    let menu: MessagesMenu
    let wins: Int
    /// The last move of the game on the table, in words.
    let lastMove: String?
    /// At the window's full height.
    let isLarge: Bool
    /// In the keyboard's place: how far the window's middle is from this column's, toward its
    /// leading edge, and how wide a line there may be.
    var toWindowMiddle: CGFloat = 0
    var windowLineWidth: CGFloat = 0
    /// Start Game, New Game and Rematch.
    let start: () -> Void
    /// The board, at the window's full height.
    let open: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    /// In the keyboard's place, how much higher than its place in the column whose move it is
    /// stands, and how much further under a button a second thing to do, or the wins, is: all
    /// were close to the button (Sawyer, December 2026). `MessagesLayout.smallMenuPair` counts the
    /// second.
    static let compactStatusRaise: CGFloat = 10
    static let compactSecondGap: CGFloat = 7
    /// At full height, the more room between Start Game and the wins under it: 10 and 30 were not
    /// enough (Sawyer, December 2026). Start Game stays where it is: the menu stands at the top of
    /// a frame of its own height (`MessagesLayout.largeMenuHeight`), which has room for it.
    static let largeSecondGap: CGFloat = 46

    var body: some View {
        VStack(spacing: isLarge ? 14 : 9) {
            switch menu {
            case .start:
                button("Start Game!", A11y.Messages.start, action: start)
                winsLine
                    .padding(.top, isLarge ? Self.largeSecondGap : Self.compactSecondGap)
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
        .padding(.top, isLarge ? 0 : Self.compactSecondGap)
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
        .modifier(InWindowMiddle(shift: isLarge ? nil : max(0, toWindowMiddle), width: windowLineWidth))
        .offset(y: isLarge ? 0 : -Self.compactStatusRaise)
        // The board under it is the way to the game.
        .allowsHitTesting(false)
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

/// A line of the menu moved from the middle of its column to the middle of the window, a `shift`
/// toward the column's leading edge. Aligned in a wider frame rather than offset, so that it goes
/// the right way in a right-to-left language too, where the column is on the window's other side.
private struct InWindowMiddle: ViewModifier {
    let shift: CGFloat?
    let width: CGFloat

    func body(content: Content) -> some View {
        if let shift {
            content
                .frame(width: width)
                .frame(width: width + 2 * shift, alignment: .leading)
        } else {
            content
        }
    }
}
