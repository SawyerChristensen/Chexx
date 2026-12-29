import Foundation
import HexChessFormats
import Observation

/// Shares the player's past games among their devices, through a folder in their own iCloud that
/// nobody else can open and no server of ours sees (Sawyer, December 2026). The games are played,
/// kept and listed from this device's folder (`GameHistory`); this makes the two folders the same
/// (`GameHistory.merge`), with the iMessage app's games among them, as the app comes to the front,
/// as it is left, as a game ends, and as iCloud has something new.
///
/// Signed out of iCloud, or with Hex Chess switched off there, there is no folder and nothing to do.
/// The folder is not in the Files app: it is the app's, not the player's to tidy.
@Observable
final class HistoryCloud {
    /// Goes up each time games have come from another device, for a list of them to read them again.
    private(set) var arrivals = 0

    @ObservationIgnored private let history: GameHistory
    @ObservationIgnored private let folder: @Sendable () -> URL?
    @ObservationIgnored private var merging: Task<Void, Never>?
    @ObservationIgnored private var isAskedAgain = false
    @ObservationIgnored private var query: NSMetadataQuery?
    @ObservationIgnored private var watching: [Task<Void, Never>] = []

    /// - Parameter folder: the folder the devices share, nil where there is none. Asked for off the
    ///   main thread at every merge, since iCloud may be signed in to or out of meanwhile.
    init(_ history: GameHistory, folder: @escaping @Sendable () -> URL? = HistoryCloud.iCloudFolder) {
        self.history = history
        self.folder = folder
    }

    /// Never change the container's name: the games are in it, on every player's account.
    nonisolated static func iCloudFolder() -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: "iCloud.SawyerChristensen.Chexx")?
            .appendingPathComponent("Games", isDirectory: true)
    }

    /// Makes the two folders the same, off the main thread. Asked while it is at it, it does so
    /// once more after.
    func sync() {
        watch()
        guard merging == nil else { return isAskedAgain = true }
        merging = Task {
            repeat {
                isAskedAgain = false
                let hasNew = await Task.detached(priority: .utility) { [history, folder] in
                    folder().map(history.merge(withCloud:)) ?? false
                }.value
                if hasNew { arrivals += 1 }
            } while isAskedAgain
            merging = nil
        }
    }

    /// Until the folders are the same, for tests.
    func finish() async {
        await merging?.value
    }

    /// Hears from iCloud, once there is an account, when a file there has changed or come down.
    /// Its own writes are heard too: the merge they ask for finds nothing to do.
    private func watch() {
        guard query == nil, FileManager.default.ubiquityIdentityToken != nil else { return }
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        query.predicate = NSPredicate(format: "%K LIKE '*.txt'", NSMetadataItemFSNameKey)
        self.query = query
        watching = [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate].map { name in
            Task { [weak self] in
                // The app's only such query. It posts on the main thread, where it was started.
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in }) {
                    self?.sync()
                }
            }
        }
        query.start()
    }
}
