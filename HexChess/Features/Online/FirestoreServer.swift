import FirebaseFirestore
import Foundation
import HexChessCore

/// Online games on Firestore, the project 1.x uses.
///
/// Writes what 1.x writes, field for field, adding the server's clock as `lastUpdated` where 1.x
/// does. Built only by `AppComposition`, and only when Firebase is configured.
@MainActor
final class FirestoreServer: OnlineServer {
    private let db = Firestore.firestore()

    private func gameRef(_ code: String) -> DocumentReference { db.collection("games").document(code) }
    private func userRef(_ id: String) -> DocumentReference { db.collection("users").document(id) }
    private func queueRef(_ id: String) -> DocumentReference { db.collection("matchmakingQueue").document(id) }
    private var now: FieldValue { FieldValue.serverTimestamp() }

    // MARK: - Games

    func game(_ code: String) async throws -> OnlineGameDocument? {
        try await gameRef(code).getDocument().data().flatMap(OnlineGameDocument.init(fields:))
    }

    /// Looks before it writes, as 1.x does. Two players making the same code in the same instant,
    /// one chance in 300 million, is left to the server's rules.
    func create(_ game: OnlineGameDocument, code: String) async throws -> Bool {
        let ref = gameRef(code)
        guard try await !ref.getDocument().exists else { return false }
        var fields = game.fields
        fields["lastUpdated"] = now
        try await ref.setData(fields)
        return true
    }

    func join(_ code: String, as seat: OnlineGameDocument.Seat) async throws {
        var fields = OnlineGameDocument.joinFields(seat)
        fields["lastUpdated"] = now
        try await gameRef(code).updateData(fields)
    }

    func send(_ moves: [Move], to code: String) async throws {
        try await gameRef(code).updateData(["hexPgn": try OnlineGameDocument.hexPgn(moves), "lastUpdated": now])
    }

    func markReadyToDelete(_ code: String) async throws {
        try await gameRef(code).updateData(["readyToDelete": true])
    }

    func delete(_ code: String) async throws {
        try await gameRef(code).delete()
    }

    func watch(_ code: String, onChange: @escaping @MainActor (OnlineGameDocument?) -> Void) -> any OnlineWatch {
        let listener = gameRef(code).addSnapshotListener { snapshot, error in
            if let error { return print("Could not watch game \(code): \(error)") }
            let game = snapshot?.data().flatMap(OnlineGameDocument.init(fields:))
            // Firestore calls back on the main queue.
            MainActor.assumeIsolated { onChange(game) }
        }
        return FirestoreWatch(listener)
    }

    // MARK: - Matchmaking

    func enterQueue(_ playerID: String, elo: Int) async throws {
        try await queueRef(playerID).setData(["uid": playerID, "elo": elo, "timestamp": now])
    }

    func watchQueue(_ playerID: String, onMatch: @escaping @MainActor (String) -> Void) -> any OnlineWatch {
        let listener = queueRef(playerID).addSnapshotListener { snapshot, error in
            if let error { return print("Could not watch the matchmaking queue: \(error)") }
            guard let code = snapshot?.data()?["matchedGameId"] as? String else { return }
            MainActor.assumeIsolated { onMatch(code) }
        }
        return FirestoreWatch(listener)
    }

    func leaveQueue(_ playerID: String) async throws {
        try await queueRef(playerID).delete()
    }

    // MARK: - Players

    func profile(of playerID: String) async throws -> PlayerProfile? {
        try await userRef(playerID).getDocument().data().map(PlayerProfile.init(fields:))
    }

    func elo(of playerID: String) async throws -> Int? {
        try await userRef(playerID).getDocument().data()?["eloScore"] as? Int
    }

    func setElo(_ elo: Int, of playerID: String) async throws {
        try await userRef(playerID).updateData(["eloScore": elo])
    }

    func leaderboard(limit: Int) async throws -> [LeaderboardEntry] {
        let snapshot = try await db.collection("users")
            .order(by: "eloScore", descending: true).limit(to: limit).getDocuments()
        return snapshot.documents.compactMap { LeaderboardEntry(id: $0.documentID, fields: $0.data()) }
    }
}

private final class FirestoreWatch: OnlineWatch {
    private let listener: any ListenerRegistration

    init(_ listener: any ListenerRegistration) { self.listener = listener }

    func cancel() { listener.remove() }
}
