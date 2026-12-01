//
//  GameState.swift
//  HexChess
//
//  Created by Sawyer Christensen on 6/29/24.
//

import SpriteKit

public struct MoveUndoInfo { //for simulating moves in advance with makeMove/unmakeMove
    public let from: Square
    public let to: Square
    public let movingPiece: Piece?
    public let capturedPiece: Piece?
    /// The pawn an en passant capture removed, and the square it stood on — both nil for every
    /// other kind of move.
    public let enPassantCaptured: Piece?
    public let enPassantCapturedSquare: Square?
    public let previousZobristHash: UInt64
}

/// `Sendable`: a value copy of the position is taken on the main thread and searched on
/// `CPUSearchExecutor`'s thread (see `GameScene.startCPUTurnIfNeeded`), so it crosses a thread
/// boundary by design. Phases 2–3 gave `Square`, `Move`, `PieceColor` and `PieceType` explicit
/// conformances but missed this one and `Piece`, so the most important hand-off in the app was
/// the one the compiler was not checking. Verified, not asserted: this module is in the Swift 6
/// language mode, so the conformance fails to compile if any stored property is not Sendable.
public struct GameState: Codable, Sendable {
    public var currentPlayer: PieceColor
    public var gameStatus: String // "ongoing" or "ended" //can probably change this into a bool "isOngoing" later
    public var board: [Piece?] // flat array of 91 hex tiles (column-major), indexed via boardIndex(col:row:)

    // Number of rows in each of the 11 columns (a hex board isn't a uniform grid)
    public static let columnSizes = [6, 7, 8, 9, 10, 11, 10, 9, 8, 7, 6]

    // Cumulative offset of each column's first row within the flat `board` array
    public static let columnOffsets: [Int] = {
        var offsets: [Int] = []
        var running = 0
        for size in columnSizes {
            offsets.append(running)
            running += size
        }
        return offsets
    }()

    // Total number of hex tiles on the board (91 for Glinski's hexchess)
    public static let tileCount = columnSizes.reduce(0, +)

    public static func boardIndex(col: Int, row: Int) -> Int {
        columnOffsets[col] + row
    }

    public func rowCount(forCol col: Int) -> Int {
        GameState.columnSizes[col]
    }

    /// The raw (column, row) accessor. Kept alongside the `Square` subscript because the move
    /// generators compute neighbouring coordinates arithmetically and would otherwise only wrap
    /// and unwrap a `Square` to do it.
    public subscript(col: Int, row: Int) -> Piece? {
        get { board[GameState.boardIndex(col: col, row: row)] }
        set { board[GameState.boardIndex(col: col, row: row)] = newValue }
    }

    public subscript(square: Square) -> Piece? {
        get { board[square.boardIndex] }
        set { board[square.boardIndex] = newValue }
    }

    public var whiteKingPosition: Square
    public var blackKingPosition: Square
    
    public var variant: String = "Glinski's"
    public var HexPgn: [UInt8] = []

    // Running material totals, kept in sync by makeMove/unmakeMove so evaluation doesn't need to rescan the board
    public var whiteMaterial: Int = 0
    public var blackMaterial: Int = 0

    // Per-game achievement counters. Unlike material/slider/zobrist (recomputed from the board on
    // load), these cannot be derived from a final position, so they are persisted in CodingKeys.
    public var whitePromotionCount: Int = 0
    public var blackPromotionCount: Int = 0
    public var whiteTimesPutInCheck: Int = 0
    public var blackTimesPutInCheck: Int = 0

    /// Flat board indices (`GameState.boardIndex(col:row:)`) a piece has moved onto this game, by
    /// either player. Starting squares are deliberately not pre-seeded: a tile counts as visited
    /// only once something moves onto it. Backs the Hexplorer achievement.
    public var visitedTileIndices: Set<Int> = []

    /// Plies since the last capture or pawn move, for the 50-move rule. Counted in plies, so the
    /// rule triggers at 100 — fifty moves by each player.
    public var halfmoveClock: Int = 0

    /// Repetition keys of the positions reached this game, for threefold repetition.
    ///
    /// Truncated alongside `halfmoveClock` on a capture or pawn move: those are irreversible, so no
    /// position from before one can ever recur, and keeping earlier entries would only risk false
    /// positives while growing without bound.
    public var positionHistory: [UInt64] = []

    /// The colour the CPU plays in a single-player game (.black unless the player chose to play
    /// Black). Persisted with the save so a resumed game keeps the side it was started with; it is
    /// meaningless (and left at the default) in pass-and-play and online games.
    public var cpuColor: PieceColor = .black

    // Running counts of sliding pieces (rook/bishop/queen), kept in sync by makeMove/unmakeMove so
    // check detection can cheaply skip ray scans for piece types an opponent no longer has
    public var whiteSliderCount: Int = 0
    public var blackSliderCount: Int = 0

    // Zobrist hash of the current piece placement, kept in sync by makeMove/unmakeMove so GameCPU
    // can key a transposition table without rehashing the whole board at every search node
    public var zobristHash: UInt64 = 0

    // Column/row of the single pawn currently flagged as an en passant target (if any), kept in
    // sync by finalizeMove/resetEnPassant so clearing the flag doesn't require scanning the whole board
    public var enPassantSquare: Square? = nil

    public init() {
        // Initialize the board with nils (empty positions)
        board = Array(repeating: nil, count: GameState.tileCount)

        // Set initial game metadata
        currentPlayer = .white
        gameStatus = "ongoing"
        whiteKingPosition = "g1"
        blackKingPosition = "g10"
        HexPgn = []
        
        if variant == "Glinski's" {
            HexPgn.append(00)
        } else if variant == "Mathewson's" {
            HexPgn.append(01)
        } else if variant == "McCooey's" {
            HexPgn.append(10)
        } else if variant == "Christensen's" {
            HexPgn.append(11)
        }
        
        // Set initial pieces on the board
        setInitialPiecePositions() //could maybe be incorporated into the if else

        (whiteMaterial, blackMaterial) = GameState.computeMaterial(for: board)
        (whiteSliderCount, blackSliderCount) = GameState.computeSliderCounts(for: board)
        zobristHash = GameState.computeZobristHash(for: board)
        enPassantSquare = nil
    }

