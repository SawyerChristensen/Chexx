import Foundation

/// A way into an account. Firebase's provider ids.
enum AccountProvider: String, Sendable {
    /// How players sign in from 2.0 on, where Game Center is on.
    case gameCenter = "gc.apple.com"
    /// Kept for Android, which reaches the same account through it.
    case google = "google.com"
    /// For a player without Game Center. Taken off an account that gets Game Center.
    case apple = "apple.com"
    /// 1.x's email and password; 2.0 no longer signs anyone in with them. Taken off an account that
    /// gets Game Center.
    case password
}

/// Who the server knows this device as. A guest is signed in anonymously: they can play online,
/// but keep no rating, no achievements on the server and no profile.
struct AccountUser: Equatable {
    let id: String
    var isGuest: Bool
    var email: String?
    /// From the sign-in provider, when it gives one.
    var name: String?
    var photoURL: URL?
    var providers: Set<AccountProvider> = []
    /// When the account was made. Nil when the server does not say.
    var created: Date?
}

/// An account found holding this device's Game Center player while another is signed in here:
/// made on another device. Looked at without signing in to it.
struct HeldAccount {
    let id: String
    let created: Date?
    /// Its document, if it has one.
    let document: [String: Any]?
}

/// What linking Game Center to the account signed in here came to.
enum GameCenterLink {
    /// The account holds this device's Game Center player now, or did already.
    case linked
    /// The account holds a different Game Center player: it is someone else's.
    case anotherPlayer
    /// The Game Center player has an account of their own already.
    case heldElsewhere(HeldAccount)
}

enum AccountError: Error, Equatable {
    /// The Google account to be linked has a Hex Chess account of its own.
    case googleAccountInUse
    /// The provider's own message, shown as it is.
    case other(String)

    /// What the profile screen shows.
    var message: String {
        switch self {
        case .googleAccountInUse:
            return String(localized: "That Google account already has its own Hex Chess account.")
        case .other(let message): return message
        }
    }
}

/// Signing in and out, and the signed-in player's document on the server (`users/{id}`, which 1.x
/// and the Cloud Functions read too).
///
/// `FirebaseAccountBackend` is the live one. `OfflineAccountBackend` stands in under test.
@MainActor
protocol AccountBackend: AnyObject {
    /// Nil until someone is signed in, a guest included.
    var user: AccountUser? { get }

    func signInAsGuest() async throws
    func signInWithGoogle() async throws -> AccountUser
    /// - Parameters:
    ///   - idToken: the identity token Apple handed the app.
    ///   - nonce: the unhashed nonce the request carried, hashed.
    func signInWithApple(idToken: String, nonce: String, givenName: String?) async throws -> AccountUser
    func signOut() throws
    /// Deletes the player's document, then the user.
    func deleteUser() async throws

    // MARK: Game Center

    /// Adds the Game Center player signed in on this device to the account signed in here.
    func linkGameCenter() async throws -> GameCenterLink
    /// Signs in to the Game Center player's account, making one if they have none. The guest
    /// this device was is deleted; so, with `deletingThisAccount`, is any other account it was,
    /// document first, and its document is put back if signing in fails.
    func signInWithGameCenter(deletingThisAccount: Bool) async throws -> AccountUser
    /// Deletes the account `linkGameCenter()` found holding the Game Center player, document
    /// first, which frees the player to be linked here.
    func deleteGameCenterAccount() async throws
    /// Takes a way in off the account signed in here.
    func unlink(_ provider: AccountProvider) async throws -> AccountUser
    /// Adds a Google account to the account signed in here, for signing in to it on Android.
    /// Throws `AccountError.googleAccountInUse` for one that has an account of its own.
    func linkGoogle() async throws -> AccountUser

    // MARK: The player's document

    func document(of id: String) async throws -> [String: Any]?
    /// Replaces the whole document.
    func setDocument(_ fields: [String: Any], of id: String) async throws
    /// Changes the fields given; a dotted key reaches into a map.
    func updateDocument(_ fields: [String: Any], of id: String) async throws
    /// Takes the fields named out of the document.
    func removeFields(_ names: [String], of id: String) async throws
}

/// No server: one guest for the whole launch, whose documents live in memory. What the app runs on
/// under UI test and while it hosts the unit tests, so that no test reaches Firebase.
@MainActor
final class OfflineAccountBackend: AccountBackend {
    private(set) var user: AccountUser?
    private(set) var documents: [String: [String: Any]]

    /// A guest, unless a UI test asks for a player signed in already (`AppEnvironment`).
    init(user: AccountUser = AccountUser(id: UUID().uuidString, isGuest: true),
         documents: [String: [String: Any]] = [:]) {
        self.user = user
        self.documents = documents
    }

    func signInAsGuest() async throws {}
    func signInWithGoogle() async throws -> AccountUser { throw Self.offline }
    func signInWithApple(idToken: String, nonce: String, givenName: String?) async throws -> AccountUser {
        throw Self.offline
    }
    func signOut() throws {}
    func deleteUser() async throws {}

    func linkGameCenter() async throws -> GameCenterLink { throw Self.offline }
    func signInWithGameCenter(deletingThisAccount: Bool) async throws -> AccountUser { throw Self.offline }
    func deleteGameCenterAccount() async throws { throw Self.offline }
    func unlink(_ provider: AccountProvider) async throws -> AccountUser { throw Self.offline }
    func linkGoogle() async throws -> AccountUser { throw Self.offline }

    func document(of id: String) async throws -> [String: Any]? { documents[id] }
    func setDocument(_ fields: [String: Any], of id: String) async throws { documents[id] = fields }
    func updateDocument(_ fields: [String: Any], of id: String) async throws {
        documents[id, default: [:]].merge(fields) { $1 }
    }
    func removeFields(_ names: [String], of id: String) async throws {
        for name in names { documents[id]?[name] = nil }
    }

    private static let offline = AccountError.other("Signing in needs the internet.")
}
