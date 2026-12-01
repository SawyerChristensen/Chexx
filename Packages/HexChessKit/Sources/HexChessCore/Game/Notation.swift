extension MoveRecord {
    init(_ undo: Board.Undo, checkers: [Cell], isMate: Bool, variant: Variant) {
        move = undo.move
        piece = Piece(code: undo.moved)!
        captured = Piece(code: undo.captured)
        capturedOn = undo.captured == 0 ? nil : Cell(raw: undo.capturedOn)
        self.checkers = checkers
        isCheckmate = isMate
        notation = Self.notation(
            move, piece, captures: undo.captured != 0, check: !checkers.isEmpty, mate: isMate, variant)
    }

    /// Two pieces able to reach the same tile are not told apart, as in 1.x.
    private static func notation(
        _ move: Move, _ piece: Piece, captures: Bool, check: Bool, mate: Bool, _ variant: Variant
    ) -> String {
        let board = variant.board
        var text = ""
        if !variant.rules.isPawn[Int(piece.code)] {
            text.append(variant.letter(of: piece.kind))
        } else if captures {
            text.append(board.files[board.file(of: move.from)])
        }
        if captures { text.append("x") }
        text += board.name(of: move.to)
        if let promotion = move.promotion { text += "=\(variant.letter(of: promotion))" }
        if mate { text += "#" } else if check { text += "+" }
        return text
    }
}

extension Variant {
    func letter(of kind: PieceKind.ID) -> Character {
        pieces.first { $0.id == kind }?.letter ?? "?"
    }
}
