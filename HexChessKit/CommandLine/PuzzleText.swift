import HexChessCore
import HexChessEngine
import HexChessFormats

/// A puzzle as JSON, and as a picture in the terminal.
struct PuzzleRecord: Codable {
    struct Pieces: Codable {
        let white: String
        let black: String
    }

    /// What `PuzzleFinder` noted about it (`Puzzle.Traits`), which `PuzzlePicker` chooses by.
    struct Difficulty: Codable {
        /// Legal first moves.
        let choices: Int
        /// Other first moves that give check but do not mate in time.
        let tries: Int
        /// The defender's legal replies to the first move.
        let defences: Int
        let keyChecks: Bool
        /// The worth of what the first move takes, in pawns.
        let keyTakes: Int
        /// The letter of the piece that makes the first move.
        let keyPiece: String
        /// The piece that makes the first move can be taken where it lands.
        let keyIsOffered: Bool
        /// The solver's moves before the last that neither check nor take.
        let quietMoves: Int
        /// The solver's pieces that the defender takes the move after they moved.
        let sacrifices: Int
        /// The worth of the solver's pieces over the defender's, in pawns.
        let lead: Int
        let defenderMaterial: Int
    }

    struct Source: Codable {
        let seed: Int
        let game: Int
        /// Moves played in the game before the puzzle's position, but for one more: `slip`.
        let ply: Int
        /// The move, as `MoveText`, that led to the position. Often not the one the game went on with.
        let slip: String
        let white: String
        let black: String
    }

    let variant: String
    /// As a `Setup` writes them: `Position(variant, white:black:sideToMove:)` reads them back.
    let position: Pieces
    let sideToMove: String
    /// Always "mate": the app also reads "material", which 2.0's first puzzles were.
    let goal: String
    /// How many moves the solver makes.
    let mateIn: Int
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

    static func record(_ puzzle: Puzzle, from source: PuzzleRecord.Source) -> PuzzleRecord {
        let game = puzzle.game
        let variant = game.variant
        let traits = puzzle.traits
        return PuzzleRecord(
            variant: variant.id.rawValue,
            position: .init(
                white: setup(game.position, .white, variant), black: setup(game.position, .black, variant)),
            sideToMove: game.sideToMove == .white ? "white" : "black",
            goal: "mate",
            mateIn: puzzle.mateIn,
            solution: notation(puzzle),
            solutionMoves: puzzle.line.map { MoveText.text(for: $0, in: variant) },
            difficulty: .init(
                choices: traits.choices, tries: traits.tries, defences: traits.defences,
                keyChecks: traits.keyChecks, keyTakes: traits.keyTakes, keyPiece: String(traits.keyPiece),
                keyIsOffered: traits.keyIsOffered, quietMoves: traits.quietMoves,
                sacrifices: traits.sacrifices, lead: traits.lead,
                defenderMaterial: traits.defenderMaterial),
            source: source)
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
    static func drawing(of record: PuzzleRecord, number: Int) -> String {
        guard let variant = Variant.withID(Variant.ID(rawValue: record.variant)) else { return "" }
        let board = variant.board
        let position = Position(variant, white: record.position.white, black: record.position.black)
        var tokens: [Int: [Int: String]] = [:]
        for cell in board.allCells {
            let tile = board.coordinate(of: cell)
            let token = position[cell].map { piece -> String in
                let letter = String(variant.kind(withID: piece.kind)?.letter ?? "?")
                return piece.side == .white ? letter : letter.lowercased()
            } ?? "·"
            tokens[2 * tile.r + tile.q, default: [:]][board.file(of: cell)] = token
        }
        let lines = tokens.keys.sorted(by: >).map { row in
            (0..<board.files.count).map { tokens[row]?[$0] ?? " " }.joined(separator: "  ")
        }
        let files = board.files.map(String.init).joined(separator: "  ")

        let source = record.source
        let traits = record.difficulty
        let key = [
            traits.keyChecks ? "a check" : "no check", traits.keyTakes > 0 ? "takes \(traits.keyTakes)" : nil,
            traits.keyIsOffered ? "can be taken" : nil,
            traits.sacrifices > 0 ? "\(traits.sacrifices) given up" : nil,
            traits.quietMoves > 0 ? "\(traits.quietMoves) quiet" : nil,
        ].compactMap { $0 }.joined(separator: ", ")
        return """
            #\(number) \(record.variant): \(record.sideToMove.capitalized) to mate in \(record.mateIn). \
            First move: \(key). \(traits.choices) moves, \(traits.tries) other checks, \
            material \(traits.lead >= 0 ? "+" : "")\(traits.lead). \
            Game \(source.game) (\(source.white) v \(source.black)), move \(source.ply / 2 + 1).
            \((lines + ["", files]).map { "    " + $0 }.joined(separator: "\n"))
            White: \(record.position.white)
            Black: \(record.position.black)
            Solution: \(record.solution.joined(separator: " "))
            """
    }
}
