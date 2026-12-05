//
//  AchievementManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 1/2/25.
//

import Foundation

struct Achievement: Identifiable, Codable {
    let id: String          // "hex_machina"
    var title: String {     // "Hex Machina"
        NSLocalizedString("ach_\(id)_title", comment: "")
    }
    var description: String {   // "Checkmate the CPU"
        NSLocalizedString("ach_\(id)_description", comment: "")
    }
    var isUnlocked: Bool    // false by default; set to true when unlocked
}

import SwiftUI

/// What this player has earned, kept on the device, reported to Game Center, and copied to their
/// document on the server so that it survives a reinstall. `AppComposition` builds the one there is.
@MainActor
final class AchievementManager: ObservableObject {
    /// Built from `AchievementID.allCases`, in declaration order — which is the order the
    /// profile screen lists them in, and which an 82-line hand-written array used to repeat
    /// id by id. Keeping both meant a fourth place that had to agree with the other three
    /// (see `scripts/check_achievement_ids.py`); the enum is now the only source, so adding
    /// an achievement is one case rather than two edits that nothing checked.
    @Published var achievements: [Achievement] = AchievementID.allCases.map {
        Achievement(id: $0.rawValue, isUnlocked: false)
    }

    private let account: Account
    private let gameCenter: GameCenterManager

    init(account: Account, gameCenter: GameCenterManager) {
        self.account = account
        self.gameCenter = gameCenter
        // Load achievements from UserDefaults and update the local array
        for i in 0..<achievements.count {
            achievements[i].isUnlocked = UserDefaults.standard.bool(forKey: achievements[i].id)
        }
    }

    // Firestore (Load)
    func loadUserAchievements() {
        Task {
            if let data = await account.document() { merge(data) }
        }
    }

    /// After the account moves to Game Center (`Account.adoptGameCenter`): the server's
    /// achievements and this device's become one set, on both, and Game Center hears of every one,
    /// quietly, since none is new.
    func syncWithGameCenter() async {
        let data = await account.document()
        if let data { merge(data) }
        let onServer = data?["achievements"] as? [String: Bool] ?? [:]
        let unlocked = achievements.filter(\.isUnlocked)
        var missing: [String: Any] = [:]
        for achievement in unlocked where onServer[achievement.id] != true {
            missing["achievements.\(achievement.id)"] = true
        }
        if !missing.isEmpty { account.updateDocument(missing) }
        if totalWins > 0 || !winningOpenings.isEmpty {
            syncProgressToFirestore(wins: totalWins, openings: winningOpenings)
        }
        gameCenter.reportEarlierAchievements(
            identifiers: unlocked.compactMap { AchievementID(rawValue: $0.id)?.gameCenterIdentifier })
    }

    /// Takes what the server's copy has unlocked, and whichever progress is further along.
    private func merge(_ data: [String: Any]) {
        if let storedAchievements = data["achievements"] as? [String: Bool] {
            for (id, isUnlocked) in storedAchievements where isUnlocked {
                if let index = achievements.firstIndex(where: { $0.id == id }) {
                    achievements[index].isUnlocked = true
                    UserDefaults.standard.set(true, forKey: id)
                }
            }
        }

        // Restore cross-game progress after a reinstall. Merged rather than overwritten —
        // take whichever side is further along, so a local tally earned while offline
        // isn't thrown away by a staler remote copy.
        if let progress = data["achievementProgress"] as? [String: Any] {
            if let remoteWins = progress["totalWins"] as? Int, remoteWins > totalWins {
                UserDefaults.standard.set(remoteWins, forKey: winCountKey)
            }
            if let remoteOpenings = progress["winningOpenings"] as? [String] {
                let merged = winningOpenings.union(remoteOpenings)
                UserDefaults.standard.set(Array(merged), forKey: winningOpeningsKey)
            }
        }
    }

    /// Unlocks an achievement locally and reports it to Game Center.
    ///
    /// Prefer this over `unlockAchievement(withID:)` + `GameCenterManager.reportAchievement`:
    /// those were always called as a pair, with two string literals that had to agree, and
    /// nothing checked that they did. See AchievementID.
    func unlock(_ achievement: AchievementID) {
        unlockAchievement(withID: achievement.rawValue)
        gameCenter.reportAchievement(identifier: achievement.gameCenterIdentifier)
    }

