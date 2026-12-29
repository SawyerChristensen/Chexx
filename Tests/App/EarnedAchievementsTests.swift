import Foundation
import HexChessCore
import HexChessFormats
import XCTest
@testable import HexChess

/// 2.0's achievement conditions, held to what 1.x awarded in 200 recorded games, and to the rules
/// about who may earn what.
@MainActor
final class EarnedAchievementsTests: XCTestCase {
    private let glinski = Variant.glinski
    private let passAndPlay = Players(white: .person, black: .person)
    private let againstCPU = Players(white: .person, black: .cpu)

    // MARK: - The 200 games 1.x recorded

    /// What phase 0 recorded from 1.x for each game, playing both sides as the person here.
    private struct V1Game: Decodable {
        struct Earned: Decodable {
            let ply: Int
            let earned: [String]
        }

        let hexPgn: [UInt8]
        let status: String
        let winner: String?
        let openings: [String]
        let earnedDuring: [Earned]
        let earnedAtEnd: [String]
    }

    private func v1Games() throws -> [V1Game] {
        let fixtures = URL(filePath: #filePath).deletingLastPathComponent()
            .appending(path: "../Support/Fixtures/v1-games.json")
        return try JSONDecoder().decode([V1Game].self, from: Data(contentsOf: fixtures))
    }

    /// The game after each move. 1.x played on past some draws, and allowed some en passant
    /// captures 2.0 does not, so those moves are taken on trust.
    private func positions(of moves: [Move]) throws -> [Game] {
        var games: [Game] = []
        var game = Game(glinski)
        for (ply, move) in moves.enumerated() {
            game = try (try? game.playing(move).game) ?? Game(glinski, trusting: Array(moves[...ply]))
            games.append(game)
        }
        return games
    }

    func testEveryMoveOf200GamesEarnsWhat1xAwarded() throws {
        // Unlocked when the piece is chosen, outside the rules 1.x recorded, or new in 2.0. 1.x's
        // Hexplorer is not in 2.0 (Sawyer, 11 December 2026), so what 1.x recorded of it is passed over.
        let notRecorded: Set<AchievementID> = [
            .hextraPower, .hexcalibur, .hexcuseMe, .hexcommunicated, .hexodus, .hexistentialCrisis,
        ]
        let ignored = Set(notRecorded.map(\.rawValue)).union(["hexplorer"])
        var compared = 0

        for (number, v1) in try v1Games().enumerated() {
            let moves = try HexPgnV1.moves(from: v1.hexPgn)
            let expected = Dictionary(uniqueKeysWithValues: v1.earnedDuring.map { ($0.ply, Set($0.earned).subtracting(ignored)) })
            for (index, game) in try positions(of: moves).enumerated() {
                let earned = EarnedAchievements.afterMove(game.lastMove!, in: game, players: passAndPlay)
                let ids = Set(earned).subtracting(notRecorded).map(\.rawValue)
                XCTAssertEqual(Set(ids), expected[index + 1] ?? [], "game \(number), move \(index + 1)")
                compared += 1
            }
        }
        XCTAssertGreaterThan(compared, 20_000)
    }

    func testEveryEndingOf200GamesEarnsWhat1xAwarded() throws {
        var compared = 0
        for (number, v1) in try v1Games().enumerated() {
            let game = try positions(of: HexPgnV1.moves(from: v1.hexPgn)).last!
            // Only where both versions agree on how the game ended: see bug 8 in the plan.
            guard let outcome = game.outcome, outcome == expectedOutcome(v1) else { continue }

            let earned = EarnedAchievements.atEnd(outcome, in: game, players: passAndPlay)
            XCTAssertEqual(Set(earned.map(\.rawValue)), Set(v1.earnedAtEnd), "game \(number)")
            compared += 1
        }
        XCTAssertGreaterThan(compared, 100)
    }

    func testOpeningsAreNamedAs1xNamedThem() throws {
        for v1 in try v1Games() {
            let game = try positions(of: HexPgnV1.moves(from: v1.hexPgn)).last!
            let keys = Side.allCases.compactMap { EarnedAchievements.openingKey(of: $0, in: game) }
            XCTAssertEqual(keys, v1.openings)
        }
    }

    /// 1.x gave Hexterminator and Hextreme Measures to whoever was on the board, so the CPU mating
    /// you with its king earned you Hextreme Measures. 2.0 gives them only to a winner here, as
    /// every newer achievement for mating: each 1.x game that earned one is played again with the
    /// winner here and the CPU or someone online losing, then the other way round.
    func testMatingAchievementsGoOnlyToAWinnerHere() throws {
        let mating: Set<String> = [AchievementID.hexecutioner.rawValue, AchievementID.hextremeMeasures.rawValue]
        var compared = 0
        for (number, v1) in try v1Games().enumerated() where !mating.isDisjoint(with: v1.earnedAtEnd) {
            let game = try positions(of: HexPgnV1.moves(from: v1.hexPgn)).last!
            guard let outcome = game.outcome, outcome == expectedOutcome(v1), let winner = outcome.winner else { continue }
            let expected = mating.intersection(v1.earnedAtEnd)

            for other in [Players.Player.cpu, .remote] {
                let winnerHere = winner == .white ? Players(white: .person, black: other) : Players(white: other, black: .person)
                let loserHere = winner == .white ? Players(white: other, black: .person) : Players(white: .person, black: other)
                let won = Set(EarnedAchievements.atEnd(outcome, in: game, players: winnerHere).map(\.rawValue))
                let lost = Set(EarnedAchievements.atEnd(outcome, in: game, players: loserHere).map(\.rawValue))
                XCTAssertEqual(won.intersection(mating), expected, "game \(number), winning against \(other)")
                XCTAssertEqual(lost, [], "game \(number), mated by \(other)")
            }
            compared += 1
        }
        XCTAssertGreaterThan(compared, 0)
    }

    private func expectedOutcome(_ v1: V1Game) -> Outcome? {
        let winner: Side? = v1.winner.map { $0 == "white" ? .white : .black }
        switch (v1.status, winner) {
        case ("checkmate", let side?): return .checkmate(winner: side)
        case ("stalemate", let side?): return .stalemate(by: side)
        case ("threefold", _): return .repetition
        case ("fiftyMove", _): return .quietMoveLimit
        default: return nil
        }
    }

    // MARK: - Who may earn what

    private func afterMove(_ moves: String, from position: Position? = nil, _ players: Players) throws -> [AchievementID] {
        var game = position.map { Game(glinski, from: $0) } ?? Game(glinski)
        for move in glinski.moves(moves) { game = try game.playing(move).game }
        return EarnedAchievements.afterMove(game.lastMove!, in: game, players: players)
    }

    func testOpeningWithTheKingEarnsHexpectTheUnexpectedForAPersonOnly() throws {
        // The pawn on b1 stays home, so that moving the rest is not Hexodus.
        let start = Position(glinski, white: "Kg1 Pf5 Pb1", black: "Kg10 Pf7")
        XCTAssertEqual(try afterMove("g1 g2", from: start, againstCPU), [.hexpectTheUnexpected])
        XCTAssertEqual(try afterMove("g1 g2, g10 g9", from: start, againstCPU), [], "the CPU's opening")
        XCTAssertEqual(try afterMove("f5 f6, g10 g9, g1 g2", from: start, againstCPU), [], "not the first move")
    }

    func testPromotingEarnsHextraPowerAndAKnightHexcaliburToo() throws {
        let promoting = Position(glinski, white: "Kg1 Pf10", black: "Kb4")
        XCTAssertEqual(try afterMove("f10 f11=5", from: promoting, againstCPU), [.hextraPower])
        XCTAssertEqual(try afterMove("f10 f11=2", from: promoting, againstCPU), [.hextraPower, .hexcalibur])
        XCTAssertEqual(try afterMove("f10 f11=2", from: promoting, Players(white: .cpu, black: .person)), [])
    }

    func testAKingReachingTheOtherKingsStartEarnsHexpeditionForSomeoneHereOnly() throws {
        // A pawn moves first each time, so the king's step is not also its side's opening, and
        // another stays home, so that it is not Hexodus either.
        let marching = Position(glinski, white: "Kg9 Pb1 Pc2", black: "Ka6 Pk7")
        XCTAssertEqual(try afterMove("b1 b2, k7 k6, g9 g10", from: marching, passAndPlay), [.hexpedition])
        XCTAssertEqual(
            try afterMove("b1 b2, k7 k6, g9 g10", from: marching, Players(white: .cpu, black: .person)), [])
        // An opponent on another device marching to your king's tile earns you nothing.
        XCTAssertEqual(
            try afterMove("b1 b2, k7 k6, g9 g10", from: marching, Players(white: .remote, black: .person)), [])

        let black = Position(glinski, white: "Ka1 Pk1", black: "Kg2 Pb7 Pc7", sideToMove: .black)
        XCTAssertEqual(try afterMove("b7 b6, k1 k2, g2 g1", from: black, passAndPlay), [.hexpedition])
    }

    func testCapturingEnPassantEarnsHexcuseMe() throws {
        let start = Position(glinski, white: "Ka1 Pf5", black: "Kl6 Pg6")
        XCTAssertEqual(try afterMove("f5 f7, g6 f6", from: start, passAndPlay), [.hexcuseMe])
        XCTAssertEqual(try afterMove("f5 f7, g6 f6", from: start, againstCPU), [], "the CPU's capture")
        XCTAssertEqual(try afterMove("f5 f7, g6 g5", from: start, passAndPlay), [], "a push")
    }

    func testTakingTheLastBishopEarnsHexcommunicated() throws {
        let lastBishop = Position(glinski, white: "Ka1 Rf3", black: "Kl6 Bf8")
        XCTAssertEqual(try afterMove("f3 f8", from: lastBishop, againstCPU), [.hexcommunicated])
        XCTAssertEqual(try afterMove("f3 f8", from: lastBishop, Players(white: .cpu, black: .person)), [])

        let oneLeft = Position(glinski, white: "Ka1 Rf3", black: "Kl6 Bf8 Bf9")
        XCTAssertEqual(try afterMove("f3 f8", from: oneLeft, againstCPU), [], "a bishop still on the board")
    }

    func testMovingEveryPieceFromHomeEarnsHexodus() throws {
        let start = Position(glinski, white: "Ka1 Pf5", black: "Kl6 Pk7")
        XCTAssertEqual(try afterMove("f5 f6, k7 k6, a1 a2", from: start, againstCPU), [.hexodus])
        XCTAssertEqual(try afterMove("f5 f6, k7 k6", from: start, passAndPlay), [], "Black's king is still home")
        XCTAssertEqual(try afterMove("f5 f6, k7 k6, a1 a2", from: start, Players(white: .cpu, black: .person)), [])

        // A piece taken before it ever moved never leaves home.
        var game = Game(glinski, from: Position(glinski, white: "Ka1 Pf5", black: "Kl6 Qf9"))
        for move in glinski.moves("a1 a2, f9 f5") { game = try game.playing(move).game }
        XCTAssertFalse(EarnedAchievements.hasMovedEveryPieceFromHome(.white, in: game))
    }

    func testTakingTheLastPieceButTheKingsEarnsHexistentialCrisisWhoeverTookIt() throws {
        let start = Position(glinski, white: "Kf3", black: "Kl6 Pf4")
        XCTAssertEqual(try afterMove("f3 f4", from: start, Players(white: .cpu, black: .person)),
                       [.hexistentialCrisis], "the CPU took it")
        XCTAssertTrue(try afterMove("f3 f4", from: start, passAndPlay).contains(.hexistentialCrisis))
        XCTAssertFalse(try afterMove("f3 f2", from: start, passAndPlay).contains(.hexistentialCrisis))
    }

    func testWinningOverBluetoothEarnsCloseHexcounters() {
        let nearby = Players(white: .person, black: .remote)
        XCTAssertEqual(EarnedAchievements.forWinningNearby(.checkmate(winner: .white), in: .glinski, players: nearby),
                       [.closeHexcounters])
        XCTAssertEqual(EarnedAchievements.forWinningNearby(.resignation(winner: .white), in: .glinski, players: nearby),
                       [.closeHexcounters])
        XCTAssertEqual(EarnedAchievements.forWinningNearby(.checkmate(winner: .black), in: .glinski, players: nearby), [])
        XCTAssertEqual(EarnedAchievements.forWinningNearby(.repetition, in: .glinski, players: nearby), [])
    }

    func testSixDaysOfPuzzlesInARowEarnSixthSense() {
        XCTAssertEqual(EarnedAchievements.forPuzzleStreak(5), [])
        XCTAssertEqual(EarnedAchievements.forPuzzleStreak(6), [.sixthSense])
        XCTAssertEqual(EarnedAchievements.forPuzzleStreak(40), [.sixthSense])
    }

    func testWinningEarnsHexceptionalWinAndBeatingTheCPUByCheckmateHexMachina() {
        XCTAssertEqual(EarnedAchievements.forWinning(.checkmate(winner: .white), in: .glinski, players: againstCPU),
                       [.hexceptionalWin, .hexMachina])
        XCTAssertEqual(EarnedAchievements.forWinning(.stalemate(by: .white), in: .glinski, players: againstCPU),
                       [.hexceptionalWin])
        XCTAssertEqual(EarnedAchievements.forWinning(.checkmate(winner: .white), in: .glinski, players: passAndPlay),
                       [.hexceptionalWin])
        XCTAssertEqual(EarnedAchievements.forWinning(.checkmate(winner: .black), in: .glinski, players: againstCPU), [])
        XCTAssertEqual(EarnedAchievements.forWinning(.repetition, in: .glinski, players: passAndPlay), [])
    }

    /// A game the opponent gave up is a win like any other for whoever is left; how it stood on the
    /// board earns nothing, since nobody finished it. A draw agreed earns nobody anything.
    func testAGameGivenUpIsAWinForTheOtherPlayerAndADrawAgreedIsNobodys() throws {
        let joinedAsWhite = Players(white: .person, black: .remote)
        let madeAsBlack = Players(white: .remote, black: .person)
        let whiteWon = Outcome.resignation(winner: .white)
        XCTAssertEqual(EarnedAchievements.forWinning(whiteWon, in: .glinski, players: joinedAsWhite),
                       [.hexceptionalWin, .hexceededHexpectations])
        XCTAssertEqual(EarnedAchievements.forWinning(whiteWon, in: .glinski, players: madeAsBlack), [],
                       "whoever resigned")
        XCTAssertEqual(EarnedAchievements.forWinning(.resignation(winner: .black), in: .glinski, players: madeAsBlack),
                       [.hexceptionalWin, .friendlyHexchange])
        XCTAssertEqual(EarnedAchievements.forWinning(.agreement, in: .glinski, players: joinedAsWhite), [])

        let game = try XCTUnwrap(Game(.glinski).ended(whiteWon)?.game)
        XCTAssertEqual(EarnedAchievements.atEnd(whiteWon, in: game, players: joinedAsWhite), [])
        XCTAssertEqual(EarnedAchievements.atEnd(.agreement, in: game, players: joinedAsWhite), [])
    }

    /// Online, whoever made the game plays Black and whoever joined it White, and 1.x awarded each a
    /// different achievement for winning.
    func testWinningOnlineEarnsWhat1xAwardedEachSeat() {
        let joinedAsWhite = Players(white: .person, black: .remote)
        let madeAsBlack = Players(white: .remote, black: .person)
        XCTAssertEqual(EarnedAchievements.forWinning(.checkmate(winner: .white), in: .glinski, players: joinedAsWhite),
                       [.hexceptionalWin, .hexceededHexpectations])
        XCTAssertEqual(EarnedAchievements.forWinning(.stalemate(by: .black), in: .glinski, players: madeAsBlack),
                       [.hexceptionalWin, .friendlyHexchange])
        XCTAssertEqual(EarnedAchievements.forWinning(.checkmate(winner: .white), in: .glinski, players: madeAsBlack), [])
    }

    // MARK: - Secret ones

    /// The profile hides the ones Game Center does, and only until they are earned.
    /// The profile's list: earned, then the rest it names, then every "???" at the bottom. A secret
    /// one that is earned goes up among the earned.
    func testTheProfileListsSecretAchievementsLastUntilEarned() {
        func listed(earned: Set<AchievementID>) -> [AchievementID] {
            AchievementID.allCases
                .map { Achievement(id: $0.rawValue, isUnlocked: earned.contains($0)) }
                .asListed.compactMap { AchievementID(rawValue: $0.id) }
        }
        let secret = AchievementID.allCases.filter(\.isSecret)
        let named = AchievementID.allCases.filter { !$0.isSecret }

        XCTAssertEqual(listed(earned: []), named + secret)
        XCTAssertEqual(
            listed(earned: [.hexhausted, .hexodus]),
            AchievementID.allCases.filter { [.hexhausted, .hexodus].contains($0) }
                + named.filter { $0 != .hexodus } + secret.filter { $0 != .hexhausted })
        XCTAssertEqual(listed(earned: Set(AchievementID.allCases)), AchievementID.allCases)
    }

    func testSecretAchievementsAreHiddenUntilEarned() {
        let locked = AchievementID.allCases.map { Achievement(id: $0.rawValue, isUnlocked: false) }
        XCTAssertEqual(
            Set(locked.filter(\.isHidden).map(\.id)),
            ["un_hexciting_finish", "hexpect_the_unexpected", "hexhausted", "hexistential_crisis", "seasoned_hexpert"])
        let earned = AchievementID.allCases.map { Achievement(id: $0.rawValue, isUnlocked: true) }
        XCTAssertFalse(earned.contains(where: \.isHidden))
    }
}
