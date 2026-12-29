import Foundation
import HexChessFormats
import HexChessUI

/// What one of the player's devices knows of the games they have won: a file of its own in their
/// iCloud, which it alone writes, so no two devices ever write over each other.
struct DeviceWins: Codable, Equatable, Sendable {
    /// The Hex Chess account signed in there; nil for a guest.
    var player: String?
    /// Its own wins and those the server has told it of, each device's apart. Never those it heard
    /// of here: they are in the file of the device that won them.
    var progress: AchievementProgress
    /// The games won in its iMessage app, those of them in `progress` already.
    var messages: MessagesWins.Count?
}

/// Shares the games won among the player's devices, through a folder in their iCloud (Sawyer,
/// December 2026). The server adds up the wins of one account's devices; this reaches a guest's
/// too, needs no server, and has the number the iMessage app shows. `AchievementManager` says
/// what goes in and what is made of the others'.
@MainActor
final class WinsCloud {
    /// The other devices', as last read. A device whose file cannot be read yet leaves them as
    /// they were, so that no count drops while iCloud is at it.
    private(set) var others: [DeviceWins] = []

    /// Told when another device may have won something.
    var onNews: () -> Void = {}

    private let file: String
    private let folder: @Sendable () -> URL?
    private let cloud: PlayerCloud
    private var working: Task<Void, Never>?
    private static let deviceKey = "achievement_wins_device"

    /// - Parameter folder: the folder the devices share, nil where there is none.
    init(
        cloud: PlayerCloud = PlayerCloud(), defaults: UserDefaults = .standard,
        folder: @escaping @Sendable () -> URL? = { PlayerCloud.folder("Wins") }
    ) {
        // Made up, and the device's for good, whoever plays on it.
        let device = defaults.string(forKey: Self.deviceKey) ?? UUID().uuidString
        defaults.set(device, forKey: Self.deviceKey)
        file = device + Self.ending
        self.folder = folder
        self.cloud = cloud
        cloud.tell { [weak self] in self?.onNews() }
    }

    private nonisolated static let ending = ".json"

    /// Reads the other devices' files, off the main thread, and then does `next`, told whether they
    /// could be read: not without iCloud, nor while one is still to come down.
    func read(then next: @escaping (Bool) -> Void) {
        cloud.watch()
        work { [file, folder] () -> [String]? in
            guard let folder = folder().map(CloudFolder.init) else { return nil }
            var texts: [String] = []
            for name in folder.names(ending: Self.ending).sorted() where name != file {
                guard let text = folder.text(of: name) else { return nil }
                texts.append(text)
            }
            return texts
        } then: { [weak self] texts in
            // One a newer version wrote is passed over.
            if let texts {
                self?.others = texts.compactMap { try? JSONDecoder().decode(DeviceWins.self, from: Data($0.utf8)) }
            }
            next(texts != nil)
        }
    }

    /// Writes what this device knows, where that has changed.
    func write(_ mine: DeviceWins) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let data = try? encoder.encode(mine) else { return }
        work { [file, folder] in
            let text = String(decoding: data, as: UTF8.self)
            guard let folder = folder().map(CloudFolder.init), folder.text(of: file) != text else { return }
            folder.write(text, to: file)
        } then: { _ in }
    }

    /// The other devices' wins that are `player`'s, nil for a guest: those won there under the same
    /// account or under none, since one person's devices share an iCloud. A guest has the wins of
    /// the one account played with, but none where there are two, which may be two people's.
    func others(of player: String?) -> [DeviceWins] {
        let players = Set(others.compactMap(\.player))
        return others.filter { $0.player == nil || $0.player == player || (player == nil && players.count == 1) }
    }

    /// Until all that was asked is done, for tests.
    func finish() async {
        while let working {
            await working.value
            if self.working == working { self.working = nil }
        }
    }

    /// One thing after another, in the order asked.
    private func work<Result: Sendable>(
        _ job: @escaping @Sendable () -> Result, then next: @escaping (Result) -> Void
    ) {
        let earlier = working
        working = Task {
            await earlier?.value
            next(await Task.detached(priority: .utility) { job() }.value)
        }
    }
}
