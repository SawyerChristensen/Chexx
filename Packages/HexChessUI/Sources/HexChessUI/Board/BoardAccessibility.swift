import HexChessCore
import SwiftUI

/// One invisible element for each tile, for VoiceOver and for UI tests to find. Touches go through
/// it to the board.
struct BoardAccessibility: View {
    let game: Game
    let layout: BoardLayout
    let orientation: Side
    let selected: Cell?
    let touch: (Cell) -> Void

    var body: some View {
        ZStack {
            ForEach(game.board.allCells, id: \.self) { cell in
                Color.clear
                    .frame(width: layout.radius * 1.5, height: layout.radius * 1.5)
                    .accessibilityElement()
                    .accessibilityLabel(label(for: cell))
                    .accessibilityAddTraits(cell == selected ? [.isButton, .isSelected] : .isButton)
                    .accessibilityIdentifier(BoardIdentifier.tile(game.board.name(of: cell)))
                    .accessibilityAction { touch(cell) }
                    .position(layout.center(of: cell, seenFrom: orientation))
            }
        }
        .allowsHitTesting(false)
    }

    /// For example "f5, White, Pawn": a list, so that no language needs its words to agree.
    private func label(for cell: Cell) -> String {
        let name = game.board.name(of: cell)
        guard let piece = game.position[cell],
              let kind = game.variant.kind(withID: piece.kind) else { return name }
        return [name, piece.side.localizedName, kind.localizedName].joined(separator: ", ")
    }
}
