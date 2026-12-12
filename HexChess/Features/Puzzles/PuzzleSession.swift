import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import Observation

/// One puzzle being solved: the board as it stands, and how far into the solution the player is.
///
/// The player makes the solver's moves. A right one stays and the defender's reply follows a
/// moment later; a wrong one is shown, then taken back. Stuck, they may be pointed to the piece
/// to move (`showHint()`), or shown the move itself (`showNextMove()`), one at a time, and find
/// the rest themselves. Either way they may take the move back (`undo()`), to see the position it
/// was played from and why it was the one, and once it is over too, to play it again. The day is
/// settled by the first time it ends, and playing it again changes nothing: it opens finished, as
/// that first ending left it.
@Observable
final class PuzzleSession {
    enum Feedback { case right, wrong }

    let puzzle: DailyPuzzle
    /// The day this puzzle is set for, as `DailyPuzzles.day(for:)` counts them.
    let day: Int
    private(set) var game: Game
    /// Moves of the solution played so far, replies included.
    private(set) var played = 0
    /// What the player's last move was.
    private(set) var feedback: Feedback?
    /// A reply, or a wrong move being taken back, is on its way.
    private(set) var isBusy = false
    /// The player was shown the solution's last move, the last time it was played out: seen, not
    /// solved. How the day went is the streak's (`dayResult`).
    private(set) var isRevealed = false
    /// The piece the player was pointed to, which wiggles on the board; gone once a move is made.
    private(set) var hint: BoardHint?
    /// Days in a row solved, today's included once it is.
    private(set) var streak: PuzzleStreak

    /// How long a reply or a wrong move stays before the board changes again.
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private let sounds: SoundEffects?
    /// Where Settings ▸ Sound Effects is kept.
    @ObservationIgnored private let settings: UserDefaults
    /// Where the streak is kept, or nil to keep it only while the session lasts.
    @ObservationIgnored private let streakStore: UserDefaults?
    /// Told of a streak that earns something (Sixth Sense), or nil to tell nobody.
    @ObservationIgnored private let achievements: (any AchievementService)?
    /// Asked for a review as the streak reaches two days, or nil to ask nobody.
    @ObservationIgnored private let reviews: (any ReviewPrompting)?

    /// A puzzle already solved or shown today opens finished, as it was left.
    init(
        _ puzzle: DailyPuzzle, day: Int = 0, pause: Duration = .milliseconds(600),
        sounds: SoundEffects? = nil, settings: UserDefaults = .appGroup,
        streakStore: UserDefaults? = nil, achievements: (any AchievementService)? = nil,
        reviews: (any ReviewPrompting)? = nil
    ) {
        self.puzzle = puzzle
        self.day = day
        self.pause = pause
        self.sounds = sounds
        self.settings = settings
        self.streakStore = streakStore
        self.achievements = achievements
        self.reviews = reviews
        streak = streakStore?.puzzleStreak ?? PuzzleStreak()
        game = puzzle.start
        if let result = streak.result(on: day) {
            game = puzzle.game(after: puzzle.solution.count)
            played = puzzle.solution.count
            isRevealed = result == .revealed
        }
    }

    /// Today's puzzle from the ones the app ships, or nil if there are none.
    ///
    /// They are all Gliński's game: puzzles in more than one variant were confusing. The other
    /// variant's puzzles wait in `docs/`, outside the app.
    ///
    /// - Parameter sounds: the app's, which outlives each day's session (`SoundEffects`); nil
    ///   plays nothing.
    static func today(
        on date: Date = .now, in bundle: Bundle = .main, streakStore: UserDefaults? = .standard,
        achievements: (any AchievementService)? = nil, reviews: (any ReviewPrompting)? = nil,
        sounds: SoundEffects? = nil
    ) -> PuzzleSession? {
        let puzzles = shipped(in: bundle)
        guard !puzzles.isEmpty else { return nil }
        let index = DailyPuzzles.index(for: date, count: puzzles.count)
        return PuzzleSession(
            puzzles[index], day: DailyPuzzles.day(for: date), sounds: sounds, streakStore: streakStore,
            achievements: achievements, reviews: reviews)
    }

