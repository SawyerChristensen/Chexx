public enum Side: UInt8, CaseIterable, Hashable, Sendable {
    case white, black

    public var opponent: Side { self == .white ? .black : .white }
}

/// What a piece is and how it moves. A value, so a variant can invent one.
public struct PieceKind: Sendable {
    /// A number from 1 to 15. Two variants may use one number for different pieces.
    public struct ID: RawRepresentable, Hashable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }

        public static let pawn = ID(rawValue: 1)
        public static let knight = ID(rawValue: 2)
        public static let bishop = ID(rawValue: 3)
        public static let rook = ID(rawValue: 4)
        public static let queen = ID(rawValue: 5)
        public static let king = ID(rawValue: 6)
    }

    public let id: ID
    /// Permanent: names the piece's artwork and translation, and appears in saved games.
    public let name: String
    /// For setups and move notation.
    public let letter: Character
    /// In pawns. Ignored for a royal piece.
    public let value: Int
    /// The piece that must not be captured. Each side has exactly one.
    public let isRoyal: Bool
    public let movement: Movement

    public init(
        id: ID, name: String, letter: Character, value: Int, isRoyal: Bool = false, movement: Movement
    ) {
        self.id = id
        self.name = name
        self.letter = letter
        self.value = value
        self.isRoyal = isRoyal
        self.movement = movement
    }
}

/// A piece on the board.
public struct Piece: Hashable, Sendable {
    public let side: Side
    public let kind: PieceKind.ID

    public init(_ side: Side, _ kind: PieceKind.ID) {
        self.side = side
        self.kind = kind
    }
}

public enum Movement: Sendable {
    /// Slides go any distance until blocked; leaps go straight to their tile. Both capture.
    case steps(slides: [HexVector] = [], leaps: [HexVector] = [])
    case pawn(PawnMovement)
}

/// A pawn's moves, written from White's side. Black's are mirrored.
public struct PawnMovement: Sendable {
    /// Directions it may move in without capturing.
    public let pushes: [HexVector]
    /// Directions it captures in.
    public let captures: [HexVector]
    /// How far a pawn may push from these tiles, by White's names for them. One tile elsewhere.
    /// Belongs to the tile, not the pawn: in Gliński's game a pawn that captures its way onto
    /// another pawn's starting tile may still push two.
    public let longPushes: [String: Int]
    public let enPassant: Bool

    public init(pushes: [HexVector], captures: [HexVector], longPushes: [String: Int], enPassant: Bool) {
        self.pushes = pushes
        self.captures = captures
        self.longPushes = longPushes
        self.enPassant = enPassant
    }
}

// MARK: - The usual army

extension PieceKind {
    public static let knight = PieceKind(
        id: .knight, name: "knight", letter: "N", value: 3, movement: .steps(leaps: HexVector.knightJumps))
    public static let bishop = PieceKind(
        id: .bishop, name: "bishop", letter: "B", value: 3, movement: .steps(slides: HexVector.diagonals))
    public static let rook = PieceKind(
        id: .rook, name: "rook", letter: "R", value: 5, movement: .steps(slides: HexVector.orthogonals))
    public static let queen = PieceKind(
        id: .queen, name: "queen", letter: "Q", value: 9,
        movement: .steps(slides: HexVector.orthogonals + HexVector.diagonals))
    public static let king = PieceKind(
        id: .king, name: "king", letter: "K", value: 0, isRoyal: true,
        movement: .steps(leaps: HexVector.orthogonals + HexVector.diagonals))

    public static func pawn(_ movement: PawnMovement) -> PieceKind {
        PieceKind(id: .pawn, name: "pawn", letter: "P", value: 1, movement: .pawn(movement))
    }
}
