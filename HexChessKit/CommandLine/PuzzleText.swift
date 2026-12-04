import HexChessCore
import HexChessEngine
import HexChessFormats

/// A puzzle as JSON, and as a picture in the terminal.
struct PuzzleRecord: Encodable {
    struct Pieces: Encodable {
        let white: String
        let black: String
    }

    struct Difficulty: Encodable {
        /// Moves ahead, counting each side's, before the CPU plays the solution and sees it wins.
        let depth: Int
        /// Other moves that look like wins two moves deep, but are not.
        let decoys: Int
    }

    struct Source: Encodable {
        let seed: Int
        let game: Int
        let ply: Int
        let white: String
        let black: String
    }

    let variant: String
    /// As a `Setup` writes them: `Position(variant, white:black:sideToMove:)` reads them back.
    let position: Pieces
    let sideToMove: String
    /// "mate" or "material".
    let goal: String
    let mateIn: Int?
    /// In hundredths of a pawn.
    let gain: Int?
    /// As the move list shows them, solver first, the defender's replies between.
    let solution: [String]
    /// The same moves as `MoveText`, which names every move exactly.
    let solutionMoves: [String]
    let difficulty: Difficulty
    let source: Source
}

enum PuzzleText {
    /// One side's pieces like `"Kg1 Qe1 Pb1"`: king first, then by worth, a kind together.
    static func setup(_ position: Position, _ side: Side, _ variant: Variant) -> String {
        position.pieces(of: side).compactMap { placed -> (kind: PieceKind, cell: Cell)? in
            variant.kind(withID: placed.piece.kind).map { ($0, placed.cell) }
        }
        .sorted { a, b in
            (a.kind.isRoyal ? 1 : 0, a.kind.value, a.kind.id.rawValue, b.cell)
                > (b.kind.isRoyal ? 1 : 0, b.kind.value, b.kind.id.rawValue, a.cell)
        }
        .map { "\($0.kind.letter)\(variant.board.name(of: $0.cell))" }
        .joined(separator: " ")
    }

    static func record(_ mined: MinedPuzzle, seed: Int) -> PuzzleRecord {
        let puzzle = mined.puzzle
        let game = puzzle.game
        let variant = game.variant
        var mateIn: Int?
        var gain: Int?
        switch puzzle.goal {
        case .mate(let moves): mateIn = moves
        case .material(let won): gain = won
        }
        return PuzzleRecord(
            variant: variant.id.rawValue,
            position: .init(
                white: setup(game.position, .white, variant), black: setup(game.position, .black, variant)),
            sideToMove: game.sideToMove == .white ? "white" : "black",
            goal: mateIn == nil ? "material" : "mate",
            mateIn: mateIn,
            gain: gain,
            solution: notation(puzzle),
            solutionMoves: puzzle.line.map { MoveText.text(for: $0, in: variant) },
            difficulty: .init(depth: puzzle.depthNeeded, decoys: puzzle.decoys),
            source: .init(
                seed: seed, game: mined.game, ply: mined.ply, white: mined.levels.white,
                black: mined.levels.black))
    }

    static func notation(_ puzzle: Puzzle) -> [String] {
        var game = puzzle.game
        return puzzle.line.compactMap { move in
            guard let (next, _) = try? game.playing(move) else { return nil }
            game = next
            return next.lastMove?.notation
        }
    }

    /// The board with White at the bottom: upper case for White, lower case for Black, a dot for
    /// an empty tile. A file's tiles are a line apart and neighbouring files half a line, as on
    /// the board.
    static func drawing(of mined: MinedPuzzle, number: Int) -> String {
        let puzzle = mined.puzzle
        let game = puzzle.game
        let board = game.board
        var tokens: [Int: [Int: String]] = [:]
        for cell in board.allCells {
            let tile = board.coordinate(of: cell)
            let token = game.position[cell].map { piece -> String in
                let letter = String(game.variant.kind(withID: piece.kind)?.letter ?? "?")
                return piece.side == .white ? letter : letter.lowercased()
            } ?? "·"
            tokens[2 * tile.r + tile.q, default: [:]][board.file(of: cell)] = token
        }
        let lines = tokens.keys.sorted(by: >).map { row in
            (0..<board.files.count).map { tokens[row]?[$0] ?? " " }.joined(separator: "  ")
        }
        let files = board.files.map(String.init).joined(separator: "  ")

        let side = game.sideToMove == .white ? "White" : "Black"
        let goal = switch puzzle.goal {
        case .mate(let moves): "mate in \(moves)"
        case .material(let gain): "win material (+\(Double(gain) / 100))"
        }
        return """
            #\(number) \(game.variant.id.rawValue): \(side) to move, \(goal). \
            Depth \(puzzle.depthNeeded), \(puzzle.decoys) decoys. \
            Game \(mined.game) (\(mined.levels.white) v \(mined.levels.black)), move \(mined.ply / 2 + 1).
            \((lines + ["", files]).map { "    " + $0 }.joined(separator: "\n"))
            White: \(setup(game.position, .white, game.variant))
            Black: \(setup(game.position, .black, game.variant))
            Solution: \(notation(puzzle).joined(separator: " "))
            """
    }
}