    /// Midnight on the player's clock, when the next day's puzzle is set.
    static func nextPuzzleTime(after date: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))
            ?? date.addingTimeInterval(24 * 60 * 60)
    }

    /// The puzzles the app ships, a year of them; none if the file is missing or unreadable. Read
    /// on any thread: the puzzle reminders read them off the main one (`PuzzleReminders`).
    nonisolated static func shipped(in bundle: Bundle = .main) -> [DailyPuzzle] {
        guard let url = bundle.url(forResource: "DailyPuzzles", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? DailyPuzzles.puzzles(from: data)) ?? []
    }

    /// The whole solution has been played, by the player or by asking to see it.
    var isOver: Bool { played == puzzle.solution.count }
    /// The player made the last move themselves, whatever they were shown before it.
    var isSolved: Bool { isOver && !isRevealed }
    var canMove: Bool { !isOver && !isBusy }
    /// A move of the solver's is on the board to take back, though a reply may be on its way: once
    /// the puzzle is over too, to play it again.
    var hasMoveToTakeBack: Bool { played > 0 }
    /// A move of the solver's is on the board to take back, and nothing is on its way.
    var canUndo: Bool { !isBusy && played > 0 }
    /// How today's puzzle went the first time it was over, or nil until it has been.
    var dayResult: PuzzleStreak.Result? { streak.result(on: day) }
    /// The solver's moves still to make: a mate in three is a mate in two once its first move is
    /// made, by the player or for them.
    var movesLeft: Int { (puzzle.solution.count - played + 1) / 2 }

    func play(_ move: Move) async {
        guard canMove, let next = try? game.playing(move).game else { return }
        let before = game
        show(next)
        // Any mate is a right answer to a mate puzzle; otherwise only the solution's move is.
        let mates = next.outcome == .checkmate(winner: puzzle.solver)
        guard move == puzzle.solution[played] || mates else {
            feedback = .wrong
            isBusy = true
            try? await Task.sleep(for: pause)
            game = before
            isBusy = false
            return
        }
        feedback = .right
        played = mates ? puzzle.solution.count : played + 1
        if isOver {
            isRevealed = false
            // Played again after it was over, it counts for nothing more.
            if dayResult == nil {
                record { $0.solve(on: day) }
                for achievement in EarnedAchievements.forPuzzleStreak(streak.count(on: day)) {
                    achievements?.unlock(achievement)
                }
                if streak.count(on: day) == 2 { reviews?.requestReview(showing: game.outcome) }
            }
            playSound(.win)
        } else {
            await playReply()
        }
    }

    /// Points the player to the piece the solution moves next, and moves nothing: it wiggles where
    /// it stands, again at each press. Not the move, so the day still counts.
    func showHint() {
        guard canMove else { return }
        hint = BoardHint(cell: puzzle.solution[played].from, count: (hint?.count ?? 0) + 1)
    }

    /// Makes the solver's next move for the player, and the defender's reply follows as it does
    /// a move of their own: a mate in three becomes a mate in two, still theirs to find. Asked
    /// again and again it plays the whole solution; shown its last move, the puzzle is seen and
    /// not solved, and only then is the day lost, unless it was solved before it was played again.
    func showNextMove() async {
        guard canMove else { return }
        feedback = nil
        playNext()
        if isOver {
            isRevealed = true
            record { $0.reveal(on: day) }  // nothing, if the day is already settled
        } else {
            await playReply()
        }
    }

    /// Takes back the solver's last move, made by the player or for them, and the reply to it: the
    /// board is as it was before that move, the solver's to play again. It settles nothing, so the
    /// day is still the player's to win by making the last move themselves; and it unsettles
    /// nothing, so a puzzle that was over, taken back, is played again for nothing and opens
    /// finished next time, as it was first left.
    func undo() {
        guard canUndo else { return }
        // The solver's moves are the solution's even ones: back to the last of them.
        played = (played - 1) / 2 * 2
        game = puzzle.game(after: played)
        feedback = nil
        hint = nil
        isRevealed = false
        // A piece put back clicks as a piece put down does, as in a game (`SoundReaction`).
        playSound(.move)
    }

    private func record(_ change: (inout PuzzleStreak) -> Void) {
        change(&streak)
        streakStore?.puzzleStreak = streak
    }

    private func playReply() async {
        isBusy = true
        try? await Task.sleep(for: pause)
        playNext()
        isBusy = false
    }

    /// The solution's next move, on the board.
    private func playNext() {
        if let next = try? game.playing(puzzle.solution[played]).game { show(next) }
        played += 1
    }

    private func show(_ next: Game) {
        game = next
        hint = nil
        playSound(next.lastMove?.isCheck == true ? .check : .move)
    }

    /// Unless the player turned sounds off. Read each time, as the game's sounds are.
    private func playSound(_ sound: SoundEffects.Sound) {
        guard settings.isOn(.soundEffectsEnabled) else { return }
        sounds?.play(sound)
    }
}

private extension DailyPuzzle {
    /// The puzzle's board once the first `count` moves of its solution are played.
    func game(after count: Int) -> Game {
        var game = start
        for move in solution.prefix(count) {
            if let next = try? game.playing(move).game { game = next }
        }
        return game
    }
}
