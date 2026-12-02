import HexChessCore

/// What each piece is worth on each tile, in hundredths of a pawn. Positive is good for White.
///
/// Worked out from how the variant's pieces move, so a new variant needs nothing here: a piece is
/// worth more where it reaches more tiles of an empty board, and a pawn more the closer it is to
/// promoting.
package final class Evaluation {
    private let cellCount: Int
    private let values: UnsafeMutablePointer<Int32>

    /// In hundredths of a pawn, for each tile reached above or below the piece's average.
    private static let mobilityWeight = 4
    private static let pawnAdvance = [0, 90, 55, 32, 18, 8]

    package init(_ variant: Variant) {
        let rules = variant.rules
        cellCount = rules.cellCount
        values = .allocate(capacity: 32 * cellCount)
        values.initialize(repeating: 0, count: 32 * cellCount)

        for kind in variant.pieces where !kind.isRoyal {
            for side in Side.allCases {
                let code = Piece(side, kind.id).code
                let worth = Self.worth(of: kind, side, code, variant)
                for (cell, value) in worth.enumerated() {
                    values[rules.row(code, UInt8(cell))] = Int32(side == .white ? value : -value)
                }
            }
        }
    }

    deinit { values.deallocate() }

    @inline(__always)
    subscript(code: UInt8, cell: UInt8) -> Int {
        Int(values[Int(code) * cellCount + Int(cell)])
    }

    package func total(_ board: Board) -> Int {
        (0..<cellCount).reduce(0) { $0 + self[board.cells[$1], UInt8($1)] }
    }

    /// How much a move changed the total.
    @inline(__always)
    package func change(_ undo: Board.Undo, _ board: Board) -> Int {
        let to = undo.move.to.raw
        var change = self[board.cells[Int(to)], to] - self[undo.moved, undo.move.from.raw]
        if undo.captured != 0 { change -= self[undo.captured, undo.capturedOn] }
        return change
    }

    /// A piece's worth to its own side on each tile.
    private static func worth(of kind: PieceKind, _ side: Side, _ code: UInt8, _ variant: Variant) -> [Int] {
        let cells = variant.board.allCells
        if variant.rules.isPawn[Int(code)] {
            return variant.rules.pushesToPromotion(code).map { left in
                let advance = left.map { $0 < pawnAdvance.count ? pawnAdvance[$0] : 0 } ?? 0
                return kind.value * 100 + advance
            }
        }
        let reach = cells.map { cell in
            let placed = "\(kind.letter)\(variant.board.name(of: cell))"
            let alone = Position(
                variant, white: side == .white ? placed : "", black: side == .black ? placed : "")
            return alone.reach(from: cell).count
        }
        let average = reach.reduce(0, +) / reach.count
        return reach.map { kind.value * 100 + ($0 - average) * mobilityWeight }
    }
}
