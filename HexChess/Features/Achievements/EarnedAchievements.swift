import HexChessCore

/// Which achievements a move or an ending earns, worked out from the game alone. 2.0's version of
/// `AchievementRules`, which reads 1.x's position and stays until online play moves over.
///
/// Pure functions, so every condition is testable without playing a game that earns it.
enum EarnedAchievements {
    /// Achievements earned by the move just played.
    ///
    /// - Parameters:
    ///   - game: the game after the move.
    ///   - players: who plays each side. Achievements go to the people here, never to the CPU.
    static func afterMove(_ record: MoveRecord, in game: Game, players: Players) -> [AchievementID] {
        let mover = record.piece.side
        let isRoyal = game.variant.kind(withID: record.piece.kind)?.isRoyal == true
        var earned: [AchievementID] = []

        if players[mover] == .person {
            if isRoyal && game.records.filter({ $0.piece.side == mover }).count == 1 {
                earned.append(.hexpectTheUnexpected)
            }
            if let promotion = record.move.promotion {
                earned.append(.hextraPower)
                if promotion == .knight { earned.append(.hexcalibur) }
            }
            if game.tally.promotions(by: mover) >= 3 { earned.append(.hexceptionalMorale) }
            // Every tile landed on at least once by the mover's own pieces (Sawyer, December 2026;
            // 1.x counted either side's).
            if tilesLanded(by: mover, in: game).count == game.board.cellCount { earned.append(.hexplorer) }
            // Fifty moves each.
            if game.records.count > 100 { earned.append(.hexhausted) }
            if record.isEnPassant { earned.append(.hexcuseMe) }
            // The last of the other side's bishops: three in Gliński's game, one on each colour.
            if record.captured?.kind == .bishop,
               !game.position.pieces(of: mover.opponent).contains(where: { $0.piece.kind == .bishop }) {
                earned.append(.hexcommunicated)
            }
            if hasMovedEveryPieceFromHome(mover, in: game) { earned.append(.hexodus) }
        }

        // Down to the two kings, whoever took the last piece: for everyone playing here.
        if record.captured != nil, game.position.pieces.count == 2, !players.localSides.isEmpty {
            earned.append(.hexistentialCrisis)
        }

        // The king all the way to where the other king started. Anyone's but the CPU's, so either
        // player of a pass-and-play game can earn it.
        if players[mover] != .cpu, isRoyal,
           record.move.to == Position(game.variant).royalCell(of: mover.opponent) {
            earned.append(.hexpedition)
        }
        return earned
    }

    /// Achievements earned by how the game ended, for the board alone. Those that depend on who
    /// was playing are `forWinning`.
    static func atEnd(_ outcome: Outcome, in game: Game, players: Players) -> [AchievementID] {
        guard let winner = outcome.winner else { return [] }
        let loser = winner.opponent
        let position = game.position
        let localUserWon = players[winner] == .person
        var earned: [AchievementID] = []

        switch outcome {
        case .checkmate:
            // Every one of these is for mating, so only for a winner here: the CPU or someone on
            // another device mating you earns you nothing (Sawyer, December 2026; 1.x gave
            // Hexterminator and Hextreme Measures to whoever was on the board).
            if localUserWon {
                // The loser down to a bare king.
                if position.pieces(of: loser).count == 1 { earned.append(.hexecutioner) }

                // The kings finished one tile from facing each other: there is a tile both could
                // step to, were it not for check.
                let winnerReach = kingReach(of: winner, in: position)
                let loserReach = kingReach(of: loser, in: position)
                if !winnerReach.isDisjoint(with: loserReach) { earned.append(.hextremeMeasures) }

                // Put in check three times along the way. Checkmate is not counted.
                if game.tally.timesInCheck(winner) >= 3 { earned.append(.greatHexcape) }
                // Every piece the winner started with is still on the board.
                if position.pieces(of: winner).count == Position(game.variant).pieces(of: winner).count {
                    earned.append(.tacticalHexcellence)
                }
            }

        case .stalemate:
            // For delivering it, whether the variant scores it as a win (Gliński's, at three
            // quarters) or a draw.
            if localUserWon { earned.append(.unHexcitingFinish) }

        case .quietMoveLimit, .repetition, .resignation, .agreement:
            // Nothing for how a game given up stood on the board: the winner did not finish it.
            break
        }
        return earned
    }

