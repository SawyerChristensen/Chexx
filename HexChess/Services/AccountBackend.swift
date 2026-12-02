import Foundation

/// Who the server knows this device as. A guest is signed in anonymously: they can play online,
/// but keep no rating, no achievements on the server and no profile.
struct AccountUser: Equatable {
    let id: String
    let isGuest: Bool
    var email: String?
    var isEmailVerified: Bool
    /// From the sign-in provider, when it gives one.
    var name: String?
    var photoURL: URL?
}

enum AccountError: Error, Equatable {
    case wrongPassword
    case invalidEmail
    /// The provider's own message, shown as it is.
    case other(String)

    /// What the profile screen shows. 1.x's wording.
    var message: String {
        switch self {
        case .wrongPassword: return "The password is incorrect. Please try again."
        case .invalidEmail: return "The email format is invalid."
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
    /// Throws `AccountError.wrongPassword` or `.invalidEmail` when there is no point in registering.
    func signIn(email: String, password: String) async throws -> AccountUser
    /// Makes an account and sends the email that verifies it.
    func register(email: String, password: String) async throws -> AccountUser
    func sendVerificationEmail() async throws
    /// The user as the server has them now. Verifying happens in a mail client, away from the app.
    func reloadUser() async throws -> AccountUser?
    func sendPasswordReset(to email: String) async throws
    func signOut() throws
    /// Deletes the player's document, then the user.
    func deleteUser() async throws

    func document(of id: String) async throws -> [String: Any]?
    /// Replaces the whole document.
    func setDocument(_ fields: [String: Any], of id: String) async throws
    /// Changes the fields given; a dotted key reaches into a map.
    func updateDocument(_ fields: [String: Any], of id: String) async throws
}

/// No server: one guest for the whole launch, whose documents live in memory. What the app runs on
/// under UI test and while it hosts the unit tests, so that no test reaches Firebase.
@MainActor
final class OfflineAccountBackend: AccountBackend {
    private(set) var user: AccountUser? = AccountUser(
        id: UUID().uuidString, isGuest: true, email: nil, isEmailVerified: true)
    private(set) var documents: [String: [String: Any]] = [:]

    func signInAsGuest() async throws {}
    func signInWithGoogle() async throws -> AccountUser { throw Self.offline }
    func signInWithApple(idToken: String, nonce: String, givenName: String?) async throws -> AccountUser {
        throw Self.offline
    }
    func signIn(email: String, password: String) async throws -> AccountUser { throw Self.offline }
    func register(email: String, password: String) async throws -> AccountUser { throw Self.offline }
    func sendVerificationEmail() async throws { throw Self.offline }
    func reloadUser() async throws -> AccountUser? { user }
    func sendPasswordReset(to email: String) async throws { throw Self.offline }
    func signOut() throws {}
    func deleteUser() async throws {}

    func document(of id: String) async throws -> [String: Any]? { documents[id] }
    func setDocument(_ fields: [String: Any], of id: String) async throws { documents[id] = fields }
    func updateDocument(_ fields: [String: Any], of id: String) async throws {
        documents[id, default: [:]].merge(fields) { $1 }
    }

    private static let offline = AccountError.other("Signing in needs the internet.")
}
