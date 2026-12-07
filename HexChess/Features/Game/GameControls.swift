import HexChessUI
import SwiftUI

/// Under the player's bar. Back to the start of the game, a move back, a move on, and on to the
/// newest move, as chess.com's ‹ and › step through a game: the board shows that move and takes
/// none while it does (`GameController.show(ply:)`). On a keyboard, the left and right arrows.
///
/// Before them, what the game's mode lets its players do to it besides move (`GameAction`).
/// Against the CPU and in pass and play, an arrow that takes the last move back, at one press:
/// playing the move again is all it costs. Against the CPU or someone on another device a flag that
/// gives the game up, and online a ½ that offers a draw. Neither of those acts at one press: the
/// row turns into the question, Cancel beside Resign, and the second press goes through with it. A
/// draw the opponent offers lights the ½, and pressing that turns the row into Decline beside
/// Accept Draw. The row never turns into a question by itself, so a button that ends the game
/// never arrives under a thumb on its way to ‹ or ›.
struct GameControls: View {
    let controller: GameController

    /// The question the row has turned into.
    private enum Question: Equatable {
        case resign, offerDraw, answerDraw
    }

    @State private var question: Question?
    /// Counts the moves taken back, for the tap each gives.
    @State private var undos = 0
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.boardPageArrangement) private var arrangement

    static let height: CGFloat = 44
    private static let spacing: CGFloat = 8

    var body: some View {
        // A game that is over has nothing left to give up or take back.
        let actions = controller.game.outcome == nil ? controller.mode.actions : []
        HStack(spacing: Self.spacing) {
            if let question {
                answers(to: question)
            } else {
                ForEach(actions, id: \.self, content: actionButton)
                steps
            }
        }
        .frame(height: Self.height)
        .padding(.horizontal, arrangement == .column ? 0 : 16)
        .animation(.easeInOut(duration: 0.2), value: question)
        .animation(.easeInOut(duration: 0.2), value: actions)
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

    private var steps: some View {
        let shown = controller.shownPly, count = controller.game.records.count
        return HStack(spacing: 0) {
            step("backward.end.fill", "First move", A11y.Game.firstMove, isOn: shown > 0) {
                controller.show(ply: 0)
            }
            step("chevron.left", "Previous move", A11y.Game.previousMove, isOn: shown > 0) {
                controller.step(by: -1)
            }
            .keyboardShortcut(.leftArrow, modifiers: [])
            step("chevron.right", "Next move", A11y.Game.nextMove, isOn: shown < count) {
                controller.step(by: 1)
            }
            .keyboardShortcut(.rightArrow, modifiers: [])
            step("forward.end.fill", "Latest move", A11y.Game.newestMove, isOn: shown < count) {
                controller.show(ply: count)
            }
        }
        .background(track, in: HexagonEdgeRectangleShape())
        .transition(.opacity)
    }

    private func step(
        _ symbol: String, _ label: LocalizedStringKey, _ identifier: String, isOn: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                // Right to left, back is to the right and points there, as on chess.com and
                // Lichess in Arabic; these symbols do not turn by themselves.
                .flipsForRightToLeftLayoutDirection(true)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(theme.words(in: colorScheme))
                .opacity(isOn ? 1 : 0.3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    // MARK: - Taking a move back, giving the game up, and offering a draw

    /// A hexagon of its own for each, at the left of the steps, as wide as the picture in the bar
    /// over them: the first stands right under it.
    @ViewBuilder
    private func actionButton(_ action: GameAction) -> some View {
        switch action {
        case .undo:
            hexagon("Undo", A11y.Game.undo, isOn: controller.canUndo) {
                Image(systemName: "arrow.uturn.backward").font(.system(size: 16, weight: .bold))
            } action: {
                controller.undo()
                undos += 1
            }
        case .resign:
            hexagon("Resign", A11y.Game.resign, isOn: controller.canResign) {
                Image(systemName: "flag.fill").font(.system(size: 16, weight: .semibold))
            } action: {
                question = .resign
            }
        case .offerDraw:
            // Lit while the opponent's offer waits for an answer.
            let isOffered = controller.drawOffer == .theirs
            hexagon(
                isOffered ? "Draw offered" : "Offer Draw", A11y.Game.draw,
                isOn: isOffered || controller.canOfferDraw, isLit: isOffered
            ) {
                Text(verbatim: "½").font(.system(size: 21, weight: .semibold, design: .serif))
            } action: {
                question = isOffered ? .answerDraw : .offerDraw
            }
        }
    }

    private func hexagon(
        _ label: LocalizedStringKey, _ identifier: String, isOn: Bool, isLit: Bool = false,
        @ViewBuilder symbol: () -> some View, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            symbol()
                .foregroundStyle(isLit ? onAccent : theme.words(in: colorScheme))
                .opacity(isOn ? 1 : 0.3)
                .frame(width: PlayerBar.portraitWidth(in: arrangement), height: Self.height)
                .background(isLit ? theme.accent : track, in: HexagonEdgeRectangleShape())
                .contentShape(HexagonEdgeRectangleShape())
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: isLit)
        .accessibilityLabel(Text(label))
        .accessibilityIdentifier(identifier)
    }

    /// The two answers to `question`, in the row's place: the way out of it first, then, filled,
    /// the one that goes through with it.
    @ViewBuilder
    private func answers(to question: Question) -> some View {
        switch question {
        case .resign:
            answer("Cancel", A11y.Game.cancel) {}
            answer("Resign", A11y.Game.confirmResign, fill: .red, words: .white) {
                controller.resign()
            }
        case .offerDraw:
            answer("Cancel", A11y.Game.cancel) {}
            answer("Offer Draw", A11y.Game.confirmDraw, fill: theme.accent, words: onAccent) {
                controller.offerDraw()
            }
        case .answerDraw:
            answer("Decline", A11y.Game.declineDraw) {
                controller.answerDraw(accepting: false)
            }
            answer("Accept Draw", A11y.Game.acceptDraw, fill: theme.accent, words: onAccent) {
                controller.answerDraw(accepting: true)
            }
        }
    }

    /// One answer, which also puts the question away.
    private func answer(
        _ title: LocalizedStringKey, _ identifier: String, fill: Color? = nil, words: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            action()
            question = nil
        } label: {
            Text(title)
                .font(.system(.headline, design: .serif))
                .foregroundStyle(words ?? theme.words(in: colorScheme))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, Self.height / 2)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(fill ?? track, in: HexagonEdgeRectangleShape())
                .contentShape(HexagonEdgeRectangleShape())
        }
        .buttonStyle(.plain)
        .transition(.opacity)
        .accessibilityIdentifier(identifier)
    }

    private var track: Color { MenuBackground.track(colorScheme, theme) }

    /// The words on a filled menu button: white, or in dark mode the background's own dark.
    private var onAccent: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }
}
