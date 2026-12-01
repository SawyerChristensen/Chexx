//
//  Domain.swift
//  HexChess
//
//  The typed domain model: who a piece belongs to, what it is, and (as of the second half of
//  Phase 2) where it sits. Introduced by Phase 2 of REFACTOR_PLAN.md, replacing the `String`
//  colours and types and the `(Int, Int)`/`"g10"` square pairing that preceded them.
//
//  Built into both the app and the HexChessMessages iMessage extension, like GameState.swift and
//  PieceRules.swift beside it.
//

import Foundation

/// Which side a piece belongs to.
///
/// The raw values are exactly the strings this was before Phase 2, so every `Codable` payload
/// already written to disk still decodes: `Piece.color` inside a saved `GameState`, and
/// `cpuColor` inside a `HexPgnSaveData` save file.
public enum PieceColor: String, Codable, Hashable, CaseIterable, Sendable {
    case white
    case black

    /// The other side. Replaces the `color == "white" ? "black" : "white"` ternary that was
    /// written out at roughly twenty call sites.
    public var opponent: PieceColor {
        self == .white ? .black : .white
    }
}

/// What a piece is.
///
/// Raw values are the pre-Phase-2 strings, for the same persistence reason as `PieceColor`.
///
/// The point of the enum is that `switch` over it is exhaustive. Every piece-type dispatch in the
/// rules used to end in a `default:` that returned no moves, so a mistyped `"knght"` produced a
/// legal position in which that piece simply had nowhere to go. There is no longer a spelling to
/// get wrong, and a new case would be a compile error at each dispatch instead.
public enum PieceType: String, Codable, Hashable, CaseIterable, Sendable {
    case pawn
    case knight
    case bishop
    case rook
    case queen
    case king

    /// Rook, bishop and queen — the pieces that move along a ray.
    ///
    /// Check detection skips its ray scans entirely once the opponent has none of these left,
    /// which is what `GameState.sliderCount(for:)` counts.
    public var isSlider: Bool {
        switch self {
        case .rook, .bishop, .queen:
            return true
        case .pawn, .knight, .king:
            return false
        }
    }

    /// Material score, used by `GameState`'s incremental material tracking and by `GameCPU`'s
    /// evaluation. Was the free function `pieceValue(_:)`.
    ///
    /// The king's 1000 is not a real valuation — it keeps a king in the material totals so a
    /// position that somehow loses one evaluates as catastrophic rather than merely down nine.
    public var materialValue: Int {
        switch self {
        case .king:   return 1000
        case .queen:  return 9
        case .rook:   return 5
        case .bishop: return 3
        case .knight: return 3
        case .pawn:   return 1
        }
    }

    /// The HexPgn destination-byte offset that marks a promotion to this piece.
    ///
    /// The encoding adds this to the destination tile index, so a promoting pawn's second byte
    /// says both where it landed and what it became. Nothing can promote to a pawn or a king,
    /// hence their zeroes — the same `0` the five hand-written `switch`es this replaces returned
    /// from their `default:` branches.
    ///
    /// White's promotion tile in column `i` is exactly one below Black's in column `i + 1`, which
    /// is why `GameState.getPromotionPiece` looks White's byte up plus one. See
    /// `HexPgnCharacterizationTests` for why that identity holds.
    public var hexPgnPromotionOffset: UInt8 {
        switch self {
        case .queen:  return 91
        case .rook:   return 92
        case .bishop: return 93
        case .knight: return 94
        case .pawn, .king: return 0
        }
    }

    /// What a pawn reaching the far edge may become, in the order the promotion window offers
    /// them. Also the order `GameCPU` generates promotions in, and the order the HexPgn
    /// promotion-offset tables are laid out in (queen 91, rook 92, bishop 93, knight 94).
    public static let promotionChoices: [PieceType] = [.queen, .rook, .bishop, .knight]
}

// `Sendable` because a `GameState` — which holds `[Piece?]` — is snapshotted on the main thread
// and handed to the CPU search on `CPUSearchExecutor`'s thread. A public struct gets no implicit
// conformance outside its module, so without this the hand-off is unchecked across that boundary.
// This module builds in the Swift 6 language mode, so the compiler verifies every stored property.
public struct Piece: Codable, Equatable, Sendable {
    public var color: PieceColor
    public var type: PieceType
    public var hasMoved: Bool = false // for pawns to check if they still have their opening two moves
    public var isEnPassantTarget: Bool = false //if pawns have moved two, it opens them up for temporary en passant capture!!

    /// Spelled out because a memberwise initialiser is internal, and this type is built from the
    /// app and from the iMessage extension, both outside this framework.
    public init(color: PieceColor, type: PieceType, hasMoved: Bool = false, isEnPassantTarget: Bool = false) {
        self.color = color
        self.type = type
        self.hasMoved = hasMoved
        self.isEnPassantTarget = isEnPassantTarget
    }
}

// MARK: - Notation

/// Glinski's eleven column letters. There is no `j`: the files run a–i, then k and l.
///
/// Lives here beside `Square`, which is the only thing that needs to turn an index into a letter;
/// it used to sit at the top of the old PieceRules.swift.
public let hexColumns = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "k", "l"]

