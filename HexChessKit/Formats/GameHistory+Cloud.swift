import Foundation

/// The player's games on all their devices (Sawyer, December 2026). Each device plays, writes and
/// reads its own folder alone, so that no game waits for iCloud and none is lost without it; now
/// and then that folder and one in the player's iCloud, which their devices share, are made to hold
/// the same games. Only the app does so: what the iMessage app leaves in the device's folder goes
/// with the rest.
extension GameHistory {
    /// Makes this folder and `cloud`, the one in iCloud, hold the same games. Of a game that both
    /// have, the one played last stands, whichever is longer: a move may have been taken back. True
    /// if this folder has changed. Reads every file in both: not for the main thread.
    ///
    /// A file that is still to come down from iCloud, or that this version cannot read, is left
    /// alone on both sides. Nothing is ever deleted for being missing on the other side: an iCloud
    /// signed out of looks just like an empty one. A game taken back to its start is known instead
    /// by its record, which has no moves (`remove`).
    @discardableResult
    public func merge(withCloud cloud: URL) -> Bool {
        let cloud = CloudFolder(cloud)
        let mine = Set(files().map(\.lastPathComponent)), shared = cloud.names(ending: "." + Self.fileExtension)
        var hasChanged = false
        for name in mine.union(shared) {
            let here = directory.appendingPathComponent(name)
            // This device's last, since the game may be going on.
            let theirs = shared.contains(name) ? Self.record(name, in: cloud) : nil
            let ours = mine.contains(name) ? read(here) : nil
            if shared.contains(name), theirs == nil { continue }
            if mine.contains(name), ours == nil { continue }

            switch (ours, theirs) {
            case (let ours?, let theirs?) where ours.isOlder(than: theirs):
                hasChanged = write(theirs, to: here) || hasChanged
            case (let ours?, let theirs?) where theirs.isOlder(than: ours):
                Self.write(ours, to: name, in: cloud)
            case (nil, let theirs?) where !theirs.moves.isEmpty:
                hasChanged = write(theirs, to: here) || hasChanged
            case (let ours?, nil) where !ours.moves.isEmpty:
                Self.write(ours, to: name, in: cloud)
            default:
                break
            }
        }
        return hasChanged
    }

    /// A game in iCloud's folder; nil where it is still to come down, or cannot be read.
    private static func record(_ name: String, in cloud: CloudFolder) -> GameRecord? {
        cloud.text(of: name).flatMap { try? GameRecord(text: $0) }
    }

    private static func write(_ record: GameRecord, to name: String, in cloud: CloudFolder) {
        if let text = try? record.text() { cloud.write(text, to: name) }
    }
}

extension GameRecord {
    /// Played before `other`, the same game on another device. Two that differ and were played in
    /// the same millisecond are put in an order all the same, so that every device keeps the same one.
    fileprivate func isOlder(than other: GameRecord) -> Bool {
        guard self != other else { return false }
        if playedAt != other.playedAt { return playedAt < other.playedAt }
        if moves.count != other.moves.count { return moves.count < other.moves.count }
        return ((try? text()) ?? "") < ((try? other.text()) ?? "")
    }
}

// MARK: - Messages

extension [GameRecord] {
    /// A game played in Messages on two of the player's devices, each of which began a file of it
    /// before it had the other's, is one game: the one that got furthest. They are known for the
    /// same as bubbles are, by their moves (`GameHistory.keep`).
    func withoutRepeatedMessages() -> [GameRecord] {
        let messages = filter { $0.opponent == .messages }
        guard messages.count > 1 else { return self }
        return filter { game in
            game.opponent != .messages || !messages.contains { game.isRepeated(by: $0) }
        }
    }
}

extension GameRecord {
    fileprivate func isRepeated(by other: GameRecord) -> Bool {
        guard id != other.id, side == other.side, variant == other.variant,
              other.moves.count >= moves.count, other.moves.starts(with: moves) else { return false }
        if moves.count == other.moves.count, outcome == other.outcome {
            return (other.startedAt, other.id) < (startedAt, id)
        }
        return canGoOn && (other.moves.count > moves.count || outcome == nil)
    }
}
