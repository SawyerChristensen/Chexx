import HexChessCore

/// The move format of 1.x: a variant byte, then two bytes for each move, from and to. A promotion
/// adds 91 to 94 to the second byte.
///
/// Still written, not just read: the other player of an online or iMessage game may be on 1.x, and
/// the Cloud Functions read it. Only Gliński's game fits, because tile numbers stop at 90.
public enum HexPgnV1 {
    /// 1.x reserved 1, 10 and 11 for other games but never wrote them.
    static let glinskiByte: UInt8 = 0
    private static let promotionBase = 91
    private static let promotions: [PieceKind.ID] = [.queen, .rook, .bishop, .knight]
    private static let board = Variant.glinski.board

    /// Ignores a half-written last move, as 1.x does.
    public static func moves(from bytes: [UInt8]) throws(FormatError) -> [Move] {
        guard let variant = bytes.first else { return [] }
        guard variant == glinskiByte else { throw .unknownVariant("\(variant)") }

        var moves: [Move] = []
        var index = 1
        while index + 1 < bytes.count {
            let side: Side = moves.count.isMultiple(of: 2) ? .white : .black
            moves.append(try move(Int(bytes[index]), Int(bytes[index + 1]), by: side))
            index += 2
        }
        return moves
    }

    /// Always starts with the variant byte, even with no moves.
    public static func bytes(for moves: [Move]) throws(FormatError) -> [UInt8] {
        var bytes = [glinskiByte]
        for move in moves {
            var to = move.to.index
            if let promotion = move.promotion {
                guard let choice = promotions.firstIndex(of: promotion) else {
                    throw .unreadableMove("\(move)")
                }
                to += promotionBase + choice
            }
            bytes += [UInt8(move.from.index), UInt8(to)]
        }
        return bytes
    }

    /// One move from its two bytes. The side tells promotions apart.
    static func move(_ from: Int, _ to: Int, by side: Side) throws(FormatError) -> Move {
        guard from < board.cellCount else { throw .unreadableMove("\(from) \(to)") }
        let origin = Cell(index: from)
        if to < promotionBase { return Move(from: origin, to: Cell(index: to)) }

        // The bytes for different pieces overlap, but only one of them names a tile this side can
        // promote on: those are at least six apart.
        for (choice, kind) in promotions.enumerated() {
            let tile = to - promotionBase - choice
            guard tile >= 0, tile < board.cellCount else { continue }
            let cell = Cell(index: tile)
            if isEndOfFile(cell, for: side) { return Move(from: origin, to: cell, promotion: kind) }
        }
        throw .unreadableMove("\(from) \(to)")
    }

    private static func isEndOfFile(_ cell: Cell, for side: Side) -> Bool {
        let ahead: HexVector = side == .white ? .up : .down
        return board.cell(at: board.coordinate(of: cell) + ahead) == nil
    }
}
