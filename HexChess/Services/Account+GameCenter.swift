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

    /// Keeps `photo`, `player`'s Game Center photo made small (`NearbyPhoto`), on the device, for
    /// games nearby, which may be played where it cannot be loaded.
    func keepNearbyPhoto(_ photo: Data, of player: GameCenterPlayer) {
        defaults.set(photo, for: .nearbyPhoto)
        defaults.set(player.id, for: .nearbyPhotoPlayerID)
    }

    /// Keeps the Google account's picture, made small (`NearbyPhoto`), on the device for games
    /// nearby, as Game Center's is: loaded once for each picture the server names, whenever it
    /// names one this device has not kept.
    func keepGooglePicture() {
        guard let url = profileImageURL, url != loadingPicture,
              url.absoluteString != defaults.string(for: .nearbyGooglePhotoURL) else { return }
        loadingPicture = url
        Task {
            let photo = await smallPicture(url)
            if loadingPicture == url { loadingPicture = nil }
            // Not if the account has moved on to another picture, or none, while it loaded.
            guard let photo, profileImageURL == url else { return }
            defaults.set(photo, for: .nearbyGooglePhoto)
            defaults.set(url.absoluteString, for: .nearbyGooglePhotoURL)
        }
    }

    /// The photo the player nearby sees: the profile's picture (`picture`), as it was kept on this
    /// device, the Google account's where one is linked, else the Game Center player's this account
    /// is. Nil for a guest, or if theirs has never loaded on this device. Asks nothing of the
    /// server, so it is there offline.
    var nearbyPhoto: Data? {
        guard isLoggedIn else { return nil }
        if let url = profileImageURL, url.absoluteString == defaults.string(for: .nearbyGooglePhotoURL),
           let google = defaults.data(for: .nearbyGooglePhoto) {
            return google
        }
        guard let id = defaults.string(for: .gameCenterPlayerID),
              id == defaults.string(for: .nearbyPhotoPlayerID) else { return nil }
        return defaults.data(for: .nearbyPhoto)
    }

    /// The player's picture, as their own seat in a game and the profile show it: their Google
    /// account's where one is linked, else their Game Center photo. None for a guest. Opponents and
    /// the leaderboard are shown the same one (`WorkerServer`).
    var picture: PlayerPhoto? {
        profileImageURL.map { .url($0) } ?? nearbyPhoto.map { .jpeg($0) }
    }

    /// A made-up player for a server on the Mac, in place of Game Center, which a simulator under
    /// test does not have (`-devPlayer`). The server treats them as a Game Center player.
    func adoptDevPlayer(named name: String) async {
        await signIn(.dev(name: name))
    }
}
