import Foundation
import HexChessCore

/// The games played on this device, one small text file each (`GameRecord`), written again at every
/// move, so a game left in the middle is there too. The app shares them with the player's other
/// devices through their iCloud (`merge(withCloud:)`); nobody else ever has them.
///
/// On iPhone and iPad the files are in the App Group's folder, where the iMessage app can leave its
/// games beside the app's. The two never write the same file: a file's name begins with how its
/// game was played.
///
/// Writes happen on the calling thread, as `SavedGames`'s do: a few hundred bytes, once a move.
public struct GameHistory: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// The folder the app and its iMessage app share: "Games", in the App Group's folder; in
    /// Documents on a Mac, which is in no App Group.
    public init(appGroup: String) {
        #if os(macOS)
        let shared: URL? = nil
        #else
        let shared = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
        #endif
        let folder = shared ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        directory = folder.appendingPathComponent("Games", isDirectory: true)
    }

    // MARK: - Reading

    /// Every game, the last played first. A file that cannot be read, such as a newer version's,
    /// is passed over. Reads them all: not for the main thread.
    public func games() -> [GameRecord] {
        files().compactMap(read).filter { !$0.moves.isEmpty }.withoutRepeatedMessages().sorted {
            ($0.playedAt, $0.startedAt, $0.id) > ($1.playedAt, $1.startedAt, $1.id)
        }
    }

    func files() -> [URL] {
        let all = try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        return (all ?? []).filter { $0.pathExtension == Self.fileExtension }
    }

    /// The games played as `opponent` was, the last begun first, each read only as it is come to.
    private func games(like opponent: GameRecord.Opponent) -> some Sequence<GameRecord> {
        files()
            .filter { $0.lastPathComponent.hasPrefix(opponent.filePrefix + "-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .lazy.compactMap(read).filter { !$0.moves.isEmpty }
    }

    func read(_ file: URL) -> GameRecord? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        return try? GameRecord(text: text)
    }

    /// The game `moves` go on from, being picked up again: online the one with its code, and
    /// otherwise, of those against the same opponent that never finished, the one that got
    /// furthest along them. Nil if there is none.
    public func game(leadingTo moves: [Move], against opponent: GameRecord.Opponent, as side: Side?) -> GameRecord? {
        if case .online(_, let code, _) = opponent {
            return games(like: opponent).first {
                if case .online(_, code, _) = $0.opponent { $0.side == side } else { false }
            }
        }
        var furthest: GameRecord?
        for game in games(like: opponent)
        where game.opponent == opponent && game.side == side && game.canGoOn && moves.starts(with: game.moves) {
            // The game as it was left, as a rule the last one begun: no need to read the rest.
            if game.moves.count == moves.count { return game }
            if game.moves.count > furthest?.moves.count ?? -1 { furthest = game }
        }
        return furthest
    }

    // MARK: - Writing

    /// Keeps `game` as it stands: in the file of `record`, the same game earlier, or in a new one.
    /// Nothing is written where nothing has changed.
    @discardableResult
    public func keep(
        _ game: Game, as record: GameRecord?, against opponent: GameRecord.Opponent, side: Side?, at now: Date = .now
    ) -> GameRecord {
        if let record, record.moves == game.moves, record.outcome == game.outcome { return record }
        var next = record ?? GameRecord(
            variant: game.variant.id, opponent: opponent, side: side, moves: [], startedAt: unusedStart(now, opponent),
            playedAt: now)
        next.opponent = opponent
        next.moves = game.moves
        next.outcome = game.outcome
        next.playedAt = GameRecord.date(GameRecord.milliseconds(now))
        write(next)
        return next
    }

    /// Keeps a game played in Messages, as its window opens and at every move made there. A bubble
    /// carries every move but nothing to tell its game by, and who it is with is not kept, so the
    /// game is known by its moves: it goes on from the unfinished one that leads to it. An older
    /// bubble, whose moves some game here has already, adds nothing; nor does an invitation.
    public func keep(_ message: MessageGame, at now: Date = .now) {
        let game = message.game
        guard !game.moves.isEmpty else { return }
        let isKept = games(like: .messages).contains {
            $0.side == message.side && $0.moves.starts(with: game.moves)
                && ($0.moves.count > game.moves.count || game.outcome == nil || $0.outcome == game.outcome)
        }
        guard !isKept else { return }
        let record = self.game(leadingTo: game.moves, against: .messages, as: message.side)
        keep(game, as: record, against: .messages, side: message.side, at: now)
    }

    /// Takes back the last move of a game played in Messages, or the resignation: made here, but its
    /// bubble was deleted from the message field instead of sent, so nobody has it.
    public func takeBack(_ message: MessageGame, at now: Date = .now) {
        guard let record = games(like: .messages).first(where: {
            $0.side == message.side && $0.moves == message.game.moves && $0.outcome == message.game.outcome
        }) else { return }
        let earlier = message.beforeLastMove
        if earlier.moves.isEmpty { return remove(record) }
        keep(earlier, as: record, against: .messages, side: message.side, at: now)
    }

    /// Takes a game away: one taken back to its start. Its file stays, with no moves in it, which no
    /// list shows: gone altogether, the game would come back from the player's other devices.
    public func remove(_ record: GameRecord, at now: Date = .now) {
        var gone = record
        gone.moves = []
        gone.outcome = nil
        gone.playedAt = max(GameRecord.date(GameRecord.milliseconds(now)), record.playedAt + 0.001)
        write(gone)
    }

    private func write(_ record: GameRecord) {
        write(record, to: url(record.id))
    }

    /// False if it could not be written.
    @discardableResult
    func write(_ record: GameRecord, to file: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(record.text().utf8).write(to: file, options: .atomic)
            return true
        } catch {
            print("Could not keep the game \(record.id): \(error)")
            return false
        }
    }

    /// `now`, or the first millisecond after it that no such game began in.
    private func unusedStart(_ now: Date, _ opponent: GameRecord.Opponent) -> Date {
        var start = GameRecord.milliseconds(now)
        while FileManager.default.fileExists(atPath: url("\(opponent.filePrefix)-\(start)").path) { start += 1 }
        return GameRecord.date(start)
    }

    static let fileExtension = "txt"

    private func url(_ id: String) -> URL {
        directory.appendingPathComponent(id).appendingPathExtension(Self.fileExtension)
    }
}

extension GameRecord {
    /// Not finished, or drawn by a rule that a friend on 1.x does not have and may play on past.
    var canGoOn: Bool {
        outcome == nil || outcome == .repetition || outcome == .quietMoveLimit
    }
}
