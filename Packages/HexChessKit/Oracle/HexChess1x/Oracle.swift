//  The HexChess 1.x rules and CPU, frozen at tag `v1-final`.
//
//  Not shipped. Two things use it: the tests, to check that the new rules differ from 1.x only in
//  the ways listed in `OracleTests`, and `hexchess match`, to check that the new CPU is stronger.
//  The other files in this folder are 1.x verbatim, minus SpriteKit and file access. Do not improve
//  them; a fixed oracle is not an oracle.

import Foundation

/// 1.x behind plain integers, so its type names never meet the new ones. Cells are 0...90 in
/// HexPgn order.
public struct Oracle: Sendable {
    public struct Ply: Hashable, Sendable {
        public let from: Int
        public let to: Int
        /// "queen", "rook", "bishop", "knight", or nil.
        public let promotion: String?

        public init(from: Int, to: Int, promotion: String? = nil) {
            self.from = from
            self.to = to
            self.promotion = promotion
        }
    }

    public enum CPU: String, Sendable, CaseIterable {
        case easy, medium, hard, extraHard
    }

    var state: GameState

    public init() { state = GameState() }

    /// A position resumed the way 1.x resumes one.
    public init(replaying hexPgn: [UInt8]) {
        var blank = GameState()
        state = blank.HexPgnToGameState(pgn: hexPgn)
    }

    public var hexPgn: [UInt8] { state.HexPgn }
    public var whiteToMove: Bool { state.currentPlayer == .white }

    /// 91 characters: "." or a piece letter, upper case for White.
    public var board: String {
        let letters: [PieceType: String] = [.pawn: "p", .knight: "n", .bishop: "b", .rook: "r", .queen: "q", .king: "k"]
        return state.board.map { piece in
            guard let piece, let letter = letters[piece.type] else { return "." }
            return piece.color == .white ? letter.uppercased() : letter
        }.joined()
    }

    public func legalMoves() -> [Ply] {
        var state = state
        var plies: [Ply] = []
        for from in 0..<GameState.tileCount {
            guard let piece = state.board[from], piece.color == state.currentPlayer else { continue }
            let origin = Self.square(from)
            for to in MoveGenerator.validMoves(for: piece.color, type: piece.type, at: origin, in: &state) {
                let lastRow = piece.color == .white ? state.rowCount(forCol: to.col) - 1 : 0
                if piece.type == .pawn && to.row == lastRow {
                    plies += PieceType.promotionChoices.map { Ply(from: from, to: to.boardIndex, promotion: $0.rawValue) }
                } else {
                    plies.append(Ply(from: from, to: to.boardIndex))
                }
            }
        }
        return plies
    }

    /// Plays a move through `GameSession.apply`, the path the app uses.
    @MainActor
    public mutating func play(_ ply: Ply) {
        let session = GameSession(state: state)
        session.apply(Self.move(ply), promoteTo: ply.promotion.flatMap(PieceType.init))
        state = session.state
    }

    /// The 1.x CPU's reply, on a fresh cache.
    public func cpuMove(_ level: CPU) -> Ply? {
        let difficulty: CPUDifficulty = switch level {
        case .easy: .easy
        case .medium: .medium
        case .hard: .hard
        case .extraHard: .extraHard
        }
        var state = state
        guard let move = GameCPU(difficulty: difficulty).findMove(gameState: &state) else { return nil }
        // 1.x always auto-queens when a promotion arrives without a piece.
        return Ply(from: move.from.boardIndex, to: move.to.boardIndex, promotion: move.promotion?.rawValue)
    }

    static func square(_ index: Int) -> Square {
        var row = index
        for (col, size) in GameState.columnSizes.enumerated() {
            if row < size { return Square(col: col, row: row) }
            row -= size
        }
        preconditionFailure("\(index) is not a Glinski cell")
    }

    static func move(_ ply: Ply) -> Move {
        Move(from: square(ply.from), to: square(ply.to), promotion: ply.promotion.flatMap(PieceType.init))
    }
}