    private enum CodingKeys: String, CodingKey {
        case currentPlayer, gameStatus, board, whiteKingPosition, blackKingPosition, variant, HexPgn, whiteMaterial, blackMaterial
        case whitePromotionCount, blackPromotionCount, whiteTimesPutInCheck, blackTimesPutInCheck, visitedTileIndices
        case halfmoveClock, positionHistory, cpuColor
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        currentPlayer = try container.decode(PieceColor.self, forKey: .currentPlayer)
        gameStatus = try container.decode(String.self, forKey: .gameStatus)
        board = try container.decode([Piece?].self, forKey: .board)
        whiteKingPosition = try container.decode(Square.self, forKey: .whiteKingPosition)
        blackKingPosition = try container.decode(Square.self, forKey: .blackKingPosition)
        variant = try container.decodeIfPresent(String.self, forKey: .variant) ?? "Glinski's"
        HexPgn = try container.decodeIfPresent([UInt8].self, forKey: .HexPgn) ?? []

        // decodeIfPresent throughout: a game saved before these counters existed must still load.
        whitePromotionCount = try container.decodeIfPresent(Int.self, forKey: .whitePromotionCount) ?? 0
        blackPromotionCount = try container.decodeIfPresent(Int.self, forKey: .blackPromotionCount) ?? 0
        whiteTimesPutInCheck = try container.decodeIfPresent(Int.self, forKey: .whiteTimesPutInCheck) ?? 0
        blackTimesPutInCheck = try container.decodeIfPresent(Int.self, forKey: .blackTimesPutInCheck) ?? 0
        visitedTileIndices = try container.decodeIfPresent(Set<Int>.self, forKey: .visitedTileIndices) ?? []
        halfmoveClock = try container.decodeIfPresent(Int.self, forKey: .halfmoveClock) ?? 0
        positionHistory = try container.decodeIfPresent([UInt64].self, forKey: .positionHistory) ?? []
        cpuColor = try container.decodeIfPresent(PieceColor.self, forKey: .cpuColor) ?? .black

        // Recompute from the decoded board rather than trusting persisted totals, so saves from
        // before material tracking was added (or any drift) always resolve to a correct value
        (whiteMaterial, blackMaterial) = GameState.computeMaterial(for: board)
        (whiteSliderCount, blackSliderCount) = GameState.computeSliderCounts(for: board)
        zobristHash = GameState.computeZobristHash(for: board)
        enPassantSquare = GameState.computeEnPassantTarget(for: board)
    }

    // A saved game can only ever have at most one pawn flagged as an en passant target at a time
    // (the flag is cleared after the opponent's single response turn), so recomputing it on load
    // is a one-time scan rather than an ongoing cost
    private static func computeEnPassantTarget(for board: [Piece?]) -> Square? {
        for col in 0..<columnSizes.count {
            for row in 0..<columnSizes[col] {
                if board[boardIndex(col: col, row: row)]?.isEnPassantTarget == true {
                    return Square(col: col, row: row)
                }
            }
        }
        return nil
    }

    private static func computeMaterial(for board: [Piece?]) -> (white: Int, black: Int) {
        var white = 0
        var black = 0
        for case let piece? in board {
            if piece.color == .white {
                white += piece.type.materialValue
            } else {
                black += piece.type.materialValue
            }
        }
        return (white, black)
    }

    // One random bitstring per (column, row, color, piece type) combination, generated once per
    // process launch. Board positions hash by XORing together the entries for their occupied
    // squares, so makeMove/unmakeMove can update the hash incrementally instead of rehashing everything.
    private static let zobristPieceTypeCount = 6
    private static let zobristTable: [[[UInt64]]] = {
        let columnCount = hexColumns.count
        let maxRowCount = 11
        return (0..<columnCount).map { _ in
            (0..<maxRowCount).map { _ in
                (0..<(zobristPieceTypeCount * 2)).map { _ in UInt64.random(in: UInt64.min...UInt64.max) }
            }
        }
    }()

    // XORed into a position's hash when it's black's turn to move, so the CPU's transposition
    // table can distinguish the same board with white vs. black to move
    public static let zobristBlackToMove: UInt64 = UInt64.random(in: UInt64.min...UInt64.max)

    private static func zobristPieceIndex(_ piece: Piece) -> Int {
        let typeOffset: Int
        switch piece.type {
        case .pawn: typeOffset = 0
        case .knight: typeOffset = 1
        case .bishop: typeOffset = 2
        case .rook: typeOffset = 3
        case .queen: typeOffset = 4
        case .king: typeOffset = 5
        }
        return (piece.color == .white ? 0 : zobristPieceTypeCount) + typeOffset
    }

    private static func zobristValue(at square: Square, piece: Piece) -> UInt64 {
        return zobristTable[square.col][square.row][zobristPieceIndex(piece)]
    }

    private static func computeZobristHash(for board: [Piece?]) -> UInt64 {
        var hash: UInt64 = 0
        for col in 0..<columnSizes.count {
            for row in 0..<columnSizes[col] {
                if let piece = board[boardIndex(col: col, row: row)] {
                    hash ^= zobristValue(at: Square(col: col, row: row), piece: piece)
                }
            }
        }
        return hash
    }

    private static func computeSliderCounts(for board: [Piece?]) -> (white: Int, black: Int) {
        var white = 0
        var black = 0
        for case let piece? in board where piece.type.isSlider {
            if piece.color == .white {
                white += 1
            } else {
                black += 1
            }
        }
        return (white, black)
    }

