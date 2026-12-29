import Foundation

/// The app's own folder in the player's iCloud, which their devices share and nobody else can open
/// (Sawyer, December 2026): their past games are in it (`HistoryCloud`), and the games they have won
/// (`WinsCloud`). No server of ours sees it. It is not in the Files app: it is the app's, not the
/// player's to tidy.
///
/// Signed out of iCloud, or with Hex Chess switched off there, there is no folder.
@MainActor
final class PlayerCloud {
    private var listeners: [() -> Void] = []
    private var query: NSMetadataQuery?
    private var watching: [Task<Void, Never>] = []

    /// Never change the container's name: the files are in it, on every player's account. Not for
    /// the main thread: the first time, it may wait for iCloud.
    nonisolated static func folder(_ name: String) -> URL? {
        FileManager.default.url(forUbiquityContainerIdentifier: "iCloud.SawyerChristensen.Chexx")?
            .appendingPathComponent(name, isDirectory: true)
    }

    /// Has `listener` told when a file there has changed or come down, the app's own writes too.
    func tell(_ listener: @escaping () -> Void) {
        listeners.append(listener)
    }

    /// Begins to listen to iCloud, once there is an account: asked at every use, since the player
    /// may sign in to it while the app is open.
    func watch() {
        guard query == nil, FileManager.default.ubiquityIdentityToken != nil else { return }
        let query = NSMetadataQuery()
        query.searchScopes = [NSMetadataQueryUbiquitousDataScope]
        query.predicate = NSPredicate(format: "%K LIKE '*'", NSMetadataItemFSNameKey)
        self.query = query
        watching = [Notification.Name.NSMetadataQueryDidFinishGathering, .NSMetadataQueryDidUpdate].map { name in
            Task { [weak self] in
                // The app's only such query. It posts on the main thread, where it was started.
                for await _ in NotificationCenter.default.notifications(named: name).map({ _ in }) {
                    self?.listeners.forEach { $0() }
                }
            }
        }
        query.start()
    }
}
