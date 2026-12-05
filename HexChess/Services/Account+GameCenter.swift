import Foundation

/// Who is signed in to Game Center on this device.
struct GameCenterPlayer: Equatable, Sendable {
    /// The `teamPlayerID`: the same on every device, and in every game of the same developer.
    let id: String
    /// The name the player goes by in Game Center.
    let alias: String
}

extension Account {
    /// Signs this device in with the Game Center player, each time GameKit says who is signed in.
    ///
    /// The app's half of it: send GameKit's proof and adopt the answer. The server applies the
    /// rules for one player's two accounts in one go (`docs/CLOUDFLARE_PLAN.md` §3.4): a guest's
    /// account becomes the player's, or gives way to the one they have; a 1.x account gets the
    /// player and keeps its rating, achievements and flag; of two accounts with history, the older
    /// is kept and the newer's earnings go into it; an account holding another Game Center player
    /// is someone else's, and the device moves to this player's own. Whichever it is, the account
    /// goes by the player's Game Center alias, which the proof carries.
    ///
    /// With the same player as already this launch, it asks the server nothing.
    ///
    /// - Parameter proof: GameKit's signature, fetched only when it is needed.
    /// - Returns: whether the account changed, so that Game Center needs telling of achievements.
    @discardableResult
    func adoptGameCenter(_ player: GameCenterPlayer, proof: () async throws -> GameCenterProof) async -> Bool {
        if gameCenterPlayer == player, isGameCenterAccount { return false }
        guard !isMovingToGameCenter else { return false }
        isMovingToGameCenter = true
        defer { isMovingToGameCenter = false }

        await launchSignIn?.value
        do {
            let result = try await backend.signIn(.gameCenter(try await proof()))
            adopt(result)
            gameCenterPlayer = player
            defaults.set(player.id, for: .gameCenterPlayerID)
            return result.happened != .signedIn
        } catch {
            print("Error signing in with Game Center: \(error.localizedDescription)")
            return false
        }
    }

    /// A made-up player for a server on the Mac, in place of Game Center, which a simulator under
    /// test does not have (`-devPlayer`). The server treats them as a Game Center player.
    func adoptDevPlayer(named name: String) async {
        await signIn(.dev(name: name))
    }
}
