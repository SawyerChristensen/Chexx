import HexChessUI
import SwiftUI

/// Under the player's bar. Back to the start of the game, a move back, a move on, and on to the
/// newest move, as chess.com's ‹ and › step through a game (`MoveSteps`): the board shows that
/// move and takes none while it does (`GameController.show(ply:)`). On a keyboard, the left and
/// right arrows.
///
/// Before them, what the game's mode lets its players do to it besides move (`GameAction`).
/// Against the CPU and in pass and play, an arrow that takes the last move back, at one press:
/// playing the move again is all it costs. Against the CPU or someone on another device a flag that
/// gives the game up, and online a ½ that offers a draw. Neither of those acts at one press: the
/// row turns into the question, Cancel beside Resign, and the second press goes through with it. A
/// draw the opponent offers lights the ½, and pressing that turns the row into Decline beside
/// Accept Draw. The row never turns into a question by itself, so a button that ends the game
/// never arrives under a thumb on its way to ‹ or ›.
///
/// Once the game is over those are gone, and in their place is a checkered flag, which brings the
/// game-over card back over the board (`GameOverCard`): stepping through a finished game is its
/// review, and the card has what to do after it. It only shows the card, so it too may arrive
/// under a thumb. A finished game from the player's history has no card, and Share in its place: the
/// card's own, which sends the game's link for someone else to step through (`GameShare`; Sawyer,
/// December 2026).
struct GameControls: View {
    let controller: GameController
    /// Shows the game-over card again. Nil for a game from the player's history, which has none.
    let showResult: (() -> Void)?
    /// What Share sends, for a finished game from the player's history. Nil for one being played,
    /// whose card has it.
    let share: GameShare?

    /// The question the row has turned into.
    private enum Question: Equatable {
        case resign, offerDraw, answerDraw
    }

