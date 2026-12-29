import Foundation

/// The games won in the iMessage app, on their way to the app, where they count toward the
/// achievements for winning many (Hexathon and Hextraordinary; Sawyer, December 2026), and those
/// won in Messages on the player's other devices, on their way back.
///
/// The app cannot read what its iMessage app keeps for itself, and the iMessage app reaches no
/// iCloud, so they leave their counts for each other in the App Group's defaults. Each writes
/// numbers of its own and only reads the other's: the iMessage app how many games it has ever won,
/// the app how many of those it has had, and how many were won elsewhere. So a win is counted
/// once, whichever of the two is running, and none is lost between them.
///
/// A Mac has no iMessage app, so there is never anything to take.
@MainActor
public struct MessagesWins {
    /// The games one device's iMessage app has won.
    public struct Count: Codable, Equatable, Sendable {
        public var won: Int
        /// Of those, the ones the other person gave up (`MessageLink.fingerprint`). Such a win
        /// comes in a bubble, which every device of the player's may open and count; one on the
        /// board is counted only where it is made.
        public var resigned: [String]

        public init(won: Int, resigned: [String] = []) {
            self.won = won
            self.resigned = resigned
        }
    }

    /// The iMessage app's, in the App Group: every game it has won.
    private static let wonKey = "messagesWins"
    private static let resignedKey = "messagesWinsResigned"
    /// The app's, in the App Group: the games won in Messages on the player's other devices alone.
    private static let elsewhereKey = "messagesWinsElsewhere"
    /// The app's, in its own defaults: how many of those it has taken.
    private static let takenKey = "messagesWinsTaken"
    private static let resignedTakenKey = "messagesWinsResignedTaken"

    private let shared: UserDefaults

    public init(shared: UserDefaults = .appGroup) {
        self.shared = shared
    }

    // MARK: - The iMessage app's side

    /// It has won `total` games, this one included; `resigned` are the newest of those the other
    /// person gave up.
    public func leave(_ total: Int, resigned: [String] = []) {
        let known = shared.stringArray(forKey: Self.resignedKey) ?? []
        let new = resigned.filter { !known.contains($0) }
        if !new.isEmpty { shared.set(known + new, forKey: Self.resignedKey) }
        guard shared.object(forKey: Self.wonKey) as? Int != total else { return }
        shared.set(total, forKey: Self.wonKey)
    }

    /// The games won in Messages on the player's other devices and not on this one, as the app last
    /// heard.
    public var elsewhere: Int { shared.integer(forKey: Self.elsewhereKey) }

    // MARK: - The app's side

    /// What the iMessage app has left; nil where it has never been opened.
    public var count: Count? {
        (shared.object(forKey: Self.wonKey) as? Int).map {
            Count(won: $0, resigned: shared.stringArray(forKey: Self.resignedKey) ?? [])
        }
    }

    /// How many games have been won in Messages since it last asked, but for those the player's
    /// `other` devices have counted. The first time, that is every game ever won there. `own` is
    /// the app's own defaults, where it keeps its place.
    public func take(keptIn own: UserDefaults, besides others: [Count] = []) -> Int {
        guard let count else { return 0 }
        let taken = own.integer(forKey: Self.takenKey)
        guard count.won != taken else { return 0 }
        let new = count.resigned.dropFirst(own.integer(forKey: Self.resignedTakenKey))
        let counted = Set(others.flatMap(\.resigned)).intersection(new).count
        own.set(count.won, forKey: Self.takenKey)
        own.set(count.resigned.count, forKey: Self.resignedTakenKey)
        // Fewer than before: the iMessage app's count began again, so the app's place does too.
        return max(0, count.won - taken - counted)
    }

    /// Tells the iMessage app of the games won in Messages on the player's `other` devices, each
    /// once, for the number it shows.
    public func hear(of others: [Count]) {
        let all = others + [count ?? Count(won: 0)]
        let resigned = all.map { Set($0.resigned) }
        let repeated = resigned.reduce(0) { $0 + $1.count } - resigned.reduce(into: Set()) { $0.formUnion($1) }.count
        let elsewhere = max(0, others.reduce(0) { $0 + $1.won } - repeated)
        if elsewhere != self.elsewhere { shared.set(elsewhere, forKey: Self.elsewhereKey) }
    }
}