    private mutating func adjustMaterial(for color: PieceColor, by delta: Int) {
        if color == .white {
            whiteMaterial += delta
        } else {
            blackMaterial += delta
        }
    }

    private mutating func adjustSliderCount(for color: PieceColor, by delta: Int) {
        if color == .white {
            whiteSliderCount += delta
        } else {
            blackSliderCount += delta
        }
    }

    public func sliderCount(for color: PieceColor) -> Int {
        return color == .white ? whiteSliderCount : blackSliderCount
    }

    /// Recomputes the state derived from the board: the Zobrist hash, material totals and slider
    /// counts.
    ///
    /// These are maintained incrementally by `makeMove`/`unmakeMove`, which only the CPU search
    /// uses. Real moves go through `GameScene.finalizeMove`, which writes pieces through the board
    /// subscript — and the subscript maintains none of them, so they drifted from the board for the
    /// whole game. Only the two initialisers ever recomputed them.
    ///
    /// Cheap enough to call once per played move (a single pass over 91 tiles); the incremental
    /// path still exists because search does this thousands of times per second.
    public mutating func refreshDerivedState() {
        (whiteMaterial, blackMaterial) = GameState.computeMaterial(for: board)
        (whiteSliderCount, blackSliderCount) = GameState.computeSliderCounts(for: board)
        zobristHash = GameState.computeZobristHash(for: board)
    }

    public mutating func recordPromotion(for color: PieceColor) {
        if color == .white { whitePromotionCount += 1 } else { blackPromotionCount += 1 }
    }

    public func promotionCount(for color: PieceColor) -> Int {
        return color == .white ? whitePromotionCount : blackPromotionCount
    }

    public mutating func recordPutInCheck(_ color: PieceColor) {
        if color == .white { whiteTimesPutInCheck += 1 } else { blackTimesPutInCheck += 1 }
    }

    public func timesPutInCheck(_ color: PieceColor) -> Int {
        return color == .white ? whiteTimesPutInCheck : blackTimesPutInCheck
    }

    /// Turns taken so far, counting each player's move as one turn. HexPgn is a single variant
    /// byte followed by two bytes per move, so this is just its move count.
    public var turnCount: Int {
        return max(0, (HexPgn.count - 1) / 2)
    }

    /// Identifies the current position for repetition purposes: the piece-placement hash with the
    /// side to move folded in, since the same placement with the other player to move is a
    /// different position. Matches the key `GameCPU` uses for its transposition table.
    ///
    /// Only meaningful while `zobristHash` is current — see `refreshDerivedState()`.
    public var repetitionKey: UInt64 {
        return currentPlayer == .black ? zobristHash ^ GameState.zobristBlackToMove : zobristHash
    }

    /// Records the position reached after a move. Call *after* the side to move has been flipped,
    /// so the key describes whose turn it now is.
    ///
    /// A capture or pawn move is irreversible: it resets the 50-move counter and makes every
    /// earlier position unreachable, so the history is cleared rather than appended to.
    public mutating func recordPositionAfterMove(wasCapture: Bool, wasPawnMove: Bool) {
        if wasCapture || wasPawnMove {
            halfmoveClock = 0
            positionHistory.removeAll(keepingCapacity: true)
        } else {
            halfmoveClock += 1
        }
        positionHistory.append(repetitionKey)
    }

    /// How many times the current position has occurred this game.
    public func currentPositionRepetitionCount() -> Int {
        let key = repetitionKey
        return positionHistory.reduce(0) { $0 + ($1 == key ? 1 : 0) }
    }

    /// Fifty moves by each player with no capture and no pawn move.
    public var isFiftyMoveDraw: Bool {
        return halfmoveClock >= 100
    }

    /// The current position has now occurred three times.
    public var isThreefoldRepetition: Bool {
        return currentPositionRepetitionCount() >= 3
    }

    /// A stable key for `color`'s opening move, or nil if that side hasn't moved yet. Same HexPgn
    /// layout as `turnCount`: one variant byte, then two bytes per move, so White's first move sits
    /// at 1...2 and Black's at 3...4. Backs the Hexperimenter achievement.
    public func openingKey(for color: PieceColor) -> String? {
        let offset = color == .white ? 1 : 3
        guard HexPgn.count >= offset + 2 else { return nil }
        return "\(HexPgn[offset])-\(HexPgn[offset + 1])"
    }

    /// Pieces each side starts with in Glinski's: 9 pawns, 3 bishops, 2 rooks, 2 knights,
    /// 1 queen, 1 king. Kept next to `setInitialPiecePositions` so the two stay in sync —
    /// the Tactical Hexcellence achievement compares against it.
    public static let startingPieceCountPerSide = 18