    func unlockAchievement(withID id: String) {
        // Check if the achievement is already unlocked in UserDefaults
        let isAlreadyUnlockedLocally = UserDefaults.standard.bool(forKey: id)
        if isAlreadyUnlockedLocally { //do nothing, its alread unlocked!
            //print("Achievement \(id) is already unlocked locally.")
            return
        }
        
        // Mark it unlocked in the local achievements array
        guard let index = achievements.firstIndex(where: { $0.id == id }) else { return }
        achievements[index].isUnlocked = true
        
        // Save to UserDefaults
        UserDefaults.standard.set(true, forKey: id)
        //print("Achievement \(id) set to unlocked in UserDefaults.")
        
        // Update Firestore
        account.updateDocument(["achievements.\(id)": true])

        // This unlock may have been the last one outstanding. Safe to call unconditionally: the
        // early return at the top of this function makes a repeat unlock a no-op, so the mutual
        // recursion between these two bottoms out immediately.
        if id != "seasoned_hexpert" {
            unlockSeasonedHexpertIfEarned()
        }
    }
    
    // MARK: - Cross-game progress
    //
    // Hexathon and Hexperimenter count across games, so unlike everything else here they need a
    // running tally rather than a one-shot flag. Stored in UserDefaults for immediacy and mirrored
    // to Firestore so a reinstall doesn't wipe 25 wins' worth of progress.
    //
    // NOTE: the Firestore mirror writes an `achievementProgress` map, which had to be added to the
    // `onlyChangedFields` whitelist in firestore.rules. Until those rules are deployed the write is
    // rejected and only the local tally advances — achievements still unlock, they just stop
    // surviving a reinstall.

    private let winCountKey = "achievement_total_wins"
    private let winningOpeningsKey = "achievement_winning_openings"

    /// Threshold constants, kept next to the logic so the numbers in the achievement descriptions
    /// and the code can't drift apart.
    private static let hexathonWinTarget = 26
    private static let hexperimenterOpeningTarget = 10

    var totalWins: Int {
        UserDefaults.standard.integer(forKey: winCountKey)
    }

    var winningOpenings: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: winningOpeningsKey) ?? [])
    }

    /// Call once per game the local player wins. `openingKey` is that player's own first move
    /// (`GameState.openingKey(for:)`); pass nil when it isn't known.
    func recordWin(openingKey: String?) {
        let wins = totalWins + 1
        UserDefaults.standard.set(wins, forKey: winCountKey)

        var openings = winningOpenings
        if let openingKey {
            openings.insert(openingKey)
            UserDefaults.standard.set(Array(openings), forKey: winningOpeningsKey)
        }

        if wins >= AchievementManager.hexathonWinTarget {
            unlock(.hexathon)
        }

        if openings.count >= AchievementManager.hexperimenterOpeningTarget {
            unlock(.hexperimenter)
        }

        syncProgressToFirestore(wins: wins, openings: openings)
    }

    private func syncProgressToFirestore(wins: Int, openings: Set<String>) {
        account.updateDocument([
            "achievementProgress.totalWins": wins,
            "achievementProgress.winningOpenings": Array(openings),
        ])
    }

    private func unlockSeasonedHexpertIfEarned() {
        let everythingElseUnlocked = achievements
            .filter { $0.id != AchievementID.seasonedHexpert.rawValue }
            .allSatisfy { $0.isUnlocked }

        guard everythingElseUnlocked else { return }
        unlock(.seasonedHexpert)
    }

    func resetLocalAchievements() {
        // Reset all achievements in the local array
        achievements = achievements.map { achievement in
            var updatedAchievement = achievement
            updatedAchievement.isUnlocked = false
            return updatedAchievement
        }
        
        // Remove achievement-related data from UserDefaults
        for achievement in achievements {
            UserDefaults.standard.removeObject(forKey: achievement.id)
        }
        UserDefaults.standard.removeObject(forKey: winCountKey)
        UserDefaults.standard.removeObject(forKey: winningOpeningsKey)
    }

/*
    func resetAchievements() {
        // Reset local achievements to locked
        achievements = achievements.map { achievement in
            var updatedAchievement = achievement
            updatedAchievement.isUnlocked = false
            return updatedAchievement
        }
        
        // Update Firestore
        guard let userDocRef = userDocument else { return }

        // Create a dictionary with all achievements set to false
        var resetAchievements: [String: Bool] = [:]
        for achievement in achievements {
            resetAchievements[achievement.id] = false
        }
        
        // Write the reset achievements to Firestore
        userDocRef.setData(["achievements": resetAchievements], merge: true) { error in
            if let error = error {
                print("Error resetting achievements: \(error.localizedDescription)")
            } else {
                print("Achievements reset successfully in Firestore.")
            }
        }
    }*/
}
