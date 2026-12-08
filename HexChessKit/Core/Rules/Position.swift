/// The pieces, whose turn it is, and any en passant right. An immutable value: to make a move,
/// ask for the position after it.
public struct Position: Sendable {
    package let rules: Rules
    let cells: [UInt8]
    let enPassant: Board.EnPassant
    public let sideToMove: Side
    /// Moves by either side since a capture or pawn move.
    public let quietPlies: Int
    /// Equal for positions with the same pieces, side to move and en passant right.
    package let hash: UInt64

    /// A variant's starting position.
    public init(_ variant: Variant) {
        self.init(rules: variant.rules, pieces: variant.rules.setup, sideToMove: .white)
    }

    /// Any position, written like a `Setup`. For tests, puzzles and the tutorial.
    public init(_ variant: Variant, white: String, black: String, sideToMove: Side = .white) {
        let rules = variant.rules
        let pieces = [(Side.white, white), (.black, black)].flatMap { side, text in
            Setup.parse(text, rules.kinds, rules.board).map { ($0.cell, Piece(side, $0.kind)) }
        }
        self.init(rules: rules, pieces: pieces, sideToMove: sideToMove)
    }

    private init(rules: Rules, pieces: [(cell: Cell, piece: Piece)], sideToMove: Side) {
        var cells = [UInt8](repeating: 0, count: rules.cellCount)
        var hash: UInt64 = sideToMove == .black ? rules.blackToMoveKey : 0
        for (cell, piece) in pieces {
            cells[cell.index] = piece.code
            hash ^= rules.key(piece.code, cell.raw)
        }
        self.rules = rules
        self.cells = cells
        self.hash = hash
        self.sideToMove = sideToMove
        enPassant = .none
        quietPlies = 0
    }

    package init(_ board: Board) {
        rules = board.rules
        cells = Array(UnsafeBufferPointer(start: board.cells, count: board.rules.cellCount))
        enPassant = board.enPassant
        sideToMove = board.side == 0 ? .white : .black
        quietPlies = board.quietPlies
        hash = board.hash
    }

    /// A board to play on from here.
    package func board() -> Board { Board(self) }

    // MARK: - Pieces

    public subscript(cell: Cell) -> Piece? { Piece(code: cells[cell.index]) }

    /// Every piece and its tile, in tile order.
    public var pieces: [(cell: Cell, piece: Piece)] {
        cells.indices.compactMap { index in
            Piece(code: cells[index]).map { (Cell(index: index), $0) }
        }
    }

    public func pieces(of side: Side) -> [(cell: Cell, piece: Piece)] {
        pieces.filter { $0.piece.side == side }
    }

    /// The king's tile, or that of whatever a variant uses for one. Nil only in a position set up
    /// without one.
    public func royalCell(of side: Side) -> Cell? {
        pieces.first { $0.piece.side == side && rules.isRoyal[Int($0.piece.code)] }?.cell
    }

    // MARK: - Moves

    public func legalMoves() -> [Move] { board().legalMoves() }

    /// Empty unless the tile holds a piece of the side to move.
    public func legalMoves(from cell: Cell) -> [Move] { board().legalMoves(from: cell.raw) }

    public var hasLegalMove: Bool { board().hasLegalMove }

    /// Where the piece on a tile could go if checks and turns did not matter.
    public func reach(from cell: Cell) -> [Cell] {
        let moves = MoveStack()
        board().addMoves(.all, from: cell.raw, cells[cell.index], to: moves)
        return (0..<moves.count).map { moves[$0].to }
    }

    /// The moves the piece on a tile could make if checks and turns did not matter: `reach(from:)`
    /// with what a pawn may become, a move for each piece.
    public func reachingMoves(from cell: Cell) -> [Move] {
        let moves = MoveStack()
        board().addMoves(.all, from: cell.raw, cells[cell.index], to: moves)
        return (0..<moves.count).map { moves[$0] }
    }

    /// The position after a move the piece can make.
    package func applying(_ move: Move) -> Position {
        let board = board()
        board.make(move)
        return Position(board)
    }

    // MARK: - Check

    public var isInCheck: Bool { board().isInCheck }

    /// The pieces giving check.
    public var checkers: [Cell] {
        let board = board()
        let side = Int(sideToMove.rawValue)
        return board.attackers(of: board.royalCell(of: side), by: side ^ 1).map(Cell.init(raw:))
    }
}

extension Position: Equatable {
    public static func == (a: Position, b: Position) -> Bool {
        a.cells == b.cells && a.sideToMove == b.sideToMove
            && a.enPassant == b.enPassant && a.quietPlies == b.quietPlies
    }
}

// MARK: - For tests

extension Position {
    /// The hash worked out from the pieces rather than carried from move to move.
    package var hashFromScratch: UInt64 {
        var hash: UInt64 = sideToMove == .black ? rules.blackToMoveKey : 0
        for (cell, piece) in pieces { hash ^= rules.key(piece.code, cell.raw) }
        if enPassant.pawn != noCell { hash ^= rules.enPassantKey(enPassant.pawn) }
        return hash
    }

    package func attackers(of cell: Cell, by side: Side) -> [Cell] {
        board().attackers(of: cell.raw, by: Int(side.rawValue)).map(Cell.init(raw:))
    }
}
