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
/// Only what can be pressed is drawn as a button: the one thing to do filled, a second one under
/// it outlined. Whose move it is is said in words beside a dot,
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
    /// In the keyboard's place: how much higher than its place in the column whose move it is
    /// stands (`MessagesLayout.statusRaise`).
    var statusRaise: CGFloat = compactStatusRaise
    /// Start Game, New Game and Rematch.
    let start: () -> Void
    /// The board, at the window's full height.
    let open: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    /// In the keyboard's place, how much higher than its place in the column whose move it is
    /// stands, at the least, and how much further under a button a second thing to do, or the
    /// wins, is: all were close to the button (Sawyer, December 2026).
    /// `MessagesLayout.smallMenuPair` counts the second.
    static let compactStatusRaise: CGFloat = 10
    /// In the keyboard's place, how much higher than their places in the column View Board and New
    /// Game stand under whose move it is, which is then as far from View Board as from the name
    /// over it, 21 points as drawn (Sawyer, December 2026: it was nearer the name).
    static let compactButtonsRaise: CGFloat = 3.5
    /// How much higher the words stand with no move made yet to say under them, to be half way
    /// between the two then too: the column is a line shorter.
    private static let compactLoneStatusRaise: CGFloat = 5
    static let compactSecondGap: CGFloat = 7
    /// At full height, the more room between Start Game and the wins under it: 10 and 30 were not
    /// enough (Sawyer, December 2026). Start Game stays where it is: the menu stands at the top of
    /// a frame of its own height (`MessagesLayout.largeMenuHeight`), which has room for it.
    static let largeSecondGap: CGFloat = 46

    var body: some View {
        VStack(spacing: isLarge ? 14 : 9) {
            over
            button
                .offset(y: buttonsRaise)
            under
                .offset(y: buttonsRaise)
        }
        .animation(.easeInOut(duration: 0.2), value: menu)
        .onChange(of: menu) { Speech.say(news, .urgent) }
        // The room is the keyboard's: the largest text sizes are held to what fits it.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var buttonsRaise: CGFloat {
        switch menu {
        case .yourTurn, .check: isLarge ? 0 : -Self.compactButtonsRaise
        default: 0
        }
    }

    /// What VoiceOver says as the menu changes, since it changes by itself: a move arrives, one is
    /// sent, the invitation is ready to send. The menu's own words, the move made with them.
    private var news: String {
        switch menu {
        case .start: ""
        case .invitationWaits: NSLocalizedString("Send the invitation", comment: "Hint under Start Game")
        case .yourTurn: Speech.sentences(lastMove, NSLocalizedString("Your turn", comment: "Menu status"))
        case .check: Speech.sentences(lastMove, NSLocalizedString("Check!", comment: "Menu status"))
        case .waiting: NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage")
        case .over(let result): result
        }
    }

    /// Over the button: whose move it is, or how the game ended. In the keyboard's place the
    /// waiting line is the window's, not this column's (`MessagesScene`).
    @ViewBuilder
    private var over: some View {
        switch menu {
        case .yourTurn:
            status(Text("Your turn"), dot: theme.accent, words: .primary)
        case .check:
            status(Text("Check!"), dot: .red, words: .red)
        case .waiting where isLarge:
            MessagesWaitingLine(lineLimit: 2)
                .padding(.bottom, 3)
        case .over(let result):
            line(Text(verbatim: result), color: .primary)
        default:
            EmptyView()
        }
    }

    /// The menu's one button: Start Game, View Board while a game goes on, Rematch once it is
    /// over. One button whatever the menu says, so that it turns into the next where it stands,
    /// its words blurring from one to the other: New Game drew a second button just beside the
    /// first, fading in as it faded out (Sawyer, December 2026).
    private var button: some View {
        let (opensBoard, title, identifier): (Bool, LocalizedStringKey, String) =
            switch menu {
            case .start, .invitationWaits: (false, "Start Game!", A11y.Messages.start)
            case .yourTurn, .check, .waiting: (true, "View Board", A11y.Messages.openBoard)
            case .over: (false, "Rematch", A11y.GameOver.rematch)
            }
        return Button(action: opensBoard ? open : start) {
            MessagesButtonLabel(title, size: isLarge ? .large : .regular, wordsID: identifier)
        }
        .buttonStyle(MessagesButtonPress())
        .modifier(ButtonShadow(isLarge: isLarge))
        .accessibilityIdentifier(identifier)
    }

    /// Under the button: the wins, the invitation to send, or a second button, the way to another
    /// game or to the board. Whatever is there turns into the next where it stands, as the
    /// button's words do. In the keyboard's place it is as tall whatever it says, so that the
    /// button does not move up or down as it turns into another.
    private var under: some View {
        ZStack(alignment: isLarge ? .top : .center) {
            switch menu {
            case .start:
                winsLine
                    .padding(.top, isLarge ? Self.largeSecondGap : 0)
                    .transition(.messagesWordsReplace)
            case .invitationWaits:
                hint
                    .transition(.messagesWordsReplace)
            case .yourTurn, .check, .waiting, .over:
                // Its right end under the menu's button's (the left one, in a right-to-left
                // language), not its middle (Sawyer, December 2026).
                secondButton
                    .frame(maxWidth: Self.compactSecondWidest, alignment: isLarge ? .center : .trailing)
                    .frame(maxWidth: .infinity, alignment: isLarge ? .center : .trailing)
                    .transition(.messagesWordsReplace)
            }
        }
        .frame(minHeight: isLarge ? nil : Self.compactLineHeight)
        .padding(.top, isLarge ? 0 : Self.compactSecondGap)
    }

    /// In the keyboard's place, how tall the line under the button is: as tall as the second
    /// button. `MessagesLayout.smallMenuPair` counts it.
    static let compactLineHeight = MessagesButtonLabel.Size.small.height
    /// The widest the second button gets, a little wider than New Game. The board's edge runs down
    /// past the column's leading corner, and `MessagesLayout` keeps the button at its widest clear
    /// of it, as it was when it was smaller and stood in the column's middle. Where a language's words are long, they are made smaller instead.
    static let compactSecondWidest: CGFloat = 144
    /// In the keyboard's place, how far under the column's middle the second button's foot comes
    /// at the lowest, at the text sizes most people use: with whose move it is and the move just
    /// made over the menu's button, which take room in the column. `MessagesLayout` keeps it clear
    /// of the board. The buttons' raise (`compactButtonsRaise`) is not in it.
    static let compactSecondFoot: CGFloat = 87

    /// With a game on the table, a second thing to do: New Game, or View Board once the game is
    /// over. Outlined, as the app's menu has its other buttons, and smaller than the menu's button
    /// (Sawyer, December 2026); words alone, it was not seen as a button. One button whatever it
    /// says, as the menu's is.
    private var secondButton: some View {
        let (opensBoard, title, identifier): (Bool, LocalizedStringKey, String) =
            switch menu {
            case .over: (true, "View Board", A11y.GameOver.viewBoard)
            default: (false, "New Game", A11y.Messages.start)
            }
        return Button(action: opensBoard ? open : start) {
            MessagesButtonLabel(title, style: .outlined, size: .small, wordsID: identifier)
        }
        .buttonStyle(MessagesButtonPress())
        .modifier(ButtonShadow(isLarge: isLarge))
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
        .offset(y: isLarge ? 0 : -statusRaise - (lastMove == nil ? Self.compactLoneStatusRaise : 0))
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

/// Under a menu's button, which stands off the page on a soft shadow, as the app's menu buttons
/// do. In the keyboard's place, where the buttons are smaller and close together, a lighter and
/// shorter one: the full one was heavy there (Sawyer, December 2026). Both fainter than they
/// were, as the app's are (Sawyer, December 2026: button shadows were too dark).
private struct ButtonShadow: ViewModifier {
    let isLarge: Bool

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let dark = colorScheme == .dark
        if isLarge {
            content.shadow(color: .black.opacity(dark ? 0.18 : 0.08), radius: 8, y: 2)
        } else {
            content.shadow(color: .black.opacity(dark ? 0.10 : 0.04), radius: 4, y: 2)
        }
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
