import Foundation
import Observation

/// The person on this device, as online play needs them.
@MainActor
protocol OnlinePlayer: AnyObject {
    /// Their id on the server. A guest has one too. Nil while nobody is signed in, not even as a
    /// guest, which happens only without a network.
    var playerID: String? { get }
    /// The same, once the sign-in under way at launch has finished.
    func signedIn() async -> String?
    /// A guest has no rating: their games do not count.
    var isGuest: Bool { get }
    /// The server has their new rating, which their profile shows.
    func ratingChanged(to elo: Int)
}

/// The online game the menu offers to resume: 1.x's `mostRecentGameId`, so a game left in 1.x is
/// still there after the update.
@MainActor
@Observable
final class LastOnlineGame {
    /// Nil when there is none. Kept under 1.x's key, so a game begun on 1.x can be resumed.
    var code: String? {
        didSet { defaults.set(code, for: .mostRecentGameId) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        code = defaults.string(for: .mostRecentGameId).flatMap { $0.isEmpty ? nil : $0 }
    }
}
