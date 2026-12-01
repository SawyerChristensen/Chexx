/// A variant compiled into tables, once, so that making moves is only table lookups.
///
/// Tables about a piece on a tile have one row per `row(code, cell)`.
package final class Rules: Sendable {
    package let board: BoardShape
    package let cellCount: Int
    package let kinds: [PieceKind]
    package let draws: DrawRules

    /// How many directions any piece here slides in.
    let directionCount: Int
    /// The tiles from a cell to the edge. Row: cell × directionCount + direction.
    let rays: FlatLists
    /// By code: a bit for each direction the piece slides in.
    let slides: FlatArray<UInt32>
    /// By code: a bit for each direction in which to look to find the piece attacking you.
    let slidesSeenFrom: FlatArray<UInt32>

    let leaps: FlatLists
    let pawnCaptures: FlatLists
    /// The tiles a pawn may push over, nearest first. Row: row(code, cell) × pathsPerPawn + path.
    let pawnPaths: FlatLists
    let pathsPerPawn: Int
    package let isPawn: FlatArray<Bool>
    let allowsEnPassant: FlatArray<Bool>

    /// By side: the pieces that leap or capture as pawns.
    let steppers: FlatLists
    /// Where a leaper or pawn could attack a cell from.
    let stepsTo: FlatLists

    let promotes: FlatArray<Bool>
    /// Kinds, as bytes.
    let promotionChoices: [UInt8]

    package let isRoyal: FlatArray<Bool>
    let setup: [(cell: Cell, piece: Piece)]

    private let keys: FlatArray<UInt64>
    let blackToMoveKey: UInt64

    init(
        board: BoardShape, pieces: [PieceKind], setup: Setup, promotion: PromotionRule, draws: DrawRules
    ) {
        let compiled = CompiledPieces(board: board, pieces: pieces, mirror: setup.black)
        let count = board.cellCount

        self.board = board
        self.draws = draws
        cellCount = count
        kinds = pieces

        directionCount = compiled.directions.count
        rays = FlatLists(compiled.rays)
        slides = FlatArray(compiled.slides)
        slidesSeenFrom = FlatArray(compiled.slidesSeenFrom)
        leaps = FlatLists(compiled.leaps)
        pawnCaptures = FlatLists(compiled.pawnCaptures)
        pathsPerPawn = compiled.pathsPerPawn
        pawnPaths = FlatLists(compiled.pawnPaths)
        isPawn = FlatArray(compiled.isPawn)
        allowsEnPassant = FlatArray(compiled.allowsEnPassant)
        steppers = FlatLists(compiled.steppers)
        stepsTo = FlatLists(compiled.stepsTo)
        promotes = FlatArray(compiled.promotionTiles(promotion.zone))
        promotionChoices = promotion.choices.map(\.rawValue)
        isRoyal = FlatArray((0..<Piece.codeCount).map { code in
            pieces.contains { $0.isRoyal && $0.id.rawValue == UInt8(code).codeKind }
        })
        self.setup = setup.pieces(of: pieces, on: board)

        keys = FlatArray((0..<Piece.codeCount * count).map { hashKey(UInt64($0) + 1) })
        blackToMoveKey = hashKey(0)

        for side in Side.allCases {
            let royals = self.setup.filter { $0.piece.side == side && isRoyal[Int($0.piece.code)] }
            precondition(royals.count == 1, "each side needs exactly one royal piece")
        }
        precondition(
            promotionChoices.allSatisfy { choice in pieces.contains { $0.id.rawValue == choice } },
            "a pawn promotes to a piece this variant does not have")
    }

    deinit {
        rays.deallocate()
        slides.deallocate()
        slidesSeenFrom.deallocate()
        leaps.deallocate()
        pawnCaptures.deallocate()
        pawnPaths.deallocate()
        isPawn.deallocate()
        allowsEnPassant.deallocate()
        steppers.deallocate()
        stepsTo.deallocate()
        promotes.deallocate()
        isRoyal.deallocate()
        keys.deallocate()
    }

    @inline(__always)
    package func row(_ code: UInt8, _ cell: UInt8) -> Int { Int(code) * cellCount + Int(cell) }

    /// How many single pushes a pawn needs to promote from each tile. Nil where it cannot.
    package func pushesToPromotion(_ code: UInt8) -> [Int?] {
        var result = (0..<UInt8(cellCount)).map { promotes[row(code, $0)] ? 0 : nil }
        for distance in 1...cellCount {
            for cell in 0..<UInt8(cellCount) where result[Int(cell)] == nil {
                let reaches = (0..<pathsPerPawn).contains { path in
                    let next = pawnPaths[row(code, cell) * pathsPerPawn + path].first
                    return next.map { result[Int($0)] == distance - 1 } ?? false
                }
                if reaches { result[Int(cell)] = distance }
            }
        }
        return result
    }

    /// The part of a position's hash that says this piece is on this tile.
    @inline(__always)
    func key(_ code: UInt8, _ cell: UInt8) -> UInt64 { keys[row(code, cell)] }

    /// The part of a position's hash that says this pawn may be captured en passant. Code zero is
    /// an empty tile, so its row is free.
    @inline(__always)
    func enPassantKey(_ pawn: UInt8) -> UInt64 { keys[Int(pawn)] }
}

/// The same number every time, so a hash means the same thing in every run.
private func hashKey(_ seed: UInt64) -> UInt64 {
    var z = seed &* 0x9E37_79B9_7F4A_7C15 &+ 0x1234_5678_9ABC_DEF1
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
}
