import HexChessUI
import SwiftUI

/// Under the player's bar in a game in Messages, as the app's games have it (`GameControls`): a
/// flag that gives the game up, and the four buttons that step back and forward through it
/// (`MoveSteps`). While the board shows an earlier move it takes none (`MessagesGameModel`).
///
/// The flag does not act at one press: the row turns into Cancel beside Resign, and the second
/// press sends the other person a bubble that says so. Once the game is over the flag's place is
/// Rematch's.
struct MessagesControls: View {
    let table: MessagesGameModel
    /// In from the edges as far as the bars over it.
    var inset: CGFloat = TableLayout.margin
    /// An invitation to another game, for the person to send.
    let rematch: () -> Void

    @State private var asksToResign = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        // As far as the board has shown: the row changes when the last move has been played.
        let isOver = table.shown.outcome != nil
        HStack(spacing: 8) {
            if asksToResign {
                GameRowAnswer(
                    Text("Cancel"), identifier: A11y.Game.cancel, fill: track, words: theme.words(in: colorScheme)
                ) {
                    asksToResign = false
                }
                // The way out of the question, which VoiceOver goes to as the row turns into it.
                .takesVoiceOverFocus()
                GameRowAnswer(Text("Resign"), identifier: A11y.Game.confirmResign, fill: .red, words: .white) {
                    asksToResign = false
                    table.resign()
                }
            } else {
                if !isOver {
                    flag
                } else if !table.showsResult {
                    // The card over the board has a Rematch of its own.
                    GameRowAnswer(
                        Text("Rematch"), identifier: A11y.GameOver.rematch, fill: theme.accent,
                        words: MessagesPage.wordsOnAccent(colorScheme), action: rematch)
                }
                MoveSteps(
                    shownPly: table.shownPly, count: table.shown.records.count, track: track,
                    show: table.show(ply:))
                    .transition(.opacity)
            }
        }
        .frame(height: MoveSteps.height)
        .padding(.horizontal, inset)
        .animation(.easeInOut(duration: 0.2), value: asksToResign)
        .animation(.easeInOut(duration: 0.2), value: isOver)
        // The steps light up as the last move is played.
        .animation(.easeInOut(duration: 0.2), value: table.isBehind)
        .animation(.easeInOut(duration: 0.2), value: table.showsResult)
        .sensoryFeedback(.selection, trigger: table.shownPly)
        .sensoryFeedback(.selection, trigger: asksToResign)
        // The other person's move, or their resignation, arrived while the question stood.
        .onChange(of: table.canResign) { if !table.canResign { asksToResign = false } }
    }

    /// As wide as the king in the bar over it, which it stands right under.
    private var flag: some View {
        GameRowHexagon(
            Text("Resign"), identifier: A11y.Game.resign, width: MessagesSeatBar.kingWidth,
            isOn: table.canResign, track: track, wordsOnAccent: MessagesPage.wordsOnAccent(colorScheme)
        ) {
            asksToResign = true
        } symbol: {
            Image(systemName: "flag.fill").font(.system(size: 16, weight: .semibold))
        }
    }

    private var track: Color { MessagesPage.track(colorScheme, theme) }
}
