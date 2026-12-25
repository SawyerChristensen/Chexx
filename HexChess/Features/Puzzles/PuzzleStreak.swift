import Foundation

/// How many days in a row the player has solved the day's puzzle, and how today's went.
///
/// A day counts when the player makes the puzzle's last move themselves; wrong moves on the way
/// don't matter, nor do moves they were shown. Being shown the last move ends the streak, and so
/// does a day with no puzzle solved.
/// Days are `DailyPuzzles.day(for:)`'s: a new one each midnight on the player's clock.
struct PuzzleStreak: Codable, Equatable {
    enum Result: Equatable { case solved, revealed }

    /// The streak as it stood on `lastSolvedDay`.
    private var length = 0
    private(set) var lastSolvedDay: Int?
    private var lastRevealedDay: Int?

    /// The streak on `day`: still going if the last puzzle solved was that day's or the day
    /// before's, and nothing otherwise.
    func count(on day: Int) -> Int {
        guard let lastSolvedDay, day - lastSolvedDay <= 1 else { return 0 }
        return length
    }

    /// How `day`'s puzzle went, or nil if it is still to do.
    func result(on day: Int) -> Result? {
        if lastSolvedDay == day { return .solved }
        if lastRevealedDay == day { return .revealed }
        return nil
    }

    /// A day's puzzle counts once, however it went: solving it again after a relaunch, or after
    /// being shown the solution, changes nothing.
    mutating func solve(on day: Int) {
        guard result(on: day) == nil else { return }
        length = count(on: day) + 1
        lastSolvedDay = day
    }

    mutating func reveal(on day: Int) {
        guard result(on: day) == nil else { return }
        length = 0
        lastRevealedDay = day
    }

    /// Takes back how `day`'s puzzle went, so that it is to do again. Solved, the streak is what it
    /// was before, and solving it again counts as the first time did; a solution that was shown
    /// ended the streak, and it stays ended. For Debug builds, at launch (`AppComposition`).
    mutating func forget(_ day: Int) {
        if lastSolvedDay == day {
            length -= 1
            lastSolvedDay = length > 0 ? day - 1 : nil
        }
        if lastRevealedDay == day { lastRevealedDay = nil }
    }
}

extension UserDefaults {
    /// Kept as one value, so a streak and the day it was counted on are never written apart.
    var puzzleStreak: PuzzleStreak {
        get {
            data(forKey: SettingsKey.puzzleStreak.name)
                .flatMap { try? JSONDecoder().decode(PuzzleStreak.self, from: $0) } ?? PuzzleStreak()
        }
        set {
            set(try? JSONEncoder().encode(newValue), for: .puzzleStreak)
        }
    }
}
