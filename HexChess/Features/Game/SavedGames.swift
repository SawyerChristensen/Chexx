import Foundation
import HexChessCore
import HexChessFormats
import func HexChessKit.getDocumentsDirectory

/// The games in progress the app keeps between launches, one for each mode played on this device.
///
/// The names are the files 1.x wrote, so a game a player left in 1.x is still there to resume.
enum SaveSlot: String, CaseIterable, Sendable {
    case singlePlayer = "currentSinglePlayer"
    case passAndPlay = "currentPassAndPlay"

    var filename: String { rawValue }
}

/// Games in progress, one file each. Reads every format the app has written, and writes the newest
/// over the old file.
///
/// Writes replace the file in one step, so a game written by 1.x is gone only once the new one is
/// complete. Writes happen on the calling thread: a file is a few hundred bytes, written once a
/// move, and a later "is there a game to resume?" must see it.
struct SavedGames: Sendable {
    let directory: URL

    /// Documents, or a folder of its own there while UI tests run.
    static var live: SavedGames { SavedGames(directory: getDocumentsDirectory()) }

    func exists(_ slot: SaveSlot) -> Bool {
        FileManager.default.fileExists(atPath: url(slot).path)
    }

    /// Nil if there is no game, or it cannot be read.
    ///
    /// - Parameter legacyOpponent: whom a 1.x file was played against, which only its name says.
    func load(_ slot: SaveSlot, legacyOpponent: SavedGame.Opponent) -> SavedGame? {
        guard let data = try? Data(contentsOf: url(slot)) else { return nil }
        return try? SavedGame(data: data, legacyOpponent: legacyOpponent)
    }

    func save(_ game: SavedGame, to slot: SaveSlot) {
        do {
            try game.data().write(to: url(slot), options: .atomic)
        } catch {
            print("Could not save the game in \(slot.filename): \(error)")
        }
    }

    func delete(_ slot: SaveSlot) {
        try? FileManager.default.removeItem(at: url(slot))
    }

    private func url(_ slot: SaveSlot) -> URL {
        directory.appendingPathComponent(slot.filename)
    }
}
