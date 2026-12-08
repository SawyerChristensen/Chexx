import HexChessCore

/// Pieces alone on a board, each where it stands and with every tile it may go to from there. What
/// a `LessonBoard` shows: one piece, or for the pawn two, one to step up its file and one a step
/// from the end of its file, to be promoted. White's, so that a pawn goes up the screen.
struct Lesson {
    /// A piece of the lesson, known by the tile it started on.
    struct Man: Identifiable, Equatable {
        let id: Cell
        var piece: Piece
        var cell: Cell
        /// It reached the end of its file and became another piece. Its lesson learnt, it goes
        /// nowhere more.
        var isPromoted = false
    }

    let variant: Variant
    private(set) var men: [Man]

    /// A piece of `kind` in the middle of the board; for a pawn, two (`starts(of:in:)`).
    init(_ kind: PieceKind.ID, in variant: Variant) {
        self.variant = variant
        men = Self.starts(of: kind, in: variant).map { Man(id: $0, piece: Piece(.white, kind), cell: $0) }
    }

    /// The moves `man` may make from where it stands: onto the end of its file, a pawn's step is a
    /// move for each piece it may become.
    func moves(of man: Man) -> [Move] {
        guard !man.isPromoted else { return [] }
        // No king to keep out of check: where a piece could go is where it may go.
        return position.reachingMoves(from: man.cell)
    }

    /// Every tile a piece may go to, each once: the tiles lit.
    var targets: [Cell] { Self.tiles(men.flatMap(moves(of:))) }

    /// The tiles `man` may go to, each once: where its dots are while it is picked up.
    func targets(of man: Man) -> [Cell] { Self.tiles(moves(of: man)) }

    /// The tiles `man`, a pawn, would be promoted on, which have a star rather than a dot
    /// (`BoardTargets`).
    func promotions(of man: Man) -> Set<Cell> {
        Set(moves(of: man).filter { $0.promotion != nil }.map(\.to))
    }

    /// Where `moves` go, each tile once.
    private static func tiles(_ moves: [Move]) -> [Cell] {
        var seen: Set<Cell> = []
        return moves.map(\.to).filter { seen.insert($0).inserted }
    }

    /// The moves onto `cell`: one, or a pawn's promotions; none if no piece may go there.
    func moves(to cell: Cell) -> [Move] {
        for man in men {
            let moves = moves(of: man).filter { $0.to == cell }
            if !moves.isEmpty { return moves }
        }
        return []
    }

    /// Plays `move`, if a piece may make it, and says whether it did.
    @discardableResult
    mutating func play(_ move: Move) -> Bool {
        guard let index = men.firstIndex(where: { $0.cell == move.from }),
              moves(of: men[index]).contains(move) else { return false }
        men[index].cell = move.to
        if let kind = move.promotion {
            men[index].piece = Piece(.white, kind)
            men[index].isPromoted = true
        }
        return true
    }

    /// Every piece of the lesson, each in the way of the others.
    private var position: Position {
        let board = variant.board
        let setup = men.compactMap { man in
            variant.kind(withID: man.piece.kind).map { "\($0.letter)\(board.name(of: man.cell))" }
        }
        return Position(variant, white: setup.joined(separator: " "), black: "")
    }

    // MARK: - Where they start

    /// One piece in the middle of the board. Two pawns: one on the tile a pawn starts a game on
    /// nearest the middle, from which it may step one tile or two; and one two files to its left,
    /// a tile under the end of its file, which is not a pawn's first tile, so that it may only step
    /// one, onto the end, and be promoted. Each keeps to its own file and the two never meet.
    private static func starts(of kind: PieceKind.ID, in variant: Variant) -> [Cell] {
        let board = variant.board
        let middle = middle(of: board)
        guard kind == .pawn else { return [middle] }
        let firstTiles = Position(variant).pieces(of: .white).filter { $0.piece.kind == kind }.map(\.cell)
        guard let first = firstTiles.min(by: {
            distance(from: $0, to: middle, on: board) < distance(from: $1, to: middle, on: board)
        }) else { return [middle] }
        let file = board.allCells
            .filter { board.file(of: $0) == board.file(of: first) - 2 }
            .sorted { board.rank(of: $0) > board.rank(of: $1) }
        guard file.count > 1 else { return [first] }
        return [first, file[1]]
    }

    /// The tile nearest the middle of the board: on a hexagon, its centre.
    private static func middle(of board: BoardShape) -> Cell {
        let tiles = board.coordinates
        let q = Double(tiles.map(\.q).reduce(0, +)) / Double(tiles.count)
        let r = Double(tiles.map(\.r).reduce(0, +)) / Double(tiles.count)
        func distance(_ cell: Cell) -> Double {
            let tile = board.coordinate(of: cell)
            return steps(Double(tile.q) - q, Double(tile.r) - r)
        }
        return board.allCells.min { distance($0) < distance($1) } ?? Cell(index: 0)
    }

    private static func distance(from a: Cell, to b: Cell, on board: BoardShape) -> Double {
        let from = board.coordinate(of: a), to = board.coordinate(of: b)
        return steps(Double(to.q - from.q), Double(to.r - from.r))
    }

    /// How many steps from one tile to another `dq` and `dr` away.
    private static func steps(_ dq: Double, _ dr: Double) -> Double {
        (abs(dq) + abs(dr) + abs(dq + dr)) / 2
    }
}
