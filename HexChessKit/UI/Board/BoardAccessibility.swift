import HexChessCore
import SwiftUI

/// The board for whoever plays it without seeing it, or without touching it: one invisible element
/// for each tile, which UI tests find too. Touches go through it to the board.
///
/// VoiceOver reads the tiles rank by rank (`BoardShape.readingOrder`), each with its piece and what
/// matters about it now: that the piece picked up can move there or take what is there, that the
/// last move ended there, that the king on it is in check. Its rotor goes from piece to piece of
/// either side, and through the moves of the piece picked up. Voice Control takes a tile's name
/// or its piece's ("Tap f5", "Tap Pawn f5"), and it, Switch Control and a keyboard are offered only
/// the tiles where a touch would do something, not all ninety-one.
struct BoardAccessibility: View {
    let game: Game
    let layout: BoardLayout
    let orientation: Side
    /// The sides whose pieces may be picked up, when it is their turn.
    let movable: Set<Side>
    let interaction: BoardInteraction
    /// Settings ▸ Show Legal Moves: off, nobody is told where a piece can go.
    let showsLegalMoves: Bool
    let showsLastMove: Bool
    let touch: (Cell) -> Void
    /// The piece picked up is put down.
    let putDown: () -> Void

    @Namespace private var rotors

    var body: some View {
        let tiles = game.board.readingOrder(seenFrom: orientation)
        let status = BoardStatus(
            game: game, movable: movable, interaction: interaction, showsLegalMoves: showsLegalMoves,
            showsLastMove: showsLastMove)
        ZStack {
            ForEach(Array(tiles.enumerated()), id: \.element) { place, cell in
                tile(cell, status)
                    .accessibilitySortPriority(Double(tiles.count - place))
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, putDown)
        .accessibilityRotor(Text(verbatim: packageString("White pieces"))) { entries(tiles.filter(holds(.white))) }
        .accessibilityRotor(Text(verbatim: packageString("Black pieces"))) { entries(tiles.filter(holds(.black))) }
        .accessibilityRotor(Text(verbatim: packageString("Legal moves"))) {
            entries(tiles.filter(status.targets.contains))
        }
    }

    private func tile(_ cell: Cell, _ status: BoardStatus) -> some View {
        let isActive = status.isActive(cell)
        return Color.clear
            .frame(width: layout.radius * 1.5, height: layout.radius * 1.5)
            .accessibilityElement()
            .accessibilityLabel(Self.label(for: cell, in: game))
            .accessibilityValue(status.words(for: cell))
            .accessibilityInputLabels(Self.inputLabels(for: cell, in: game))
            .accessibilityAddTraits(cell == interaction.selected ? .isSelected : [])
            .accessibilityRespondsToUserInteraction(isActive)
            .accessibilityIdentifier(A11y.Board.tile(game.board.name(of: cell)))
            .accessibilityAction { touch(cell) }
            // The action makes a button of every tile, "f6, Button" down the whole empty board:
            // only what does something is said to be one.
            .accessibilityRemoveTraits(isActive ? [] : .isButton)
            .accessibilityRotorEntry(id: cell, in: rotors)
            .position(layout.center(of: cell, seenFrom: orientation))
    }

    private func entries(_ cells: [Cell]) -> some AccessibilityRotorContent {
        ForEach(cells, id: \.self) { cell in
            AccessibilityRotorEntry(Text(verbatim: Self.label(for: cell, in: game)), id: cell, in: rotors)
        }
    }

    private func holds(_ side: Side) -> (Cell) -> Bool {
        { game.position[$0]?.side == side }
    }

    /// For example "f5, White, Pawn": a list, so that no language needs its words to agree.
    static func label(for cell: Cell, in game: Game) -> String {
        let name = game.board.name(of: cell)
        guard let piece = game.position[cell],
              let kind = game.variant.kind(withID: piece.kind) else { return name }
        return [name, piece.side.localizedName, kind.localizedName].joined(separator: ", ")
    }

    /// What Voice Control calls a tile: its name, which it also shows, or its piece's with it.
    static func inputLabels(for cell: Cell, in game: Game) -> [String] {
        let name = game.board.name(of: cell)
        guard let kind = game.position[cell].flatMap({ game.variant.kind(withID: $0.kind) }) else { return [name] }
        return [name, "\(kind.localizedName) \(name)", "\(name) \(kind.localizedName)"]
    }
}

/// What there is to say of each tile as the board stands, beside the piece on it, and which of them
/// a touch would do anything on.
struct BoardStatus {
    private let game: Game
    private let selected: Cell?
    /// Where the piece picked up may go; empty while the board does not show it.
    let targets: Set<Cell>
    private let promotions: Set<Cell>
    /// The side whose pieces may be picked up now, if either's may.
    private let picks: Side?
    private let showsLegalMoves: Bool
    private let lastMovedTo: Cell?
    /// The king in check or checkmated.
    private let checked: Cell?

    init(
        game: Game, movable: Set<Side>, interaction: BoardInteraction, showsLegalMoves: Bool, showsLastMove: Bool
    ) {
        self.game = game
        self.showsLegalMoves = showsLegalMoves
        selected = interaction.selected
        targets = showsLegalMoves ? Set(interaction.targets) : []
        promotions = showsLegalMoves ? interaction.promotions : []
        picks = game.outcome == nil && movable.contains(game.sideToMove) ? game.sideToMove : nil
        lastMovedTo = showsLastMove ? game.lastMove?.move.to : nil
        checked = game.position.isInCheck ? game.position.royalCell(of: game.sideToMove) : nil
    }

    /// A touch would do something here: pick a piece up, put it down, or move it. Where the board
    /// does not say where a piece may go, any tile might be it.
    func isActive(_ cell: Cell) -> Bool {
        guard let picks else { return false }
        if game.position[cell]?.side == picks { return true }
        guard selected != nil else { return false }
        return !showsLegalMoves || targets.contains(cell)
    }

    /// For example "Can be taken" or "Latest move, Check!"; empty for most tiles.
    func words(for cell: Cell) -> String {
        var words: [String] = []
        if targets.contains(cell) {
            words.append(packageString(game.position[cell] == nil ? "Can move here" : "Can be taken"))
        }
        if promotions.contains(cell) { words.append(packageString("Pawn Promotion!")) }
        if cell == lastMovedTo { words.append(packageString("Latest move")) }
        if cell == checked {
            words.append(packageString(game.outcome == nil ? "Check!" : "Checkmate"))
        }
        return words.joined(separator: ", ")
    }
}
