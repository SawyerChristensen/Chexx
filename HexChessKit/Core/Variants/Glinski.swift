extension Variant {
    /// Władysław Gliński's hexagonal chess, 1936.
    public static let glinski = Variant(
        id: "glinski",
        rulesRevision: 2,
        board: .hexagon(side: 6, files: "abcdefghikl"),
        pieces: [.pawn(.glinski), .knight, .bishop, .rook, .queen, .king],
        setup: Setup(
            "Pb1 Pc2 Pd3 Pe4 Pf5 Pg4 Ph3 Pi2 Pk1 Rc1 Nd1 Qe1 Bf1 Bf2 Bf3 Kg1 Nh1 Ri1",
            black: .flipped),
        promotion: PromotionRule(zone: .endOfFile, choices: [.queen, .rook, .bishop, .knight]),
        draws: .standard,
        scoring: Scoring(stalemate: 0.75))
}

extension PawnMovement {
    public static let glinski = PawnMovement(
        pushes: [.up],
        captures: [.upLeft, .upRight],
        longPushes: [
            "b1": 2, "c2": 2, "d3": 2, "e4": 2, "f5": 2, "g4": 2, "h3": 2, "i2": 2, "k1": 2,
        ],
        enPassant: true)
}
