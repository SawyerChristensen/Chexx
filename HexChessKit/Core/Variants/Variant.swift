/// A game: its board, its pieces, where they start, and how it ends.
///
/// To add a variant, add a file beside this one that declares it, like
/// `public static let glinski = Variant(` in `Glinski.swift`, and a string called `variant_` and its
/// id, its name, to HexChessUI's string catalog. The VariantCatalog plugin lists the file's variant
/// in `Variant.all` as Core builds, and the menu offers it. Nothing else names it: no `if variant ==`
/// anywhere. `VariantCatalogTests` holds every variant to that.
public struct Variant: Identifiable, Sendable {
    public struct ID: RawRepresentable, Hashable, Sendable, ExpressibleByStringLiteral {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(stringLiteral value: String) { rawValue = value }
    }

    /// Permanent: appears in saved games.
    public let id: ID
    /// Raised when a rule changes, so a saved game says which rules it was played under.
    public let rulesRevision: Int
    public let board: BoardShape
    public let pieces: [PieceKind]
    public let setup: Setup
    public let promotion: PromotionRule
    public let draws: DrawRules
    public let scoring: Scoring

    package let rules: Rules

    public init(
        id: ID, rulesRevision: Int, board: BoardShape, pieces: [PieceKind], setup: Setup,
        promotion: PromotionRule, draws: DrawRules, scoring: Scoring
    ) {
        self.id = id
        self.rulesRevision = rulesRevision
        self.board = board
        self.pieces = pieces
        self.setup = setup
        self.promotion = promotion
        self.draws = draws
        self.scoring = scoring
        rules = Rules(board: board, pieces: pieces, setup: setup, promotion: promotion, draws: draws)
    }
}

extension Variant {
    public func kind(withID id: PieceKind.ID) -> PieceKind? { pieces.first { $0.id == id } }

    // `all`, every variant in the app, is written by the VariantCatalog plugin.

    public static func withID(_ id: ID) -> Variant? { all.first { $0.id == id } }
}

/// Where the pieces start, as a list like `"Kg1 Qe1 Pb1"`.
public struct Setup: Sendable {
    public let white: String
    public let black: Mirror

    public init(_ white: String, black: Mirror) {
        self.white = white
        self.black = black
    }
}

/// Where pawns promote, and to what. The first choice is the usual one.
public struct PromotionRule: Sendable {
    public enum Zone: Sendable {
        /// Any tile a pawn cannot push on from.
        case endOfFile
        /// These tiles for White, mirrored for Black.
        case tiles([String])
    }

    public let zone: Zone
    public let choices: [PieceKind.ID]

    public init(zone: Zone, choices: [PieceKind.ID]) {
        self.zone = zone
        self.choices = choices
    }
}

public struct DrawRules: Sendable {
    /// Moves by each side without a capture or pawn move. Nil for no limit.
    public let quietMoveLimit: Int?
    /// How often a position may occur before the game is drawn. Nil for no limit.
    public let repetitionLimit: Int?

    public init(quietMoveLimit: Int?, repetitionLimit: Int?) {
        self.quietMoveLimit = quietMoveLimit
        self.repetitionLimit = repetitionLimit
    }

    public static let standard = DrawRules(quietMoveLimit: 50, repetitionLimit: 3)
}

public struct Scoring: Sendable {
    /// What the side that delivers stalemate scores. Its opponent scores the rest. Half is a draw.
    public let stalemate: Double

    public init(stalemate: Double) { self.stalemate = stalemate }
}
