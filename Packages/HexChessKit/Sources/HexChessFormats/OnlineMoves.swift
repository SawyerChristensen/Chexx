import HexChessCore

/// The `hexPgn` field of an online game's document: the 1.x bytes as an array of whole numbers,
/// empty until the first move. 1.x and the Cloud Functions read it, so it is permanent.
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
}
