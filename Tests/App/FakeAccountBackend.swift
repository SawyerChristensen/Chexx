import Foundation
@testable import HexChess

/// A server that signs anyone in, and remembers what it was asked.
///
/// This device's Game Center player belongs to `gameCenterHolder`, or to no account yet; an
/// account holds a Game Center player when `.gameCenter` is among its providers.
@MainActor
final class FakeAccountBackend: AccountBackend {
    var user: AccountUser?
    var documents: [String: [String: Any]] = [:]
    /// The account that has this device's Game Center player, if one has.
    var gameCenterHolder: AccountUser?
    /// Whether the Google account the player picks has an account of its own.
    var googleAccountInUse = false
    private(set) var guestSignIns = 0
    /// The accounts deleted, in order.
    private(set) var deleted: [String] = []

    func signInAsGuest() async throws {
        guestSignIns += 1
        user = AccountUser(id: "guest\(guestSignIns)", isGuest: true)
    }

    func signInWithGoogle() async throws -> AccountUser {
        signedIn(AccountUser(id: "google", isGuest: false, email: "ana@example.com", name: "Ana",
                             photoURL: URL(string: "https://example.com/ana.png"), providers: [.google]))
    }

    func signInWithApple(idToken: String, nonce: String, givenName: String?) async throws -> AccountUser {
        signedIn(AccountUser(id: "apple", isGuest: false, name: givenName, providers: [.apple]))
    }

    func signOut() throws { user = nil }
    func deleteUser() async throws {
        if let id = user?.id { delete(id) }
        user = nil
    }

    func linkGameCenter() async throws -> GameCenterLink {
        guard var current = user else { throw AccountError.other("No one is signed in.") }
        if current.providers.contains(.gameCenter) {
            return gameCenterHolder?.id == current.id ? .linked : .anotherPlayer
        }
        if let holder = gameCenterHolder {
            return .heldElsewhere(HeldAccount(id: holder.id, created: holder.created, document: documents[holder.id]))
        }
        current.providers.insert(.gameCenter)
        current.isGuest = false
        gameCenterHolder = current
        user = current
        return .linked
    }

    func signInWithGameCenter(deletingThisAccount: Bool) async throws -> AccountUser {
        if let previous = user, previous.isGuest || deletingThisAccount { delete(previous.id) }
        let holder = gameCenterHolder
            ?? AccountUser(id: "gameCenter", isGuest: false, providers: [.gameCenter], created: .now)
        gameCenterHolder = holder
        return signedIn(holder)
    }

    func deleteGameCenterAccount() async throws {
        guard let holder = gameCenterHolder else { return }
        delete(holder.id)
        gameCenterHolder = nil
    }

    func unlink(_ provider: AccountProvider) async throws -> AccountUser {
        guard var current = user else { throw AccountError.other("No one is signed in.") }
        current.providers.remove(provider)
        return signedIn(current)
    }

    func linkGoogle() async throws -> AccountUser {
        if googleAccountInUse { throw AccountError.googleAccountInUse }
        guard var current = user else { throw AccountError.other("No one is signed in.") }
        current.providers.insert(.google)
        return signedIn(current)
    }

    func document(of id: String) async throws -> [String: Any]? { documents[id] }
    func setDocument(_ fields: [String: Any], of id: String) async throws { documents[id] = fields }
    func updateDocument(_ fields: [String: Any], of id: String) async throws {
        // Firestore's dotted keys, one level deep.
        for (key, value) in fields {
            let parts = key.split(separator: ".", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                var map = documents[id]?[parts[0]] as? [String: Any] ?? [:]
                map[parts[1]] = value
                documents[id, default: [:]][parts[0]] = map
            } else {
                documents[id, default: [:]][key] = value
            }
        }
    }
    func removeFields(_ names: [String], of id: String) async throws {
        for name in names { documents[id]?[name] = nil }
    }

    private func delete(_ id: String) {
        documents[id] = nil
        deleted.append(id)
    }

    private func signedIn(_ user: AccountUser) -> AccountUser {
        self.user = user
        return user
    }
}
