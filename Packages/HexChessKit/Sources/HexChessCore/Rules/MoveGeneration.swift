extension Board {
    package enum Wanted { case all, captures }

    /// Adds every move of the side to move, including those that leave its king in check.
    /// "Captures" includes promotions.
    package func addMoves(_ wanted: Wanted = .all, to moves: MoveStack) {
        for cell in 0..<UInt8(rules.cellCount) {
            let code = cells[Int(cell)]
            if code != 0, code.codeSide == side { addMoves(wanted, from: cell, code, to: moves) }
        }
    }

    /// Adds the moves of the piece on one tile, whoever it belongs to.
    func addMoves(_ wanted: Wanted, from cell: UInt8, _ code: UInt8, to moves: MoveStack) {
        if rules.isPawn[Int(code)] {
            addPawnMoves(wanted, from: cell, code, to: moves)
            return
        }

        var slides = rules.slides[Int(code)]
        let firstRay = Int(cell) * rules.directionCount
        while slides != 0 {
            for tile in rules.rays[firstRay + slides.trailingZeroBitCount] {
                let target = cells[Int(tile)]
                if target == 0 {
                    if wanted == .all { moves.append(cell, tile) }
                    continue
                }
                if target.codeSide != code.codeSide { moves.append(cell, tile) }
                break
            }
            slides &= slides - 1
        }

        for tile in rules.leaps[rules.row(code, cell)] {
            let target = cells[Int(tile)]
            if target == 0 ? wanted == .all : target.codeSide != code.codeSide {
                moves.append(cell, tile)
            }
        }
    }

    private func addPawnMoves(_ wanted: Wanted, from cell: UInt8, _ code: UInt8, to moves: MoveStack) {
        let row = rules.row(code, cell)
        for path in 0..<rules.pathsPerPawn {
            for tile in rules.pawnPaths[row * rules.pathsPerPawn + path] {
                guard cells[Int(tile)] == 0 else { break }
                let promotes = rules.promotes[rules.row(code, tile)]
                if wanted == .all || promotes { addPawnMove(cell, tile, promotes, to: moves) }
            }
        }
        for tile in rules.pawnCaptures[row] {
            let target = cells[Int(tile)]
            let canCapture = target != 0
                ? target.codeSide != code.codeSide
                : enPassant.passes(tile) && code.codeSide == side
            if canCapture { addPawnMove(cell, tile, rules.promotes[rules.row(code, tile)], to: moves) }
        }
    }

    @inline(__always)
    private func addPawnMove(_ from: UInt8, _ to: UInt8, _ promotes: Bool, to moves: MoveStack) {
        guard promotes else {
            moves.append(from, to)
            return
        }
        for kind in rules.promotionChoices {
            moves.append(Move(
                from: Cell(raw: from), to: Cell(raw: to), promotion: PieceKind.ID(rawValue: kind)))
        }
    }

    // MARK: - Legal moves

    func isLegal(_ move: Move) -> Bool {
        let undo = make(move)
        defer { unmake(undo) }
        return !leftKingInCheck
    }

    /// Legal moves of the side to move, optionally of one piece.
    func legalMoves(from cell: UInt8? = nil) -> [Move] {
        let moves = MoveStack()
        if let cell {
            let code = cells[Int(cell)]
            if code != 0, code.codeSide == side { addMoves(.all, from: cell, code, to: moves) }
        } else {
            addMoves(to: moves)
        }
        return (0..<moves.count).map { moves[$0] }.filter(isLegal)
    }

    package var hasLegalMove: Bool {
        let moves = MoveStack()
        addMoves(to: moves)
        return (0..<moves.count).contains { isLegal(moves[$0]) }
    }
}

// MARK: -

/// Moves waiting to be tried. A search pushes the moves of each position on top of the last one's
/// and cuts them off again when it is done, so it never allocates.
package final class MoveStack {
    private var moves: UnsafeMutablePointer<Move>
    private var capacity = 512
    package private(set) var count = 0

    package init() { moves = .allocate(capacity: 512) }
    deinit { moves.deallocate() }

    @inline(__always)
    package subscript(index: Int) -> Move {
        get {
            assert(index < count)
            return moves[index]
        }
        set {
            assert(index < count)
            moves[index] = newValue
        }
    }

    @inline(__always)
    package func append(_ move: Move) {
        if count == capacity { grow() }
        (moves + count).initialize(to: move)
        count += 1
    }

    @inline(__always)
    func append(_ from: UInt8, _ to: UInt8) {
        append(Move(from: Cell(raw: from), to: Cell(raw: to)))
    }

    package func cut(to newCount: Int) { count = newCount }

    private func grow() {
        let larger = UnsafeMutablePointer<Move>.allocate(capacity: capacity * 2)
        larger.moveInitialize(from: moves, count: count)
        moves.deallocate()
        moves = larger
        capacity *= 2
    }
}
