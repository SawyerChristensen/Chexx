/// A piece packed into a byte: the kind in the low four bits, then one bit for Black. Zero is an
/// empty tile.
extension Piece {
    package init?(code: UInt8) {
        guard code != 0 else { return nil }
        self.init(code & 0x10 == 0 ? .white : .black, PieceKind.ID(rawValue: code & 0x0F))
    }

    package var code: UInt8 { kind.rawValue | side.rawValue << 4 }

    /// One more than the largest code.
    static let codeCount = 32
}

extension UInt8 {
    /// The side of a piece code, zero for White.
    @inline(__always) package var codeSide: Int { Int(self >> 4) }
    @inline(__always) package var codeKind: UInt8 { self & 0x0F }
}

/// Stands for "no tile" where a cell is stored as a byte.
let noCell = UInt8.max
