import HexChessCore

/// What UI tests call things on the board. Never shown, and not translated.
enum BoardIdentifier {
    static let board = "board"
    /// For example "tile.f5".
    static func tile(_ name: String) -> String { "tile.\(name)" }
    /// For example "promotion.queen".
    static func promotion(_ kind: PieceKind) -> String { "promotion.\(kind.name)" }
}
