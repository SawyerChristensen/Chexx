import XCTest
import HexChessKit
@testable import HexChess

/// Plays out full CPU-vs-CPU games so their recorded HexPgn move histories and results can later
/// be turned into training data for a learned evaluation function (see "Add AI components to CPU?"
/// in TO DO.md). This harness only plays games and records outcomes — extracting per-position
/// training records from the recorded games is a separate, follow-on step.
enum SelfPlayGenerator {
    struct GameRecord {
        let hexPgn: [UInt8]
        let result: String // "white", "black" (checkmate winner), "stalemate", or "incomplete"
        let plyCount: Int
    }

    /// Plays `count` full games with both sides controlled by a CPU of the given difficulty,
    /// stopping each game at checkmate/stalemate or after `maxPlies` half-moves — a safety cap,
    /// since threefold-repetition detection isn't implemented yet and a position could otherwise
    /// loop forever.
    static func playGames(count: Int, difficulty: CPUDifficulty = .extraHard, maxPlies: Int = 300) -> [GameRecord] {
        (0..<count).map { _ in playSingleGame(difficulty: difficulty, maxPlies: maxPlies) }
    }

    private static func playSingleGame(difficulty: CPUDifficulty, maxPlies: Int) -> GameRecord {
        var gameState = GameState()
        let cpu = GameCPU(difficulty: difficulty)
        var plies = 0

        while plies < maxPlies {
            if let outcome = gameState.status().outcome(sideToMove: gameState.currentPlayer) {
                // `result` stays a String: it unions the winning colour with "stalemate" and
                // "incomplete", which is what the training-data extractor downstream reads.
                let result: String
                switch outcome {
                case .checkmate(let winner): result = winner.rawValue
                default:                     result = "stalemate"
                }
                return GameRecord(hexPgn: gameState.HexPgn, result: result, plyCount: plies)
            }

            guard let move = cpu.findMove(gameState: &gameState) else { break }

            _ = gameState.makeMove(move)
            gameState.addMoveToHexPgn(from: move.from, to: move.to, promotionOffset: move.promotion?.hexPgnPromotionOffset ?? 0)

            let opponentColor = gameState.currentPlayer.opponent
            gameState.currentPlayer = opponentColor
            resetEnPassant(for: opponentColor, in: &gameState)
            plies += 1
        }

        return GameRecord(hexPgn: gameState.HexPgn, result: "incomplete", plyCount: plies)
    }

    // Mirrors GameScene.resetEnPassant: clears the en passant target flag once the window during
    // which it could've been captured (the mover's opponent's very next move) has passed.
    private static func resetEnPassant(for color: PieceColor, in gameState: inout GameState) {
        guard let square = gameState.enPassantSquare,
              gameState[square]?.color == color else { return }
        gameState[square]?.isEnPassantTarget = false
        gameState.enPassantSquare = nil
    }
}

/// Recorded games, generated once per test run and shared by every suite that needs real games
/// to replay.
///
/// Each `playGames` call runs full CPU-vs-CPU searches, and the suite was making eighteen of
/// them. That is the most expensive thing the tests do, and it is not just slow: the heaviest
/// single test — three games in one method — was intermittently **SIGKILLed by the OS** under
/// memory pressure when the machine was busy building at the same time. That surfaces as
/// `Restarting after unexpected exit, crash, or test timeout`, a run reporting 163 of 164 tests,
/// and no indication of which test died or why. It looks exactly like a logic bug and is not one.
///
/// `static let` is lazy and runs once, so the whole suite now pays for one corpus.
enum SelfPlayCorpus {
    static let games: [SelfPlayGenerator.GameRecord] =
        SelfPlayGenerator.playGames(count: 3, difficulty: .medium, maxPlies: 40)

    /// One game, for the tests that only need a single recorded history.
    static var first: SelfPlayGenerator.GameRecord { games[0] }

    static func prefix(_ count: Int) -> [SelfPlayGenerator.GameRecord] {
        precondition(count <= games.count, "the corpus holds \(games.count) games")
        return Array(games.prefix(count))
    }
}

/// Sanity check that the self-play harness terminates and produces well-formed game records.
/// Uses `.medium` difficulty and a low ply cap so this stays fast enough to run as part of the
/// normal test suite; generating a real training dataset (high difficulty, many games) is a
/// separate follow-on task.
final class SelfPlayGeneratorTests: XCTestCase {
    func testPlayGamesProducesWellFormedRecords() {
        let records = SelfPlayGenerator.playGames(count: 2, difficulty: .medium, maxPlies: 40)

        XCTAssertEqual(records.count, 2)
        for record in records {
            XCTAssertFalse(record.hexPgn.isEmpty)
            XCTAssertGreaterThanOrEqual(record.plyCount, 0)
            XCTAssertTrue(["white", "black", "stalemate", "incomplete"].contains(record.result))
        }
    }
}