    public mutating func setInitialPiecePositions() { //when enabling variants, this is private mutating func setGlinskisPiecePositions()
        let initialPositions: [(Square, Piece)] = [
            ("b7", Piece(color: .black, type: .pawn)),
            ("c7", Piece(color: .black, type: .pawn)),
            ("d7", Piece(color: .black, type: .pawn)),
            ("e7", Piece(color: .black, type: .pawn)),
            ("f7", Piece(color: .black, type: .pawn)),
            ("g7", Piece(color: .black, type: .pawn)),
            ("h7", Piece(color: .black, type: .pawn)),
            ("i7", Piece(color: .black, type: .pawn)),
            ("k7", Piece(color: .black, type: .pawn)),
            ("b1", Piece(color: .white, type: .pawn)),
            ("c2", Piece(color: .white, type: .pawn)),
            ("d3", Piece(color: .white, type: .pawn)),
            ("e4", Piece(color: .white, type: .pawn)),
            ("f5", Piece(color: .white, type: .pawn)),
            ("g4", Piece(color: .white, type: .pawn)),
            ("h3", Piece(color: .white, type: .pawn)),
            ("i2", Piece(color: .white, type: .pawn)),
            ("k1", Piece(color: .white, type: .pawn)),
            ("c8", Piece(color: .black, type: .rook)),
            ("i8", Piece(color: .black, type: .rook)),
            ("d9", Piece(color: .black, type: .knight)),
            ("e10", Piece(color: .black, type: .queen)),
            ("f11", Piece(color: .black, type: .bishop)),
            ("f10", Piece(color: .black, type: .bishop)),
            ("f9", Piece(color: .black, type: .bishop)),
            ("g10", Piece(color: .black, type: .king)),
            ("h9", Piece(color: .black, type: .knight)),
            ("c1", Piece(color: .white, type: .rook)),
            ("d1", Piece(color: .white, type: .knight)),
            ("e1", Piece(color: .white, type: .queen)),
            ("f1", Piece(color: .white, type: .bishop)),
            ("f2", Piece(color: .white, type: .bishop)),
            ("f3", Piece(color: .white, type: .bishop)),
            ("g1", Piece(color: .white, type: .king)),
            ("h1", Piece(color: .white, type: .knight)),
            ("i1", Piece(color: .white, type: .rook))
        ]
        
        for (square, piece) in initialPositions {
            self[square] = piece
        }
    }
/*
    public mutating func setInitialPiecePositions() { //for checkmate testing
        let initialPositions: [((Int, Int), Piece)] = [
            ((1, 1), Piece(color: .white, type: .pawn)),
            ((1, 4), Piece(color: .white, type: .pawn)),
            ((2, 5), Piece(color: .white, type: .king)),
            ((5, 8), Piece(color: .black, type: .king)),
            ((4, 0), Piece(color: .white, type: .rook)),
            //((5, 0), Piece(color: .white, type: .rook)),
            ((6, 0), Piece(color: .white, type: .rook)),
            ((7, 0), Piece(color: .white, type: .rook)),
            ((8, 0), Piece(color: .white, type: .rook)),
            //((9, 6), Piece(color: .white, type: .rook)),
            //((6, 2), Piece(color: .white, type: .pawn)),
            ((7, 0), Piece(color: .white, type: .knight)),
            ((7, 5), Piece(color: .white, type: .rook)),
            ((8, 4), Piece(color: .white, type: .rook)),
            ((9, 2), Piece(color: .white, type: .rook)),
        ]
        
        for ((col, row), piece) in initialPositions {
            self[col, row] = piece
        }
    }*/
/*
    public mutating func setInitialPiecePositions() { // for pawn promotion testing
        let initialPositions: [((Int, Int), Piece)] = [
            // White pawns ready to promote
            ((0, 3), Piece(color: .white, type: .pawn)),
            ((1, 4), Piece(color: .white, type: .pawn)),
            ((2, 5), Piece(color: .white, type: .pawn)),
            ((3, 6), Piece(color: .white, type: .pawn)),
            ((4, 7), Piece(color: .white, type: .pawn)),
            ((5, 8), Piece(color: .white, type: .pawn)),
            ((6, 7), Piece(color: .white, type: .pawn)),
            ((7, 6), Piece(color: .white, type: .pawn)),
            ((8, 5), Piece(color: .white, type: .pawn)),
            ((9, 4), Piece(color: .white, type: .pawn)),
            ((10, 3), Piece(color: .white, type: .pawn)),
            
            //the kings
            ((1, 3), Piece(color: .white, type: .king)),
            ((9, 3), Piece(color: .black, type: .king)),
            
            // Black pawns ready to promote
            ((0, 2), Piece(color: .black, type: .pawn)),
            ((1, 2), Piece(color: .black, type: .pawn)),
            ((2, 2), Piece(color: .black, type: .pawn)),
            ((3, 2), Piece(color: .black, type: .pawn)),
            ((4, 2), Piece(color: .black, type: .pawn)),
            ((5, 2), Piece(color: .black, type: .pawn)),
            ((6, 2), Piece(color: .black, type: .pawn)),
            ((7, 2), Piece(color: .black, type: .pawn)),
            ((8, 2), Piece(color: .black, type: .pawn)),
            ((9, 2), Piece(color: .black, type: .pawn)),
            ((10, 2), Piece(color: .black, type: .pawn)),
        ]
        
        for ((col, row), piece) in initialPositions {
            self[col, row] = piece
        }
    }*/

    /// Replays a decoded move onto the board: the one-way counterpart to `makeMove`, used when
    /// rebuilding a position from a HexPgn byte stream (`HexPgnToGameState`, `moveNotationHistory`).
    ///
    /// Unlike `makeMove` it keeps no undo information and does not maintain the Zobrist hash,
    /// material totals or slider counts — `refreshDerivedState()` recomputes those once the whole
    /// stream has been replayed.
    public mutating func movePiece(from: Square, to: Square, promotionPiece: Piece?) {
        var pieceToMove = self[from]

        if promotionPiece != nil {
            pieceToMove = promotionPiece
        }

        if pieceToMove?.type == .pawn { // remove the opening bonus if it moved
            pieceToMove?.hasMoved = true //this modifies the actual pawn's metadata

            //dont forget to remove enpassant!
            if abs(from.col - to.col) == 1 { //if the pawn is moving to another row
                if self[to] == nil { //and the destination is empty, then it must be capturing en passant
                    //remove the en passanted pawn, which sits one row behind the destination
                    self[to.offset(col: 0, row: pieceToMove?.color == .white ? -1 : 1)] = nil
                }
            }
        }

        self[from] = nil
        self[to] = pieceToMove

        // Update king position if necessary
        if pieceToMove?.type == .king, let color = pieceToMove?.color {
            if color == .white {
                whiteKingPosition = to
            } else {
                blackKingPosition = to
            }
        }
    }

    public mutating func makeMove(_ move: Move) -> MoveUndoInfo {
        makeMove(from: move.from, to: move.to, promotionType: move.promotion ?? .queen)
    }

