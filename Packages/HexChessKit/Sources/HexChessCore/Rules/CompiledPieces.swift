/// How every piece of a variant moves from every tile, worked out once for `Rules`.
struct CompiledPieces {
    let board: BoardShape
    let mirror: Mirror
    let directions: [HexVector]

    private(set) var rays: [[UInt8]] = []
    private(set) var slides = [UInt32](repeating: 0, count: Piece.codeCount)
    private(set) var slidesSeenFrom = [UInt32](repeating: 0, count: Piece.codeCount)
    private(set) var leaps: [[UInt8]]
    private(set) var pawnCaptures: [[UInt8]]
    private(set) var pawnPaths: [[UInt8]]
    private(set) var isPawn = [Bool](repeating: false, count: Piece.codeCount)
    private(set) var allowsEnPassant = [Bool](repeating: false, count: Piece.codeCount)
    private(set) var steppers: [[UInt8]] = [[], []]
    private(set) var stepsTo: [[UInt8]]
    let pathsPerPawn: Int

    init(board: BoardShape, pieces: [PieceKind], mirror: Mirror) {
        precondition(
            pieces.allSatisfy { (1...15).contains($0.id.rawValue) }
                && Set(pieces.map(\.id)).count == pieces.count,
            "piece kinds need different numbers from 1 to 15")

        self.board = board
        self.mirror = mirror
        directions = Self.directions(of: pieces, mirror: mirror)
        precondition(directions.count <= 32, "at most 32 slide directions")

        pathsPerPawn = pieces.map { kind in
            if case .pawn(let pawn) = kind.movement { pawn.pushes.count } else { 0 }
        }.max() ?? 0

        let rows = Piece.codeCount * board.cellCount
        leaps = Array(repeating: [], count: rows)
        pawnCaptures = Array(repeating: [], count: rows)
        stepsTo = Array(repeating: [], count: rows)
        pawnPaths = Array(repeating: [], count: rows * pathsPerPawn)

        for cell in board.allCells {
            for direction in directions { rays.append(ray(from: cell, direction, limit: .max)) }
        }
        for kind in pieces {
            for side in Side.allCases { compile(kind, side) }
        }
    }

    private mutating func compile(_ kind: PieceKind, _ side: Side) {
        let code = Int(Piece(side, kind.id).code)
        switch kind.movement {
        case .steps(let slideDirections, let leapSteps):
            for step in slideDirections.map({ facing($0, side) }) {
                slides[code] |= 1 << directions.firstIndex(of: step)!
                slidesSeenFrom[code] |= 1 << directions.firstIndex(of: -step)!
            }
            if !leapSteps.isEmpty { steppers[Int(side.rawValue)].append(UInt8(code)) }
            for cell in board.allCells {
                leaps[row(code, cell)] = targets(of: leapSteps, from: cell, side)
                stepsTo[row(code, cell)] = targets(of: leapSteps.map { -$0 }, from: cell, side)
            }

        case .pawn(let pawn):
            isPawn[code] = true
            allowsEnPassant[code] = pawn.enPassant
            steppers[Int(side.rawValue)].append(UInt8(code))
            let longPushes = longPushes(of: pawn, side)
            for cell in board.allCells {
                pawnCaptures[row(code, cell)] = targets(of: pawn.captures, from: cell, side)
                stepsTo[row(code, cell)] = targets(of: pawn.captures.map { -$0 }, from: cell, side)
                for (path, push) in pawn.pushes.enumerated() {
                    pawnPaths[row(code, cell) * pathsPerPawn + path] =
                        ray(from: cell, facing(push, side), limit: longPushes[cell] ?? 1)
                }
            }
        }
    }

    /// By row: whether a pawn arriving on the tile promotes.
    func promotionTiles(_ zone: PromotionRule.Zone) -> [Bool] {
        var result = [Bool](repeating: false, count: Piece.codeCount * board.cellCount)
        for code in isPawn.indices where isPawn[code] {
            let side: Side = UInt8(code).codeSide == 0 ? .white : .black
            for cell in board.allCells {
                switch zone {
                case .endOfFile:
                    result[row(code, cell)] = (0..<pathsPerPawn).allSatisfy {
                        pawnPaths[row(code, cell) * pathsPerPawn + $0].isEmpty
                    }
                case .tiles(let names):
                    result[row(code, cell)] = names.contains { tile($0, side) == cell }
                }
            }
        }
        return result
    }

    // MARK: - Geometry

    private func row(_ code: Int, _ cell: Cell) -> Int { code * board.cellCount + cell.index }

    /// A direction written from White's side, as `side` sees it.
    private func facing(_ step: HexVector, _ side: Side) -> HexVector {
        side == .white ? step : mirror.apply(to: step)
    }

    private func tile(_ name: String, _ side: Side) -> Cell? {
        guard let cell = board.cell(named: name) else { preconditionFailure("no tile \(name)") }
        return side == .white ? cell : board.cell(at: mirror.apply(to: board.coordinate(of: cell)))
    }

    private func longPushes(of pawn: PawnMovement, _ side: Side) -> [Cell: Int] {
        var result: [Cell: Int] = [:]
        for (name, steps) in pawn.longPushes {
            precondition(steps <= 3, "a pawn pushes at most three tiles")
            if let cell = tile(name, side) { result[cell] = steps }
        }
        return result
    }

    private func targets(of steps: [HexVector], from cell: Cell, _ side: Side) -> [UInt8] {
        steps.compactMap { board.cell(at: board.coordinate(of: cell) + facing($0, side))?.raw }
    }

    private func ray(from cell: Cell, _ direction: HexVector, limit: Int) -> [UInt8] {
        var result: [UInt8] = []
        var tile = board.coordinate(of: cell) + direction
        while result.count < limit, let next = board.cell(at: tile) {
            result.append(next.raw)
            tile = tile + direction
        }
        return result
    }

    /// Every direction any piece slides in, and its opposite.
    private static func directions(of pieces: [PieceKind], mirror: Mirror) -> [HexVector] {
        var result: [HexVector] = []
        for kind in pieces {
            guard case .steps(let slides, _) = kind.movement else { continue }
            for step in slides.flatMap({ [$0, -$0, mirror.apply(to: $0), -mirror.apply(to: $0)] })
            where !result.contains(step) {
                result.append(step)
            }
        }
        return result
    }
}

extension Setup {
    /// Both armies, as tiles and pieces.
    func pieces(of kinds: [PieceKind], on board: BoardShape) -> [(cell: Cell, piece: Piece)] {
        let army = Self.parse(white, kinds, board)
        return army.map { ($0.cell, Piece(.white, $0.kind)) } + army.map { placed in
            guard let cell = board.cell(at: black.apply(to: board.coordinate(of: placed.cell))) else {
                preconditionFailure("\(board.name(of: placed.cell)) has no mirror image")
            }
            return (cell, Piece(.black, placed.kind))
        }
    }

    /// Reads a list like `"Kg1 Qe1"`.
    static func parse(
        _ text: String, _ kinds: [PieceKind], _ board: BoardShape
    ) -> [(cell: Cell, kind: PieceKind.ID)] {
        text.split(separator: " ").map { word in
            guard let kind = kinds.first(where: { $0.letter == word.first }),
                  let cell = board.cell(named: word.dropFirst()) else {
                preconditionFailure("\(word) is not a piece on a tile")
            }
            return (cell, kind.id)
        }
    }
}
