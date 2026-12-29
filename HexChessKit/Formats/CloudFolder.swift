import Foundation

/// A folder in the player's own iCloud, whose files their devices share: small texts, read and
/// written so that iCloud and the app never have one half done. Not for the main thread.
public struct CloudFolder: Sendable {
    public let url: URL

    public init(_ url: URL) {
        self.url = url
    }

    /// The files whose names end in `ending`, those not on this device yet among them: on an older
    /// system each of those is a stand-in, a hidden file named after it.
    public func names(ending: String) -> Set<String> {
        let all = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)) ?? []
        return Set(all.map { file in
            let name = file.lastPathComponent
            return name.hasPrefix(".") && name.hasSuffix(".icloud") ? String(name.dropFirst().dropLast(7)) : name
        }.filter { $0.hasSuffix(ending) && !$0.hasPrefix(".") })
    }

    /// What a file says; nil, and asked for, where its newest version is not on this device.
    public func text(of name: String) -> String? {
        let file = url.appendingPathComponent(name)
        let status = try? file.resourceValues(forKeys: [.ubiquitousItemDownloadingStatusKey])
        if let status = status?.ubiquitousItemDownloadingStatus, status != .current {
            try? FileManager.default.startDownloadingUbiquitousItem(at: file)
            return nil
        }
        var text: String?
        NSFileCoordinator().coordinate(readingItemAt: file, options: .withoutChanges, error: nil) {
            text = try? String(contentsOf: $0, encoding: .utf8)
        }
        return text
    }

    public func write(_ text: String, to name: String) {
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let file = url.appendingPathComponent(name)
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: nil) {
            try? Data(text.utf8).write(to: $0, options: .atomic)
        }
    }
}