    public mutating func makeMove(from: Square, to: Square, promotionType: PieceType = .queen) -> MoveUndoInfo {
        let movingPiece = self[from]
        let capturedPiece = self[to]
        let previousZobristHash = zobristHash

        // Update the board
        self[to] = movingPiece
        self[from] = nil

        var enPassantCaptured: Piece? = nil
        var enPassantCapturedSquare: Square? = nil

        if movingPiece?.type == .pawn {
            self[to]?.hasMoved = true
            if abs(from.row - to.row) == 2 { //the pawn skipped a tile on its first turn
                self[to]?.isEnPassantTarget = true //make it a target of en-passant
            }

            // En passant capture: pawn moves diagonally to an empty square
            if capturedPiece == nil && from.col != to.col {
                // The captured pawn sits one row behind the destination, from the mover's side.
                let behind = to.offset(col: 0, row: movingPiece?.color == .white ? -1 : 1)
                if behind.isOnBoard && self[behind]?.isEnPassantTarget == true {
                    enPassantCaptured = self[behind]
                    enPassantCapturedSquare = behind
                    self[behind] = nil
                }
            }

            // A pawn reaching the far edge of its column promotes.
            let promotionRow = movingPiece?.color == .white ? rowCount(forCol: to.col) - 1 : 0
            if to.row == promotionRow {
                self[to]?.type = promotionType
            }
        }

        // Update king's position if necessary
        if movingPiece?.type == .king, let color = movingPiece?.color {
            if color == .white {
                whiteKingPosition = to
            } else {
                blackKingPosition = to
            }
        }

        // Keep running material totals in sync with the board
        if let captured = capturedPiece {
            adjustMaterial(for: captured.color, by: -captured.type.materialValue)
            if captured.type.isSlider {
                adjustSliderCount(for: captured.color, by: -1)
            }
        }
        if let epCaptured = enPassantCaptured {
            adjustMaterial(for: epCaptured.color, by: -epCaptured.type.materialValue)
            // en passant always captures a pawn, never a slider
        }
        if let moving = movingPiece, moving.type == .pawn,
           let promotedType = self[to]?.type, promotedType != .pawn {
            adjustMaterial(for: moving.color, by: promotedType.materialValue - PieceType.pawn.materialValue)
            if promotedType.isSlider {
                adjustSliderCount(for: moving.color, by: 1)
            }
        }

        // Update the Zobrist hash for the squares that changed: the moving piece leaves its
        // origin, any captured piece (regular or en passant) leaves the board, and the moving
        // piece (possibly promoted) arrives at its destination
        if let moving = movingPiece {
            zobristHash ^= GameState.zobristValue(at: from, piece: moving)
        }
        if let captured = capturedPiece {
            zobristHash ^= GameState.zobristValue(at: to, piece: captured)
        }
        if let epCaptured = enPassantCaptured, let epSquare = enPassantCapturedSquare {
            zobristHash ^= GameState.zobristValue(at: epSquare, piece: epCaptured)
        }
        if let finalPiece = self[to] {
            zobristHash ^= GameState.zobristValue(at: to, piece: finalPiece)
        }

        return MoveUndoInfo(
            from: from,
            to: to,
            movingPiece: movingPiece,
            capturedPiece: capturedPiece,
            enPassantCaptured: enPassantCaptured,
            enPassantCapturedSquare: enPassantCapturedSquare,
            previousZobristHash: previousZobristHash
        )
    }

    /// Puts the board back exactly as `makeMove` found it.
    ///
    /// (There used to be an `unmakeMove(_:to:undoInfo:)` overload taking the notation strings
    /// too. It ignored both and called straight through to this one.)
    public mutating func unmakeMove(undoInfo: MoveUndoInfo) {
        // Reverse material/slider-count changes first, while the board still reflects any promotion that happened
        if let moving = undoInfo.movingPiece, moving.type == .pawn,
           let promotedType = self[undoInfo.to]?.type, promotedType != .pawn {
            adjustMaterial(for: moving.color, by: PieceType.pawn.materialValue - promotedType.materialValue)
            if promotedType.isSlider {
                adjustSliderCount(for: moving.color, by: -1)
            }
        }
        if let captured = undoInfo.capturedPiece {
            adjustMaterial(for: captured.color, by: captured.type.materialValue)
            if captured.type.isSlider {
                adjustSliderCount(for: captured.color, by: 1)
            }
        }
        if let epCaptured = undoInfo.enPassantCaptured {
            adjustMaterial(for: epCaptured.color, by: epCaptured.type.materialValue)
        }

        zobristHash = undoInfo.previousZobristHash

        // Restore the board
        self[undoInfo.from] = undoInfo.movingPiece
        self[undoInfo.to] = undoInfo.capturedPiece

        // Restore en passant captured piece
        if let epPiece = undoInfo.enPassantCaptured, let epSquare = undoInfo.enPassantCapturedSquare {
            self[epSquare] = epPiece
        }

        // Restore the king's position if necessary
        if let movingPiece = undoInfo.movingPiece, movingPiece.type == .king {
            if movingPiece.color == .white {
                whiteKingPosition = undoInfo.from
            } else {
                blackKingPosition = undoInfo.from
            }
        }
    }
    
    /// Appends a move to the HexPgn byte stream: one byte for where it came from, one for where
    /// it went plus the promotion offset that says what a pawn became.
    ///
    /// `Square.boardIndex` is the same arithmetic `positionStringToInt` did — the column's
    /// cumulative offset plus the 0-based row — so this no longer formats and reparses notation
    /// to get there. (`positionStringToInt`/`positionIntToString` stay as the codec for *decoding*
    /// a stream, where the bytes genuinely arrive as bytes.)
    public mutating func addMoveToHexPgn(from: Square, to: Square, promotionOffset: UInt8) {
        HexPgn.append(UInt8(from.boardIndex))
        HexPgn.append(UInt8(to.boardIndex) + promotionOffset)
        
        //print(HexPgn) //for testing
        /*
        for value in HexPgn {
            // Convert each UInt8 to a binary string with leading zeros
            let binaryString = String(value, radix: 2).leftPadded(toLength: 8, withPad: "0")
            print(binaryString)
        }*/
    }
    
