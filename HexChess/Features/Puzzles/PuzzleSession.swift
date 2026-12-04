import Foundation
import HexChessCore
import HexChessFormats
import HexChessUI
import Observation

/// One puzzle being solved: the board as it stands, and how far into the solution the player is.
///
/// The player makes the solver's moves. A right one stays and the defender's reply follows a
/// moment later; a wrong one is shown, then taken back.
@Observable
final class PuzzleSession {
    enum Feedback { case right, wrong }

    let puzzle: DailyPuzzle
    /// Which day's puzzle this is, as `DailyPuzzles.index` counts them.
    let day: Int
    private(set) var game: Game
    /// Moves of the solution played so far, replies included.
    private(set) var played = 0
    /// What the player's last move was.
    private(set) var feedback: Feedback?
    /// A reply, a wrong move being taken back, or the solution being shown is on its way.
    private(set) var isBusy = false
    /// The player asked to see the solution.
    private(set) var isRevealed = false

    /// How long a reply or a wrong move stays before the board changes again.
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private let sounds: SoundEffects?
    @ObservationIgnored private let defaults: UserDefaults

    init(
        _ puzzle: DailyPuzzle, day: Int = 0, pause: Duration = .milliseconds(600),
        sounds: SoundEffects? = SoundEffects(), defaults: UserDefaults = .standard
    ) {
        self.puzzle = puzzle
        self.day = day
        self.pause = pause
        self.sounds = sounds
        self.defaults = defaults
        game = puzzle.start
    }

    /// Today's puzzle from the ones the app ships, or nil if there are none.
    ///
    /// They are all Gliński's game: puzzles in more than one variant were confusing. The other
    /// variant's puzzles wait in `docs/`, outside the app.
    static func today(on date: Date = .now, in bundle: Bundle = .main) -> PuzzleSession? {
        guard let url = bundle.url(forResource: "DailyPuzzles", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let puzzles = try? DailyPuzzles.puzzles(from: data), !puzzles.isEmpty else { return nil }
        let day = DailyPuzzles.index(for: date, count: puzzles.count)
        return PuzzleSession(puzzles[day], day: day)
    }

    /// The whole solution has been played, by the player or by asking to see it.
    var isOver: Bool { played == puzzle.solution.count }
    var isSolved: Bool { isOver && !isRevealed }
    var canMove: Bool { !isOver && !isBusy }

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
            playSound(.win)
        } else {
            await playReply()
        }
    }

    /// Plays the rest of the solution, a move at a time.
    func reveal() async {
        guard canMove else { return }
        isRevealed = true
        feedback = nil
        while !isOver { await playReply() }
    }

    private func playReply() async {
        isBusy = true
        try? await Task.sleep(for: pause)
        if let next = try? game.playing(puzzle.solution[played]).game { show(next) }
        played += 1
        isBusy = false
    }

    private func show(_ next: Game) {
        game = next
        playSound(next.lastMove?.isCheck == true ? .check : .move)
    }

    /// Unless the player turned sounds off. Read each time, as the game's sounds are.
    private func playSound(_ sound: SoundEffects.Sound) {
        guard defaults.object(forKey: SettingsKey.soundEffectsEnabled.name) as? Bool ?? true else { return }
        sounds?.play(sound)
    }
}
