import Foundation
import HexChessCore
import HexChessFormats
@testable import HexChess

/// Records what it was asked to do instead of doing it.
final class SpyAchievementService: AchievementService {
    private(set) var unlocked: [AchievementID] = []
    private(set) var recordedWins: [String?] = []

    func unlock(_ achievement: AchievementID) { unlocked.append(achievement) }
    func recordWin(openingKey: String?) { recordedWins.append(openingKey) }
}

final class SpyReviewPrompting: ReviewPrompting {
    private(set) var generalRequests = 0
    private(set) var cpuWinRequests = 0

    func requestReviewIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?) {
        generalRequests += 1
    }

    func requestReviewAfterCPUWinIfAppropriate(in context: ReviewRequestManager.ReviewPresentationContext?) {
        cpuWinRequests += 1
    }
}

/// Remembers every event, and the number of moves played when it came.
@MainActor
final class RecordingReaction: GameReaction {
    private(set) var heard: [(event: GameEvent, moves: Int)] = []
    /// How many moves the game had left each time one was taken back.
    private(set) var takenBack: [Int] = []

    var events: [GameEvent] { heard.map(\.event) }

    func handle(_ event: GameEvent, in game: Game) { heard.append((event, game.moves.count)) }
    func tookBack(to game: Game) { takenBack.append(game.moves.count) }
}

/// A mode whose opponent plays the moves it is given, in order.
@MainActor
final class ScriptedMode: GameMode {
    let players: Players
    let saveSlot: SaveSlot? = nil
    let savedOpponent = SavedGame.Opponent.passAndPlay
    var replies: [Move]
    /// How long the opponent takes to answer.
    var thinkingTime = Duration.zero
    private(set) var held: [Cell?] = []
    private(set) var stops = 0

    init(players: Players, replies: [Move] = []) {
        self.players = players
        self.replies = replies
    }

    func orientation(in game: Game) -> Side { .white }

    func opponentMove(in game: Game) async -> Move? {
        try? await Task.sleep(for: thinkingTime)
        return replies.isEmpty ? nil : replies.removeFirst()
    }

    func personIsThinking(in game: Game, holding cell: Cell?) { held.append(cell) }

    func stop() { stops += 1 }

    // Ending the game away from the board: what the test says the players did, told to whoever
    // waits once the board has `endsAfter` moves.
    var actions: [GameAction] = []
    var canResign = false
    var canOfferDraw = false
    var drawOffer: DrawOffer?
    private(set) var resignations = 0
    private(set) var offers = 0
    private(set) var answers: [Bool] = []
    /// How the players end the game, and after how many moves.
    var end: (outcome: Outcome, after: Int)? {
        didSet { for waiter in waiters { waiter.yield() } }
    }
    private var waiters: [AsyncStream<Void>.Continuation] = []

    func resign() { resignations += 1 }
    func offerDraw() { offers += 1 }
    func answerDraw(accepting: Bool) { answers.append(accepting) }

    func ending(after game: Game) async -> Outcome? {
        let (stream, waiter) = AsyncStream.makeStream(of: Void.self)
        waiters.append(waiter)
        waiter.yield()
        for await _ in stream {
            if let end, game.moves.count >= end.after { return end.outcome }
        }
        return nil
    }
}

extension Variant {
    /// A move written as two tile names, such as "f5 f6", or "f10 f11=5" with a piece number.
    func move(_ text: String) -> Move {
        let parts = text.split(separator: " ")
        let to = parts[1].split(separator: "=")
        return Move(
            from: board.cell(named: parts[0])!, to: board.cell(named: to[0])!,
            promotion: to.count == 2 ? PieceKind.ID(rawValue: UInt8(to[1])!) : nil)
    }

    func moves(_ text: String) -> [Move] {
        text.split(separator: ",").map { move($0.trimmingCharacters(in: .whitespaces)) }
    }
}

enum TestGames {
    /// White, the CPU at Hard, mates in nine against a Black that helps:
    /// e5 Ng9 Nf4 Rh8 d5 Rd8 i4 Re8 g5 g6 Bxk7 Ri5 Bxh8+ Bxh8 Nxg6 Rh6 Nxi7#.
    static let whiteMatesInNine = Variant.glinski.moves(
        "e4 e5, d9 g9, h1 f4, i8 h8, d3 d5, c8 d8, i2 i4, d8 e8, g4 g5, g7 g6, f3 k7, e8 i5, k7 h8, f9 h8, f4 g6, i5 h6, g6 i7")

    /// A temporary folder for saved games, removed when the test ends.
    static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