    public func positionStringToInt(position: String) -> UInt8 {
        // Convert from and to positions to board indices
        guard let firstChar = position.first,
              let columnPos = hexColumnIndex(for: firstChar),
              var rowPos = Int(position.dropFirst()) else {
            return 0
        }

        rowPos -= 1 // Input String is not 0-indexed

        // Use the columnPos to fetch the corresponding offset
        let columnOffset = GameState.columnOffsets[columnPos]

        return UInt8(columnOffset + rowPos)
    }

    public func positionIntToString(index: UInt8) -> String {
        let columns = hexColumns

        var remainingIndex = index
        var columnPos = 0

        // Find the correct column based on the index range
        for (i, size) in GameState.columnSizes.enumerated() {
            if remainingIndex < size {
                columnPos = i
                break
            }
            remainingIndex -= UInt8(size)
        }
        
        // Hexagon names are not 0-indexed, unlike their Int representations
        let rowPos = remainingIndex + 1
        
        // Combine column letter and row number into position string
        let columnLetter = columns[columnPos]
        return "\(columnLetter)\(rowPos)"
    }

    /// SAN-like notation (piece letter, `x` capture, `=Q` promotion, `+`/`#`) for each half-move
    /// already recorded in `HexPgn`, in play order. Replays the moves on a private copy of
    /// `initial` (the real Glinski's opening position by default) so it never touches `self`'s own
    /// board — mirrors `HexPgnToGameState`'s decode loop, but also inspects what sat on the
    /// destination square before each move lands, which that loop doesn't need.
    public func moveNotationHistory(from initial: GameState = GameState()) -> [String] {
        guard HexPgn.count >= 1 else { return [] }

        var replay = initial
        var notations: [String] = []

        for i in stride(from: 1, to: HexPgn.count, by: 2) {
            guard i + 1 < HexPgn.count else { break }
            let fromIndex = HexPgn[i]
            let toIndex = HexPgn[i + 1]
            let mover: PieceColor = (((i - 1) / 2) % 2 == 0) ? .white : .black
            replay.currentPlayer = mover

            var adjustedIndex = UInt8(0)
            var promotionPiece: Piece?
            if toIndex >= 91 { // pawn getting promoted (90 is the highest normal board index)
                promotionPiece = replay.getPromotionPiece(for: mover == .white ? toIndex + 1 : toIndex)
                adjustedIndex = promotionPiece?.type.hexPgnPromotionOffset ?? 0
            }

            guard let from = Square(algebraic: replay.positionIntToString(index: fromIndex)),
                  let to = Square(algebraic: replay.positionIntToString(index: toIndex - adjustedIndex)) else { break }

            let movingPiece = replay[from]
            let capturedPiece = replay[to]
            // A pawn moving diagonally onto an empty square can only be an en passant capture.
            let isEnPassantCapture = movingPiece?.type == .pawn && capturedPiece == nil
                && from.col != to.col

            replay.movePiece(from: from, to: to, promotionPiece: promotionPiece)

            let opponent = mover.opponent
            replay.currentPlayer = opponent
            let suffix: String
            switch replay.status() {
            case .checkmate: suffix = "#"
            case .check:     suffix = "+"
            default:         suffix = ""
            }

            notations.append(GameState.sanString(
                pieceType: movingPiece?.type ?? .pawn,
                from: from,
                to: to,
                isCapture: capturedPiece != nil || isEnPassantCapture,
                promotion: promotionPiece?.type,
                suffix: suffix
            ))
        }

        return notations
    }

    // Piece-letter convention for notation only — Piece.type itself stays lowercase everywhere
    // else in the codebase.
    public static let notationPieceLetters: [PieceType: String] = [
        .knight: "N", .bishop: "B", .rook: "R", .queen: "Q", .king: "K"
    ]

    // Internal rather than private so tests can exercise the check/checkmate suffix mapping
    // directly, without needing to construct a full legal game to reach "#".
    public static func sanString(pieceType: PieceType, from: Square, to: Square, isCapture: Bool, promotion: PieceType?, suffix: String) -> String {
        var result = ""
        if pieceType == .pawn {
            if isCapture {
                result += "\(hexColumns[from.col])x"
            }
            result += to.algebraic
        } else {
            result += notationPieceLetters[pieceType] ?? ""
            if isCapture { result += "x" }
            result += to.algebraic
        }
        if let promotion, let letter = notationPieceLetters[promotion] {
            result += "=\(letter)"
        }
        result += suffix
        return result
    }


    public mutating func HexPgnToGameState(pgn: [UInt8]) -> GameState { //this assumes its operating on an blank gameState/new board
        guard pgn.count >= 1 else {
            //print("Invalid HexPgn: Not enough data")
            return self
        }
        
        self.HexPgn = pgn

        //let variant = pgn[0] //first uint8 is the variant identifier
        //print("Variant used: \(variant)") //0 means Glinkskis //rn thats default

        // Iterate through the remaining UInt8s in pairs (skipping the first one)
        for i in stride(from: 1, to: pgn.count, by: 2) {
            let fromIndex = pgn[i]
            let toIndex = pgn[i + 1]
            
            var adjustedIndex = UInt8(0)
            var promotionPiece: Piece?
            
            currentPlayer = (((i - 1) / 2) % 2 == 0) ? .white : .black
            
            if toIndex >= 91 { //pawn getting promoted! (90 is the highest normal index)
                if currentPlayer == .white {
                    promotionPiece = getPromotionPiece(for: toIndex + 1)
                } else {
                    promotionPiece = getPromotionPiece(for: toIndex)
                }
                
                adjustedIndex = promotionPiece?.type.hexPgnPromotionOffset ?? 0
            }

            guard let from = Square(algebraic: positionIntToString(index: fromIndex)),
                  let to = Square(algebraic: positionIntToString(index: toIndex - adjustedIndex)) else { continue }

            movePiece(from: from, to: to, promotionPiece: promotionPiece)
        }
        
        // Determine the current player's turn based on the number of moves
        let moveCount = (pgn.count - 1) / 2
        currentPlayer = (moveCount % 2 == 0) ? .white : .black

        //printGameState()
        
        return self
    }
    