/// O(1) column-letter lookup, replacing `hexColumns.firstIndex(of: String(letter))` linear scans
/// (which also allocated a throwaway single-character String on every call) throughout the
/// move-generation/search hot path.
public func hexColumnIndex(for letter: Character) -> Int? {
    switch letter {
    case "a": return 0
    case "b": return 1
    case "c": return 2
    case "d": return 3
    case "e": return 4
    case "f": return 5
    case "g": return 6
    case "h": return 7
    case "i": return 8
    case "k": return 9
    case "l": return 10
    default: return nil
    }
}

public func hexColumnIndex(for letter: some StringProtocol) -> Int? {
    guard letter.count == 1, let char = letter.first else { return nil }
    return hexColumnIndex(for: char)
}

// MARK: - Square

/// One tile of the board, as the column/row pair the rules actually compute with.
///
/// This replaces a pairing that used to run through the whole codebase: a `(Int, Int)` tuple for
/// the rules and the CPU search, an algebraic `String` like `"g10"` for everything else, and a
/// duplicate wrapper function for each generator to convert between them.
///
/// **Why `algebraic` is computed and not stored.** The search builds and compares millions of
/// squares per move. A stored `String` would put a retained heap allocation in every one and
/// would undo the "tuple fast path" those duplicate wrappers existed to protect. Two `Int`s make
/// `Square` exactly the size and triviality of the tuple it replaced, so the fast path is no
/// longer a path at all — it is the only representation, and notation appears solely at the edges
/// (HexPgn save files, SpriteKit node names, the move-history list).
public struct Square: Hashable, Sendable {
    public let col: Int
    public let row: Int

    public init(col: Int, row: Int) {
        self.col = col
        self.row = row
    }
}

public extension Square {
    /// Algebraic notation for this square, e.g. `"g10"`. Rows are 1-based in notation and 0-based
    /// in `row`.
    public var algebraic: String {
        "\(hexColumns[col])\(row + 1)"
    }

    /// Parses algebraic notation, or returns nil if the text is not a column letter followed by a
    /// row number.
    ///
    /// Deliberately does **not** check that the square exists on the board — `isOnBoard` does
    /// that separately — because the generators work by naming a neighbouring square and then
    /// rejecting it if it falls off the edge. This is the same leniency the old `parsePosition`
    /// had, and the generators depend on it.
    public init?(algebraic: String) {
        guard let letter = algebraic.first,
              let col = hexColumnIndex(for: letter),
              let row = Int(algebraic.dropFirst()) else { return nil }
        self.init(col: col, row: row - 1)
    }

    /// Whether this square exists. A hex board is not a rectangle: each of the eleven columns has
    /// its own row count, so a row index valid in one column can be off the board in another.
    public var isOnBoard: Bool {
        col >= 0 && col < GameState.columnSizes.count
            && row >= 0 && row < GameState.columnSizes[col]
    }

    /// This square's index into `GameState.board`, the flat 91-entry array.
    public var boardIndex: Int {
        GameState.boardIndex(col: col, row: row)
    }

    /// The square `dc` columns and `dr` rows away, without checking that it exists.
    public func offset(col dc: Int, row dr: Int) -> Square {
        Square(col: col + dc, row: row + dr)
    }
}

extension Square: ExpressibleByStringLiteral {
    /// Lets a fixed square be written as `"g10"` — in the starting position, in tests, in the
    /// achievement checks that ask whether a king reached the far corner.
    ///
    /// Only source literals reach this initialiser, so unparseable text here is a typo in the
    /// code rather than bad input, and trapping surfaces it on the first run. Strings that come
    /// from outside (a node name, a decoded save) go through `init?(algebraic:)` instead.
    public init(stringLiteral value: String) {
        guard let square = Square(algebraic: value) else {
            fatalError("\"\(value)\" is not a Glinski square")
        }
        self = square
    }
}

extension Square: Codable {
    /// Encoded as its algebraic string, so a `GameState`'s JSON is byte-for-byte what it was
    /// before `Square` existed: `"whiteKingPosition": "g1"`, not `{"col": 6, "row": 0}`. Saves
    /// written by shipped versions of the app keep loading.
    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let square = Square(algebraic: text) else {
            throw DecodingError.dataCorruptedError(
                in: try decoder.singleValueContainer(),
                debugDescription: "\"\(text)\" is not a Glinski square"
            )
        }
        self = square
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(algebraic)
    }
}

extension Square: CustomStringConvertible {
    /// So `"\(square)"` reads as `g10`, which is what every interpolation site wants.
    public var description: String { algebraic }
}

// MARK: - Move

/// A move: where from, where to, and what a promoting pawn becomes.
///
/// Replaces the `(start: String, destination: String, promotion: String?)` tuple the CPU returned
/// and the four loose `fromCol/fromRow/toCol/toRow` parameters that `makeMove` and the search's
/// own private move struct passed around.
public struct Move: Hashable, Sendable {
    public let from: Square
    public let to: Square
    /// What a promoting pawn becomes; nil for every other move.
    public let promotion: PieceType?

    public init(from: Square, to: Square, promotion: PieceType? = nil) {
        self.from = from
        self.to = to
        self.promotion = promotion
    }
}

extension Move: CustomStringConvertible {
    public var description: String {
        promotion.map { "\(from)\(to)=\($0.rawValue)" } ?? "\(from)\(to)"
    }
}
