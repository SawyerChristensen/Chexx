import HexChessCore
import HexChessUI
import SwiftUI

/// The board, with what the game says around it, laid out as chess.com lays out a game: the moves
/// in a bar across the top (`MoveHistoryStrip`), the opponent's bar against the top of the board
/// and the player's against its foot (`PlayerBar`), and under that the buttons that step back and
/// forward through the game (`GameControls`). The board is in the middle of the screen, the moves
/// half way between the top bar's buttons and the opponent's bar, and the step buttons half way
/// between the player's bar and the tab bar (`BoardPageLayout`). Where the space is wide or
/// folded, all but the board are a column beside it (`BoardPage`).
///
/// Whose move it is, check, the CPU thinking and the score at the end are said in the bars, at
/// their right, where chess.com has the clocks (`PlayerNote`). In a game passed between two
/// people the board turns to whoever is to move, and the bars change places with it.
struct GameTable: View {
    let controller: GameController
    let seats: GameSeats
    /// The game with someone nearby, who may leave it.
    var nearby: NearbyMatch?
    /// Brings the game-over card back over the board, once the game is over.
    let showResult: () -> Void

    @AppStorage(.highlightEnabled) private var highlightEnabled: Bool
    @AppStorage(.coordinatesEnabled) private var coordinatesEnabled: Bool
    @AppStorage(.lowMotionEnabled) private var lowMotionEnabled: Bool

    /// The game as it stands, which the bars speak of.
    private var game: Game { controller.game }

    var body: some View {
        // What was taken as of the move on the board, so that stepping back gives the pieces back.
        let material = GameMaterial(controller.shownGame)
        BoardPage(shape: game.board, aboveHeight: MoveHistoryStrip.height, hugsBoard: true) {
            board
        } above: {
            Moves(moves: game.records.map(\.notation), shownPly: controller.shownPly, show: controller.show)
        } heading: {
            bar(for: controller.orientation.opponent, material)
        } footer: { _ in
            // Under a board in the middle of the screen the footer has room to spare
            // (`BoardPageLayout`): the step buttons are in the middle of it, half way between
            // the player's bar and the tab bar. In the column beside a board there is none.
            VStack(spacing: 0) {
                bar(for: controller.orientation, material)
                Spacer(minLength: 10)
                GameControls(controller: controller, showResult: showResult)
                Spacer(minLength: 0)
            }
        }
    }

    private var board: some View {
        BoardView(
            game: controller.shownGame, orientation: controller.orientation, movable: controller.movableSides,
            showsLegalMoves: highlightEnabled, showsCoordinates: coordinatesEnabled,
            lowMotion: lowMotionEnabled, onPickUp: controller.pickedUp, onMove: controller.play
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.Game.board)
    }

    private func bar(for side: Side, _ material: GameMaterial) -> some View {
        PlayerBar(
            seat: seats[side], variant: game.variant, taken: material.taken(by: side),
            lead: material.lead(of: side), note: note(for: side))
            // A game passed between two people: the bars change places as the board turns.
            .id(side)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.25), value: controller.orientation)
    }

    /// What the game says of `side`, as it stands: the score once it is over, with how its players
    /// ended it if they did; until then a draw they have offered, or something only of the side
    /// to move.
    private func note(for side: Side) -> PlayerNote.Kind {
        if let outcome = game.outcome {
            guard let winner = game.variant.winner(of: outcome) else {
                return .score("½", won: false, how: outcome == .agreement ? .drawAgreed : nil)
            }
            if case .resignation = outcome, winner != side { return .score("0", won: false, how: .resigned) }
            return .score(winner == side ? "1" : "0", won: winner == side)
        }
        let seat = seats[side]
        if nearby?.opponentLeft == true, seat.isOpponentElsewhere { return .left }
        let isToMove = game.sideToMove == side && !seat.isEmpty
        if isToMove, game.position.isInCheck { return .check }
        if let offer = controller.drawOffer, (offer == .theirs) == seat.isOpponentElsewhere {
            return .drawOffered
        }
        guard isToMove else { return .none }
        return controller.mode.players[side] == .person ? .yourTurn : .thinking
    }
}

/// The game's moves (`MoveHistoryStrip`, which the iMessage app's games have too), in the menu's
/// colours: across the screen from edge to edge, and a panel in the column beside a board.
private struct Moves: View {
    let moves: [String]
    let shownPly: Int
    let show: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.boardPageArrangement) private var arrangement

    var body: some View {
        MoveHistoryStrip(
            // Every game is Gliński's while switching variants is off (`VariantPicker`). The key
            // misspells Gliński; its English translation does not.
            title: Text("Glińkski's Variant"), moves: moves, shownPly: shownPly,
            track: MenuBackground.track(colorScheme, theme),
            // The words on a filled menu button: white, or in dark mode the background's own dark.
            wordsOnAccent: colorScheme == .dark ? MenuBackground.color(colorScheme) : .white,
            isPanel: arrangement == .column, show: show)
    }
}
