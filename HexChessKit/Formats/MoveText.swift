import HexChessCore

/// Moves as text, such as "e4-e6" or "g9-g10=queen". Works for any variant, and does not depend on
/// which moves are legal, so fixing a rule cannot change what an old game says.
public enum MoveText {
    public static func text(for move: Move, in variant: Variant) -> String {
        let text = "\(variant.board.name(of: move.from))-\(variant.board.name(of: move.to))"
        guard let promotion = move.promotion,
              let kind = variant.pieces.first(where: { $0.id == promotion }) else { return text }
        return "\(text)=\(kind.name)"
    }

    public static func move(from text: String, in variant: Variant) throws(FormatError) -> Move {
        let parts = text.split(separator: "=", omittingEmptySubsequences: false)
        let tiles = parts[0].split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count <= 2, tiles.count == 2,
              let from = variant.board.cell(named: tiles[0]),
              let to = variant.board.cell(named: tiles[1]) else { throw .unreadableMove(text) }
        guard parts.count == 2 else { return Move(from: from, to: to) }
        guard let kind = variant.pieces.first(where: { $0.name == parts[1] }) else {
            throw .unreadableMove(text)
        }
        return Move(from: from, to: to, promotion: kind.id)
    }
}