    public func getPromotionPiece(for index: UInt8) -> Piece? { //helper function for HexPgnToGameState
        let queenPromotionIndexArray: [UInt8] = [91, 97, 104, 112, 121, 131, 142, 152, 161, 169, 176, 182]
        let rookPromotionIndexArray: [UInt8] = [92, 98, 105, 113, 122, 132, 143, 153, 162, 170, 177, 183]
        let bishopPromotionIndexArray: [UInt8] = [93, 99, 106, 114, 123, 133, 144, 154, 163, 171, 178, 184]
        let knightPromotionIndexArray: [UInt8] = [94, 100, 107, 115, 124, 134, 145, 155, 164, 172, 179, 185]
        
        if queenPromotionIndexArray.contains(index) {
            return Piece(color: currentPlayer, type: .queen)
        } else if rookPromotionIndexArray.contains(index) {
            return Piece(color: currentPlayer, type: .rook)
        } else if bishopPromotionIndexArray.contains(index) {
            return Piece(color: currentPlayer, type: .bishop)
        } else if knightPromotionIndexArray.contains(index) {
            return Piece(color: currentPlayer, type: .knight)
        }
        return nil
    }

    
    public func pieceAt(_ square: Square) -> Piece? {
        self[square]
    }

    public mutating func setPiece(_ piece: Piece?, at square: Square) {
        self[square] = piece
    }
    
    public func getPieces(for color: PieceColor) -> [Piece] {
        var pieces = [Piece]()

        for case let piece? in board where piece.color == color {
            pieces.append(piece)
        }

        return pieces
    }

    
    public func findCheckingPieces(kingSquare: Square, color: PieceColor) -> [Square] {
        var checkingPieces: [Square] = []
        let opponentColor = color.opponent
        
        // Rook and Queen threats (straight-line moves)
        let rookRays = MoveGenerator.rookMoves(color, at: kingSquare, in: self)
        for position in rookRays {
            if let piece = self[position],
               piece.color == opponentColor,
               (piece.type == .rook || piece.type == .queen) {
                checkingPieces.append(position)
            }
        }

        // Bishop and Queen threats (diagonal moves)
        let bishopRays = MoveGenerator.bishopMoves(color, at: kingSquare, in: self)
        for position in bishopRays {
            if let piece = self[position],
               piece.color == opponentColor,
               (piece.type == .bishop || piece.type == .queen) {
                checkingPieces.append(position)
            }
        }

        // Knight threats (L-shaped moves)
        let knightHops = MoveGenerator.knightMoves(color, at: kingSquare, in: self)
        for position in knightHops {
            if let piece = self[position],
               piece.color == opponentColor,
               piece.type == .knight {
                checkingPieces.append(position)
            }
        }

        // Pawn threats (single-step diagonal moves towards the king)
        let pawnDiagonals = MoveGenerator.pawnCaptures(color, at: kingSquare, in: self)
        for position in pawnDiagonals {
            if let piece = self[position],
               piece.color == opponentColor,
               piece.type == .pawn {
                checkingPieces.append(position)
            }
        }

        return checkingPieces
    }

    public mutating func hasLegalMovesForCurrentPlayer() -> Bool {
        for colIndex in 0..<GameState.columnSizes.count {
            for rowIndex in 0..<GameState.columnSizes[colIndex] {
                guard let piece = self[colIndex, rowIndex], piece.color == currentPlayer else { continue }
                let from = Square(col: colIndex, row: rowIndex)
                // Generate pseudo-legal moves first, then test each one for a legal move,
                // stopping as soon as we find one instead of filtering the whole list up front.
                let pseudoMoves = MoveGenerator.validMoves(for: piece.color, type: piece.type, at: from, in: &self, skipKingCheck: true)
                for move in pseudoMoves {
                    let undoInfo = makeMove(from: from, to: move)
                    let kingInCheck = MoveGenerator.isKingInCheck(for: piece.color, in: self)
                    unmakeMove(undoInfo: undoInfo)
                    if !kingInCheck {
                        return true
                    }
                }
            }
        }
        return false
    }
    
    /// How the position stands for the side whose turn it is.
    ///
    /// Replaces `isGameOver() -> (Bool, String)`. The Bool was always derivable from the String,
    /// and the String was sometimes a sentence ("check by g4, h5") that the caller took back apart
    /// to find the attacking squares. `GameStatus` carries the squares.
    ///
    /// `mutating` because the legal-move search plays and unplays each candidate move on `self`;
    /// the board is restored before this returns.
    public mutating func status() -> GameStatus {
        let kingSquare = currentPlayer == .white ? whiteKingPosition : blackKingPosition

        // 1) Check if the current player is in check
        let checkingPieces = findCheckingPieces(kingSquare: kingSquare, color: currentPlayer)
        let inCheck = !checkingPieces.isEmpty

        // 2) Check if there are any valid moves for the current player
        let hasLegalMoves = hasLegalMovesForCurrentPlayer()

        if inCheck {
            if !hasLegalMoves {
                return .checkmate
            }
            return .check(from: checkingPieces)
        } else if !hasLegalMoves {
            return .stalemate
        }

        // Checked only after checkmate and stalemate: a position that ends the game outright takes
        // precedence over a draw that happens to become available on the same move.
        if isThreefoldRepetition {
            return .threefoldRepetition
        }
        if isFiftyMoveDraw {
            return .fiftyMoveRule
        }

        return .ongoing  //the game can still be continued
    }

