import HexChessCore

/// The `hexPgn` field of a 1.x online game's document: the 1.x bytes as an array of whole numbers,
/// empty until the first move. 1.x reads it, so it is permanent.
///
/// The Hex Chess server sends each move on its own, as the two numbers 1.x writes for it
/// (`docs/CLOUDFLARE_PLAN.md` §4.2): `pair(for:)` and `move(from:ply:)`.
public enum OnlineMoves {
    public static func moves(from field: [Int]) throws(FormatError) -> [Move] {
        var bytes: [UInt8] = []
        for number in field {
            guard let byte = UInt8(exactly: number) else { throw .unreadableMove("\(number)") }
            bytes.append(byte)
        }
        return try HexPgnV1.moves(from: bytes)
    }

    public static func field(for moves: [Move]) throws(FormatError) -> [Int] {
        try HexPgnV1.bytes(for: moves).map(Int.init)
    }

    /// One move as the server sends it: from and to, a promotion adding 91 to 94 to the second.
    public static func pair(for move: Move) throws(FormatError) -> [Int] {
        Array(try HexPgnV1.bytes(for: [move]).dropFirst().map(Int.init))
    }

    /// The move the server sent as the `ply`th of the game, counted from 0: White's when it is
    /// even.
    public static func move(from pair: [Int], ply: Int) throws(FormatError) -> Move {
        guard pair.count == 2, ply >= 0 else { throw .unreadableMove("\(pair)") }
        let side: Side = ply.isMultiple(of: 2) ? .white : .black
        guard (0...255).contains(pair[0]), (0...255).contains(pair[1]) else { throw .unreadableMove("\(pair)") }
        return try HexPgnV1.move(pair[0], pair[1], by: side)
    }
}
