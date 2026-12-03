import HexChessCore

extension Variant {
    /// Every variant in the app, then games that differ from Gliński's in every way a variant may,
    /// which are not for playing. A variant added to the app is tested with these by itself.
    public static let testVariants: [Variant] = Variant.all + [.bishopPawns, .large, .irregular]

    /// Pawns that capture like bishops, and never en passant.
    public static let bishopPawns = Variant(
        id: "test-bishop-pawns",
        rulesRevision: 1,
        board: .hexagon(side: 6, files: "abcdefghikl"),
        pieces: [
            .pawn(PawnMovement(
                pushes: [.up], captures: [.upLeft + .up, .upRight + .up],
                longPushes: PawnMovement.glinski.longPushes, enPassant: false)),
            .knight, .bishop, .rook, .queen, .king,
        ],
        setup: Variant.glinski.setup,
        promotion: PromotionRule(zone: .endOfFile, choices: [.queen, .knight]),
        draws: DrawRules(quietMoveLimit: nil, repetitionLimit: 2),
        scoring: Scoring(stalemate: 0.5))

    /// A 127-tile board, an invented piece, triple pushes, three-way pawns, and a rotated setup.
    public static let large = Variant(
        id: "test-large",
        rulesRevision: 1,
        board: .hexagon(side: 7, files: "abcdefghijklm"),
        pieces: [
            .pawn(PawnMovement(
                pushes: [.up, .upLeft, .upRight], captures: [.upLeft + .up, .upRight + .up],
                longPushes: ["d2": 3, "e3": 2, "f4": 3, "g5": 2, "h4": 3, "i3": 2, "j2": 3],
                enPassant: true)),
            .knight, .bishop, .rook, .queen, .king,
            // Runs forwards only, and jumps three tiles sideways.
            PieceKind(
                id: PieceKind.ID(rawValue: 9), name: "dragon", letter: "D", value: 6,
                movement: .steps(slides: [.up, .upLeft + .up], leaps: [.upRight * 3, .downLeft * 2])),
        ],
        setup: Setup(
            "Pd2 Pe3 Pf4 Pg5 Ph4 Pi3 Pj2 Kg1 Qf1 Rh1 Rd1 Be1 Bg2 Ni1 Nf2 Dg3 Dh2", black: .rotated),
        promotion: PromotionRule(zone: .tiles(["a7", "g13", "m7", "g12"]), choices: [.queen, .knight]),
        draws: .standard,
        scoring: Scoring(stalemate: 0.75))

    /// A board that is not a hexagon.
    public static let irregular = Variant(
        id: "test-irregular",
        rulesRevision: 1,
        board: BoardShape(
            coordinates: BoardShape.hexagon(side: 5, files: "abcdefghi").coordinates.filter {
                abs($0.q) < 4 || $0.r + $0.q / 2 == 0
            },
            files: "abcdefghi"),
        pieces: [.pawn(.init(
            pushes: [.up], captures: [.upLeft, .upRight], longPushes: ["d2": 2, "e3": 3, "f2": 2],
            enPassant: true)), .knight, .rook, .queen, .king],
        setup: Setup("Ke1 Qe2 Rd1 Nf1 Pd2 Pe3 Pf2", black: .flipped),
        promotion: PromotionRule(zone: .endOfFile, choices: [.queen]),
        draws: .standard,
        scoring: Scoring(stalemate: 0.5))
}