    @State private var question: Question?
    /// Counts the moves taken back, for the tap each gives.
    @State private var undos = 0
    /// Where the share sheet opens from: Share's hexagon.
    @State private var shareAnchor = ShareAnchor()
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.boardPageArrangement) private var arrangement

    static let height = MoveSteps.height
    private static let spacing: CGFloat = 8

    var body: some View {
        // A game that is over has nothing left to give up or take back.
        let isOver = controller.game.outcome != nil
        let actions = isOver ? [] : controller.mode.actions
        HStack(spacing: Self.spacing) {
            if let question {
                answers(to: question)
            } else {
                ForEach(actions, id: \.self, content: actionButton)
                if isOver, let showResult { resultButton(showResult) }
                if let share { shareButton(share) }
                steps
            }
        }
        .frame(height: Self.height)
        .padding(.horizontal, arrangement == .stacked ? 16 : 0)
        .animation(.easeInOut(duration: 0.2), value: question)
        .animation(.easeInOut(duration: 0.2), value: actions)
        .animation(.easeInOut(duration: 0.2), value: isOver)
        .sensoryFeedback(.selection, trigger: controller.shownPly)
        .sensoryFeedback(.selection, trigger: question)
        .sensoryFeedback(.impact(weight: .light), trigger: undos)
        // A draw has just been offered to the player here.
        .sensoryFeedback(.impact, trigger: controller.drawOffer) { _, offer in offer == .theirs }
        // What was being asked no longer stands: the offer was answered, withdrawn by a move, or
        // crossed by the opponent's own; or the game is over.
        .onChange(of: controller.drawOffer) { question = nil }
        .onChange(of: controller.game.outcome) { question = nil }
    }

    // MARK: - Stepping through the game

    /// The four steps, on one track (`MoveSteps`, which the iMessage app's games have too).
    private var steps: some View {
        MoveSteps(
            shownPly: controller.shownPly, count: controller.game.records.count, track: track,
            show: controller.show)
            .transition(.opacity)
    }

    // MARK: - Taking a move back, giving the game up, and offering a draw

    /// A hexagon of its own for each, at the left of the steps, as wide as the picture in the bar
    /// over them: the first stands right under it.
    @ViewBuilder
    private func actionButton(_ action: GameAction) -> some View {
        switch action {
        case .undo:
            hexagon(Text("Undo"), A11y.Game.undo, isOn: controller.canUndo) {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 16, weight: .bold))
            } action: {
                controller.undo()
                undos += 1
            }
        case .resign:
            hexagon(Text("Resign"), A11y.Game.resign, isOn: controller.canResign) {
                Image(systemName: "flag.fill").font(.system(size: 16, weight: .semibold))
            } action: {
                question = .resign
            }
        case .offerDraw:
            // Lit while the opponent's offer waits for an answer.
            let isOffered = controller.drawOffer == .theirs
            hexagon(
                isOffered ? Text("Draw offered") : Text("Offer Draw"), A11y.Game.draw,
                isOn: isOffered || controller.canOfferDraw, isLit: isOffered
            ) {
                Text(verbatim: "½").font(.system(size: 21, weight: .semibold, design: .serif))
            } action: {
                question = isOffered ? .answerDraw : .offerDraw
            }
        }
    }

    /// The finished game's card, back over the board.
    private func resultButton(_ showResult: @escaping () -> Void) -> some View {
        hexagon(Text("Game Over!"), A11y.Game.showResult, isOn: true) {
            Image(systemName: "flag.checkered").font(.system(size: 16, weight: .semibold))
        } action: {
            showResult()
        }
    }

    /// The finished game's link, to the system's share sheet, as the card has it.
    private func shareButton(_ share: GameShare) -> some View {
        hexagon(Text("Share"), A11y.Game.share, isOn: true) {
            // Heavy, for its lines to be as thick as the steps' semibold arrows, which are simpler
            // shapes with thicker lines at the same weight (Sawyer, December 2026). Its own arrow
            // makes it look low in the hexagon.
            Image(systemName: "square.and.arrow.up").font(.system(size: 16, weight: .heavy)).offset(y: -1)
        } action: {
            shareAnchor.open(share)
        }
        .background { ShareAnchor.Marker(anchor: shareAnchor).accessibilityHidden(true) }
    }

    private func hexagon(
        _ label: Text, _ identifier: String, isOn: Bool, isLit: Bool = false,
        @ViewBuilder symbol: () -> some View, action: @escaping () -> Void
    ) -> some View {
        GameRowHexagon(
            label, identifier: identifier, width: PlayerBar.portraitWidth(in: arrangement), isOn: isOn,
            isLit: isLit, track: track, wordsOnAccent: onAccent, action: action, symbol: symbol)
    }

    /// The two answers to `question`, in the row's place: the way out of it first, which VoiceOver
    /// goes to, then, filled, the one that goes through with it.
    @ViewBuilder
    private func answers(to question: Question) -> some View {
        switch question {
        case .resign:
            answer(Text("Cancel"), A11y.Game.cancel) {}
                .takesVoiceOverFocus()
            answer(Text("Resign"), A11y.Game.confirmResign, fill: .red, words: .white) {
                controller.resign()
            }
        case .offerDraw:
            answer(Text("Cancel"), A11y.Game.cancel) {}
                .takesVoiceOverFocus()
            answer(Text("Offer Draw"), A11y.Game.confirmDraw, fill: theme.accent, words: onAccent) {
                controller.offerDraw()
            }
        case .answerDraw:
            answer(Text("Decline"), A11y.Game.declineDraw) {
                controller.answerDraw(accepting: false)
            }
            .takesVoiceOverFocus()
            answer(Text("Accept Draw"), A11y.Game.acceptDraw, fill: theme.accent, words: onAccent) {
                controller.answerDraw(accepting: true)
            }
        }
    }

    /// One answer, which also puts the question away.
    private func answer(
        _ title: Text, _ identifier: String, fill: Color? = nil, words: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        GameRowAnswer(
            title, identifier: identifier, fill: fill ?? track, words: words ?? theme.words(in: colorScheme)
        ) {
            action()
            question = nil
        }
    }

    private var track: Color { MenuBackground.track(colorScheme, theme) }

    /// The words on a filled menu button: white, or in dark mode the background's own dark.
    private var onAccent: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }
}
