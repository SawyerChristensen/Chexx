extension Variant {
    /// Dave McCooey and Richard Honeycutt's hexagonal chess, 1978–79: Gliński's board and pieces,
    /// seven pawns a side that capture like bishops, and stalemate a draw.
    ///
    /// The setup is the one Wikipedia's diagram of the game is drawn from
    /// (commons.wikimedia.org, File:McCooey_chess_setup.svg). Its en passant example, a pawn on d5
    /// taking one that went from e8 to e6, is in `McCooeyTests` (`Tests/Core`).
    public static let mccooey = Variant(
        id: "mccooey",
        rulesRevision: 1,
        board: .hexagon(side: 6, files: "abcdefghikl"),
        pieces: [.pawn(.mccooey), .knight, .bishop, .rook, .queen, .king],
        setup: Setup(
            "Pc1 Pd2 Pe3 Pf4 Pg3 Ph2 Pi1 Rd1 Qe1 Bf1 Bf2 Bf3 Ne2 Kg1 Ng2 Rh1",
            black: .flipped),
        promotion: PromotionRule(zone: .endOfFile, choices: [.queen, .rook, .bishop, .knight]),
        draws: .standard,
        scoring: Scoring(stalemate: 0.5))
}

extension PawnMovement {
    /// One step up its file, and captures one step along either forward diagonal, as a bishop
    /// would. Every pawn but the centre one may push two from where it starts.
    public static let mccooey = PawnMovement(
        pushes: [.up],
        captures: [.up + .upLeft, .up + .upRight],
        longPushes: ["c1": 2, "d2": 2, "e3": 2, "g3": 2, "h2": 2, "i1": 2],
        enPassant: true)
}