    public func printGameState() { //just for debugging
        print("********** CURRENT GAME STATE: **********")

        for colIndex in 0..<GameState.columnSizes.count {
            for rowIndex in 0..<GameState.columnSizes[colIndex] {
                let square = Square(col: colIndex, row: rowIndex)
                if let piece = self[square] {
                    print("Piece at \(square): \(piece.color.rawValue) \(piece.type.rawValue)")
                } else {
                    print("No piece at \(square)")
                }
            }
        }
    }
}

/// Serializes game-file writes so they can't outrace a delete issued after them.
///
/// `saveGameStateToFile` writes off the main thread while `deleteGameFile` removes the file
/// synchronously, and nothing ordered the two. `finalizeMove` does both in a single pass — every
/// move saves, and the game-over branch then deletes — so an in-flight save could land *after* the
/// delete and leave a finished game on disk, to be offered as a resumable game on next launch.
///
/// Chains each operation onto the previous one through a stored "tail" task rather than relying on
/// actor reentrancy: Swift makes no FIFO guarantee about the order suspended callers resume in, the
/// same reason `GameScene`'s `CPUSearchExecutor` chains explicitly instead of using a bare actor.
/// The lock only guards the tail pointer, so enqueuing is ordered by call order from any thread
/// while the file I/O itself still happens off the main thread.
public final class GameFileStore: @unchecked Sendable {
    public static let shared = GameFileStore()

    private let lock = NSLock()
    private var tail: Task<Void, Never>?

    private init() {}

    public func enqueue(_ work: @escaping @Sendable () -> Void) {
        lock.lock()
        let previous = tail
        tail = Task.detached(priority: .utility) {
            await previous?.value
            work()
        }
        lock.unlock()
    }

    /// Waits for everything enqueued so far. Tests use this to make saves deterministic; without it
    /// a save from one test can land in the middle of the next one.
    public func flush() async {
        await currentTail()?.value
    }

    /// Deliberately synchronous: taking an NSLock directly inside an async function is unavailable
    /// from asynchronous contexts and becomes an error under the Swift 6 language mode, so the
    /// locked read is kept in its own non-async function and only the `await` happens above.
    private func currentTail() -> Task<Void, Never>? {
        lock.lock()
        defer { lock.unlock() }
        return tail
    }
}

// hexPgn is a [UInt8] value copy, so encoding/writing it off the main thread is safe —
// no shared state with the live GameState is touched.
public func saveGameStateToFile(hexPgn: [UInt8], cpuColor: PieceColor? = nil, to filename: String) {
    GameFileStore.shared.enqueue {
        let saveData = HexPgnSaveData(date: Date(), hexPgn: hexPgn, cpuColor: cpuColor)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601 // Standard format for date

        if let encoded = try? encoder.encode(saveData) {
            let url = getDocumentsDirectory().appendingPathComponent(filename)
            do {
                try encoded.write(to: url)
                //print("HexPgn saved to \(url.path)")
            } catch {
                print("Failed to save HexPgn: \(error.localizedDescription)")
            }
        }
    }
}

public func loadGameStateFromFile(from filename: String) -> GameState? {
    let url = getDocumentsDirectory().appendingPathComponent(filename)
    if let data = try? Data(contentsOf: url) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let saveData = try? decoder.decode(HexPgnSaveData.self, from: data) {
            var gameState = GameState() // Initialize empty GameState
            gameState = gameState.HexPgnToGameState(pgn: saveData.hexPgn) // Rebuild from HexPgn
            gameState.cpuColor = saveData.cpuColor ?? .black
            //print("Game state loaded from \(url.path)")
            return gameState
        }
    }
    return nil
}

public func deleteGameFile(filename: String) {
    // Removed twice, deliberately. The immediate removal keeps this function synchronous, so
    // anything that checks for the file straight afterwards (e.g. whether to offer "continue")
    // still sees it gone. The queued removal then runs after any save already in flight, so a
    // late write can't resurrect the file.
    removeGameFileNow(filename: filename)
    GameFileStore.shared.enqueue {
        removeGameFileNow(filename: filename)
    }
}

private func removeGameFileNow(filename: String) {
    let url = getDocumentsDirectory().appendingPathComponent(filename)
    guard FileManager.default.fileExists(atPath: url.path) else { return }

    do {
        try FileManager.default.removeItem(at: url)
        //print("Successfully deleted game file: \(url.path)")
    } catch {
        print("Failed to delete game file: \(error.localizedDescription)")
    }
}

public func getDocumentsDirectory() -> URL {
    let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]

    // Under UI test, saved games live in a subfolder, so a test run can neither read nor
    // overwrite a real player's saves. Unchanged on a normal launch, where this is nil.
    guard let testFolder = AppEnvironment.saveDirectoryName else { return documents }

    let isolated = documents.appendingPathComponent(testFolder, isDirectory: true)
    try? FileManager.default.createDirectory(at: isolated, withIntermediateDirectories: true)
    return isolated
}

public extension String {
    public func leftPadded(toLength length: Int, withPad character: Character) -> String {
        let padding = String(repeating: character, count: max(0, length - self.count))
        return padding + self
    }
}

public struct HexPgnSaveData: Codable {
    public let date: Date
    public let hexPgn: [UInt8]
    public var cpuColor: PieceColor? = nil //single-player saves only; older saves lack it and were played against a Black CPU

    /// Spelled out because a memberwise initializer is internal, which left this public
    /// type impossible to construct from outside the framework.
    public init(date: Date, hexPgn: [UInt8], cpuColor: PieceColor? = nil) {
        self.date = date
        self.hexPgn = hexPgn
        self.cpuColor = cpuColor
    }
}
