import Foundation

/// Who is signed in to Game Center on this device.
struct GameCenterPlayer: Equatable, Sendable {
    /// The `teamPlayerID`: the same on every device, and in every game of the same developer.
    let id: String
    /// The name the player goes by in Game Center.
    let alias: String
}

extension Account {
    /// Makes the account signed in here the Game Center player's, the first time the app sees them.
    ///
    /// - A guest's account gets the player and becomes theirs.
    /// - A 1.x account (Apple, Google or email) gets the player too and keeps the rating, the
    ///   achievements and the flag. Apple and email come off it, since Game Center does their
    ///   work now; Google stays, for Android.
    /// - Whichever account it is, it goes by the player's Game Center alias from then on
    ///   (`takeGameCenterName`): a 1.x name gives way to it.
    /// - If the player has an account already, made on another device, the two become one: the
    ///   older is kept, with its rating, and the newer's achievements are added to it. A guest has
    ///   nothing to add, and simply moves in.
    /// - If the account holds a different Game Center player, it is someone else's: the app signs
    ///   in to this player's own account instead, and forgets the other's here.
    ///
    /// Runs each time GameKit says who is signed in; with the same player as last time, it asks
    /// the server nothing, unless they have changed their alias since.
    ///
    /// - Returns: whether the account changed, so that Game Center needs telling of achievements.
    @discardableResult
    func adoptGameCenter(_ player: GameCenterPlayer) async -> Bool {
        if isGameCenterAccount, defaults.string(for: .gameCenterPlayerID) == player.id {
            gameCenterPlayer = player
            takeGameCenterName()
            return false
        }
        guard !isMovingToGameCenter else { return false }
        isMovingToGameCenter = true
        defer { isMovingToGameCenter = false }

        await guestSignIn?.value
        do {
            try await moveToGameCenter()
            defaults.set(player.id, for: .gameCenterPlayerID)
            gameCenterPlayer = player
            await loadFromServer()
            syncTurnNotifications()
            return true
        } catch {
            print("Error moving the account to Game Center: \(error.localizedDescription)")
            return false
        }
    }

    /// The name a Game Center player goes by: their alias. Nil for anyone else, and before GameKit
    /// has said who is signed in.
    var gameCenterName: String? {
        guard isGameCenterAccount, let alias = gameCenterPlayer?.alias, !alias.isEmpty else { return nil }
        return alias
    }

    /// Names a Game Center player after their alias, on the server too, so that the profile, the
    /// leaderboard and their opponents all say it. They cannot change it here (the profile offers
    /// no pencil), and a name changed elsewhere, on Android say, gives way to it the next time
    /// this device loads the profile. A player without Game Center keeps the name they chose.
    func takeGameCenterName() {
        guard let gameCenterName, gameCenterName != displayName || defaults.string(for: .displayName) != gameCenterName
        else { return }
        rename(to: gameCenterName)
    }

    private func moveToGameCenter() async throws {
        guard let current = backend.user else {
            signedIn(try await backend.signInWithGameCenter(deletingThisAccount: false))
            return
        }
        switch try await backend.linkGameCenter() {
        case .linked:
            try await dropProvidersGameCenterReplaces()
        case .anotherPlayer:
            forget()
            signedIn(try await backend.signInWithGameCenter(deletingThisAccount: false))
        case .heldElsewhere where current.isGuest:
            // The guest goes; nothing of theirs is on the server.
            signedIn(try await backend.signInWithGameCenter(deletingThisAccount: false))
        case .heldElsewhere(let held) where Self.keepsTheirs(held, over: current):
            let mine = try await backend.document(of: current.id)
            let user = try await backend.signInWithGameCenter(deletingThisAccount: true)
            signedIn(user)
            if let mine, held.document != nil {
                try await backend.updateDocument(Self.earnings(of: mine, over: held.document), of: user.id)
            }
        case .heldElsewhere(let held):
            try await backend.deleteGameCenterAccount()
            guard case .linked = try await backend.linkGameCenter() else {
                throw AccountError.other("Game Center was still held after its account was deleted.")
            }
            let ours = try await backend.document(of: current.id)
            if let theirs = held.document, ours != nil {
                try await backend.updateDocument(Self.earnings(of: theirs, over: ours), of: current.id)
            }
            try await dropProvidersGameCenterReplaces()
        }
        if let user = backend.user { signedIn(user) }
    }

    /// Game Center is an Apple account already, and 2.0 signs no one in with a password.
    private func dropProvidersGameCenterReplaces() async throws {
        guard let user = backend.user, user.providers.contains(.gameCenter) else { return }
        for provider in [AccountProvider.apple, .password] where user.providers.contains(provider) {
            _ = try await backend.unlink(provider)
        }
    }

    /// Of two accounts of one player's, the older is kept: it is the one with the history. The
    /// one signed in here, unless the other is surely older and has a document to keep.
    static func keepsTheirs(_ held: HeldAccount, over current: AccountUser) -> Bool {
        guard held.document != nil, let theirs = held.created, let mine = current.created else { return false }
        return theirs < mine
    }

    /// The fields that add what `theirs` earned to the document `ours`: their achievements, the
    /// greater win count, both sets of winning openings, and their flag if ours has none. Not the
    /// rating: the kept account's stands.
    static func earnings(of theirs: [String: Any], over ours: [String: Any]?) -> [String: Any] {
        var fields: [String: Any] = [:]
        for (id, unlocked) in theirs["achievements"] as? [String: Bool] ?? [:] where unlocked {
            fields["achievements.\(id)"] = true
        }
        let theirProgress = theirs["achievementProgress"] as? [String: Any] ?? [:]
        let ourProgress = ours?["achievementProgress"] as? [String: Any] ?? [:]
        let theirWins = theirProgress["totalWins"] as? Int ?? 0
        if theirWins > ourProgress["totalWins"] as? Int ?? 0 {
            fields["achievementProgress.totalWins"] = theirWins
        }
        let ourOpenings = Set(ourProgress["winningOpenings"] as? [String] ?? [])
        let openings = ourOpenings.union(theirProgress["winningOpenings"] as? [String] ?? [])
        if openings != ourOpenings {
            fields["achievementProgress.winningOpenings"] = openings.sorted()
        }
        if (ours?["country"] as? String ?? "").isEmpty, let country = theirs["country"] as? String,
           !country.isEmpty {
            fields["country"] = country
        }
        return fields
    }
}
