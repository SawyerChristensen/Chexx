//
//  AchievementManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 1/2/25.
//

import Foundation
import HexChessKit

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
import Firebase
import FirebaseAuth

class AchievementManager: ObservableObject {
    static let shared = AchievementManager()
    
    /// Built from `AchievementID.allCases`, in declaration order — which is the order the
    /// profile screen lists them in, and which an 82-line hand-written array used to repeat
    /// id by id. Keeping both meant a fourth place that had to agree with the other three
    /// (see `scripts/check_achievement_ids.py`); the enum is now the only source, so adding
    /// an achievement is one case rather than two edits that nothing checked.
    @Published var achievements: [Achievement] = AchievementID.allCases.map {
        Achievement(id: $0.rawValue, isUnlocked: false)
    }

    private let currentUserId: String
    
    private init() {
        // Firebase is not configured under UI test, so Auth.auth() traps. A random id is the same
        // fallback the signed-out path already uses. This is the guard MultiplayerManager.init has
        // always had; this initialiser was missing it, and only got away with it because nothing
        // touched AchievementManager.shared until a move was played — which XCUITest cannot do,
        // since board hexagons are SKNodes. Phase 4's GameServices.live default argument reaches
        // it at scene construction, so the latent trap became a crash on starting a game.
        if AppEnvironment.isUITesting {
            currentUserId = UUID().uuidString
        } else {
            currentUserId = Auth.auth().currentUser?.uid ?? UUID().uuidString
        }

        
        // Load achievements from UserDefaults and update the local array
        for i in 0..<achievements.count {
            let achievementID = achievements[i].id
            // If found in UserDefaults, set isUnlocked
            let isUnlockedLocally = UserDefaults.standard.bool(forKey: achievementID)
            achievements[i].isUnlocked = isUnlockedLocally
        }
    }

    /// This player's Firestore document, or nil under UI test: Firebase is not configured there, so
    /// `Firestore.firestore()` traps. Achievements still unlock on the device.
    private var userDocument: DocumentReference? {
        AppEnvironment.isUITesting ? nil : Firestore.firestore().collection("users").document(currentUserId)
    }

    // Firestore (Load)
    func loadUserAchievements() {
        guard let userDocRef = userDocument else { return }
        
        userDocRef.getDocument { snapshot, error in
            if let data = snapshot?.data(),
               let storedAchievements = data["achievements"] as? [String: Bool] {
                
                for (id, isUnlocked) in storedAchievements {
                    if let index = self.achievements.firstIndex(where: { $0.id == id }) {
                        self.achievements[index].isUnlocked = isUnlocked
                    }
                }

                // Restore cross-game progress after a reinstall. Merged rather than overwritten —
                // take whichever side is further along, so a local tally earned while offline
                // isn't thrown away by a staler remote copy.
                if let progress = data["achievementProgress"] as? [String: Any] {
                    if let remoteWins = progress["totalWins"] as? Int, remoteWins > self.totalWins {
                        UserDefaults.standard.set(remoteWins, forKey: self.winCountKey)
                    }
                    if let remoteOpenings = progress["winningOpenings"] as? [String] {
                        let merged = self.winningOpenings.union(remoteOpenings)
                        UserDefaults.standard.set(Array(merged), forKey: self.winningOpeningsKey)
                    }
                }
            } else {
                print("Error loading achievements: \(error?.localizedDescription ?? "Unknown error")")
            }
            //completion()
        }
    }
    
    /// Unlocks an achievement locally and reports it to Game Center.
    ///
    /// Prefer this over `unlockAchievement(withID:)` + `GameCenterManager.reportAchievement`:
    /// those were always called as a pair, with two string literals that had to agree, and
    /// nothing checked that they did. See AchievementID.
    func unlock(_ achievement: AchievementID) {
        unlockAchievement(withID: achievement.rawValue)
        GameCenterManager.shared.reportAchievement(identifier: achievement.gameCenterIdentifier)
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
        userDocument?.updateData(["achievements.\(id)": true]) { error in
            if let error = error {
                print("Error updating achievement: \(error.localizedDescription)")
            } else {
                print("Achievement \(id) updated successfully in Firestore.")
            }
        }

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
        userDocument?
            .updateData([
                "achievementProgress.totalWins": wins,
                "achievementProgress.winningOpenings": Array(openings)
            ]) { error in
                if let error = error {
                    print("Error syncing achievement progress: \(error.localizedDescription)")
                }
            }
    }

    /// Unlocks Seasoned Hexpert once every *other* achievement is unlocked. Called after each
    /// unlock; the `id != seasonedHexpertID` filter is what stops it from counting itself and
    /// deadlocking (it can never be the last one still locked).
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
