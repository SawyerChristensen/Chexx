import HexChessCore
import HexChessUI
import SwiftUI

/// The board, with what the game says around it, laid out as chess.com lays out a game: the moves
/// in a bar across the top (`MoveHistoryStrip`), the opponent's bar against the top of the board
/// and the player's against its foot (`PlayerBar`), and under that the buttons that step back and
/// forward through the game (`GameControls`). The board is in the middle of the screen, the moves
/// half way between the top bar's buttons and the opponent's bar, and the step buttons half way
/// between the player's bar and the tab bar (`BoardPageLayout`). Where the space is wide, or
/// folded with its halves side by side, all but the board are a panel beside it as tall as it, as
/// a desktop chess app has: the opponent's bar at its top, the moves listed down the middle
/// (`MoveList`), and at its foot the step buttons over the player's bar: a size larger than a
/// phone's where there is room (a Mac window, an iPad on its side), at the column's sizes where
/// there is not (an iPhone Duo open; `BoardPageArrangement.panel`, `narrowPanel`). Folded like a
/// laptop, they are a column under the board (`BoardPage`).
///
/// The two sides are alike: the moves and the opponent's bar are the page's `above` and heading,
/// the player's bar and the step buttons its footer and `below`, each the same view wherever the
/// page puts it, so all four glide when the page changes arrangement.
///
/// Whose move it is, check, the CPU thinking and the score at the end are said in the bars, at
/// their right, where chess.com has the clocks (`PlayerNote`), or beside a long name in the corner
/// the hexagon leaves empty between the bar and the board (`PlayerBarLayout`). In a game passed
/// between two people the board turns to whoever is to move, and the bars change places with it.
struct GameTable: View {
    let controller: GameController
    let seats: GameSeats
    /// The game with someone nearby, who may leave it.
    var nearby: NearbyMatch?
    /// Brings the game-over card back over the board, once the game is over. Nil for a game from
    /// the player's history (`GameReviewPage`), which has no card.
    let showResult: (() -> Void)?
    /// What Share sends, in a finished game from the player's history.
    var share: GameShare?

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
            bar(for: controller.orientation.opponent, toward: .bottom, material)
        } footer: { _ in
            bar(for: controller.orientation, toward: .top, material)
        } below: {
            GameControls(controller: controller, showResult: showResult, share: share)
        }
        .saysGameNews(controller, seats: seats, nearby: nearby)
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

    /// `side`'s bar, with the board on its `boardEdge`.
    private func bar(for side: Side, toward boardEdge: VerticalEdge, _ material: GameMaterial) -> some View {
        PlayerBar(
            seat: seats[side], variant: game.variant, taken: material.taken(by: side),
            lead: material.lead(of: side), note: note(for: side), turnNote: turnNote(for: side),
            laterNotes: laterNotes(for: side), boardEdge: boardEdge)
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
        // A game never finished, looked at in the player's history: nobody is waited for.
        if controller.mode is ReplayMode { return .none }
        let seat = seats[side]
        if nearby?.opponentLeft == true, seat.isOpponentElsewhere { return .left }
        let isToMove = game.sideToMove == side && !seat.isEmpty
        if isToMove, game.position.isInCheck { return .check }
        if let offer = controller.drawOffer, (offer == .theirs) == seat.isOpponentElsewhere {
            return .drawOffered
        }
        guard isToMove else { return .none }
        return turnNote(for: side)
    }

    /// What else `side`'s bar may come to say in this game, which the large panel keeps room for
    /// from the first move (`PlayerNote.later`): that they resigned, where the mode lets them and
    /// they are not the CPU, which never does; a draw offered and agreed, online; a partner gone,
    /// nearby; and once the game is over, what it says then.
    private func laterNotes(for side: Side) -> [PlayerNote.Kind] {
        var notes: [PlayerNote.Kind] = []
        let actions = controller.mode.actions
        if actions.contains(.resign), controller.mode.players[side] != .cpu {
            notes.append(.score("0", won: false, how: .resigned))
        }
        if actions.contains(.offerDraw) {
            notes += [.drawOffered, .score("½", won: false, how: .drawAgreed)]
        }
        if nearby != nil, seats[side].isOpponentElsewhere { notes.append(.left) }
        let now = note(for: side)
        if game.outcome != nil, !notes.contains(now) { notes.append(now) }
        return notes
    }

    /// What `side`'s bar says at each of its turns: "Your turn" for whoever plays on this device,
    /// "Thinking..." for the CPU and "Waiting..." for someone on another device.
    private func turnNote(for side: Side) -> PlayerNote.Kind {
        switch controller.mode.players[side] {
        case .person: .yourTurn
        case .cpu: .thinking
        case .remote: .waiting
        }
    }
}

/// The game's moves (`MoveHistoryStrip`, which the iMessage app's games have too), in the menu's
/// colours: across the screen from edge to edge, and a panel in the column beside a board; listed
/// down a game's panel beside it (`MoveList`).
private struct Moves: View {
    let moves: [String]
    let shownPly: Int
    let show: (Int) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.boardPageArrangement) private var arrangement

    // Every game is Gliński's while switching variants is off (`VariantPicker`). The key
    // misspells Gliński; its English translation does not.
    private var title: Text { Text("Glińkski's Variant") }

    private var track: Color { MenuBackground.track(colorScheme, theme) }

    /// The words on a filled menu button: white, or in dark mode the background's own dark.
    private var wordsOnAccent: Color {
        colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }

    var body: some View {
        if arrangement.isPanel {
            MoveList(
                title: title, moves: moves, shownPly: shownPly, track: track, wordsOnAccent: wordsOnAccent,
                isNarrow: arrangement == .narrowPanel, show: show)
        } else {
            MoveHistoryStrip(
                title: title, moves: moves, shownPly: shownPly, track: track, wordsOnAccent: wordsOnAccent,
                isPanel: arrangement == .column, show: show)
        }
    }
}