    /// Achievements for winning at all, which depend on who lost. A stalemate is a win where the
    /// variant scores it as one.
    static func forWinning(_ outcome: Outcome, in variant: Variant, players: Players) -> [AchievementID] {
        guard let winner = variant.winner(of: outcome), players[winner] == .person else { return [] }
        var earned: [AchievementID] = [.hexceptionalWin]
        switch players[winner.opponent] {
        case .cpu:
            if case .checkmate = outcome { earned.append(.hexMachina) }
        case .remote:
            // Online, whoever joins a game plays White and whoever made it Black: "Win a joined
            // game", or a game someone joined, which earns Friendly Hexchange when they join.
            earned.append(winner == .white ? .hexceededHexpectations : .friendlyHexchange)
        case .person:
            break
        }
        return earned
    }

    /// Achievements for winning a game against someone nearby, over Bluetooth, beyond those for
    /// winning at all.
    static func forWinningNearby(_ outcome: Outcome, in variant: Variant, players: Players) -> [AchievementID] {
        guard let winner = variant.winner(of: outcome), players[winner] == .person else { return [] }
        return [.closeHexcounters]
    }

    /// Days in a row the daily puzzle has been solved, today's included.
    static let sixthSenseStreak = 6

    /// Achievements for a streak of daily puzzles, as the day's is solved.
    static func forPuzzleStreak(_ days: Int) -> [AchievementID] {
        days >= sixthSenseStreak ? [.sixthSense] : []
    }

    /// Hexodus: every piece `side` began with has stepped off the tile it began on, none of them
    /// taken there first.
    static func hasMovedEveryPieceFromHome(_ side: Side, in game: Game) -> Bool {
        var home = startingTiles(of: side, in: game)
        for record in game.records {
            if record.piece.side == side {
                home.remove(record.move.from)
            } else if let taken = record.capturedOn, home.contains(taken) {
                return false
            }
        }
        return home.isEmpty
    }

    /// Hexplorer: the tiles `side`'s own pieces have landed on this game. A tile one of them began
    /// on counts only once one lands there; the other side's moves count for nothing.
    static func tilesLanded(by side: Side, in game: Game) -> Set<Cell> {
        Set(game.records.lazy.filter { $0.piece.side == side }.map(\.move.to))
    }

    /// Where `side`'s pieces stood as the game began, worked back from where they stand now, so
    /// that a game begun from any position is read right.
    private static func startingTiles(of side: Side, in game: Game) -> Set<Cell> {
        var tiles = Set(game.position.pieces(of: side).map { $0.cell })
        for record in game.records.reversed() {
            if record.piece.side == side {
                tiles.remove(record.move.to)
                tiles.insert(record.move.from)
            } else if let taken = record.capturedOn {
                tiles.insert(taken)
            }
        }
        return tiles
    }

    /// Names a side's first move, for Hexperimenter's count of different winning openings. The tile
    /// numbers are 1.x's, so openings counted by 1.x and by 2.0 are counted once.
    static func openingKey(of side: Side, in game: Game) -> String? {
        guard let first = game.records.first(where: { $0.piece.side == side }) else { return nil }
        return "\(first.move.from.index)-\(first.move.to.index)"
    }

    /// Where a side's king could step, were check no matter. Tiles its own pieces hold are not
    /// among them.
    private static func kingReach(of side: Side, in position: Position) -> Set<Cell> {
        guard let king = position.royalCell(of: side) else { return [] }
        return Set(position.reach(from: king))
    }
}
