//
//  AchievementManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 1/2/25.
//

import Foundation
import HexChessUI

struct Achievement: Identifiable, Codable {
    let id: String          // "hex_machina"
    var title: String {     // "Hex Machina"
        NSLocalizedString("ach_\(id)_title", comment: "")
    }
    var description: String {   // "Checkmate the CPU"
        NSLocalizedString("ach_\(id)_description", comment: "")
    }
    var isUnlocked: Bool    // false by default; set to true when unlocked
    /// A secret one not yet earned: the profile shows neither its name nor what it takes.
    var isHidden: Bool { !isUnlocked && AchievementID(rawValue: id)?.isSecret == true }
}

extension [Achievement] {
    /// As the profile lists them: the ones earned, then the ones it names that are not, then at the
    /// bottom the secret ones, until each is earned (Sawyer, December 2026). In `AchievementID`'s
    /// order within each part.
    var asListed: [Achievement] {
        filter(\.isUnlocked) + filter { !$0.isUnlocked && !$0.isHidden } + filter(\.isHidden)
    }
}

import SwiftUI

/// What this player has earned, kept on the device, reported to Game Center, and to the server so
/// that it survives a reinstall. `AppComposition` builds the one there is.
@MainActor
final class AchievementManager: ObservableObject {
    /// Built from `AchievementID.allCases`, in declaration order — which is the order the
    /// profile screen lists them in (`asListed`), and which an 82-line hand-written array used
    /// to repeat id by id. Keeping both meant a fourth place that had to agree with the other
    /// three (see `scripts/check_achievement_ids.py`); the enum is now the only source, so adding
    /// an achievement is one case rather than two edits that nothing checked.
    @Published var achievements: [Achievement] = AchievementID.allCases.map {
        Achievement(id: $0.rawValue, isUnlocked: false)
    }

    let account: Account
    private let gameCenter: GameCenterManager
    private let defaults: UserDefaults
    /// The games won in the iMessage app that have not been counted here yet.
    let messagesWins: MessagesWins
    /// The games won on the player's other devices, through their iCloud; nil has none.
    let cloud: WinsCloud?

    init(account: Account, gameCenter: GameCenterManager, defaults: UserDefaults = .standard,
         messagesWins: MessagesWins = MessagesWins(), cloud: WinsCloud? = nil) {
        self.account = account
        self.gameCenter = gameCenter
        self.defaults = defaults
        self.messagesWins = messagesWins
        self.cloud = cloud
        cloud?.onNews = { [weak self] in self?.appBecameActive() }
        // Load achievements from UserDefaults and update the local array
        for i in 0..<achievements.count {
            achievements[i].isUnlocked = defaults.bool(forKey: achievements[i].id)
        }
    }

    /// Takes what the server keeps of the player's achievements, as the profile opens.
    func loadUserAchievements() {
        Task {
            guard let player = await account.earnings() else { return }
            merge(player)
            // Wins the server never heard of, for want of a network, which it adds to the others'.
            if let tally, player.progress.tallies?[tally.id] != tally.wins { reportProgress() }
        }
    }

    /// After a sign-in that changed the account (`Account.adoptGameCenter`): the server's
    /// achievements and this device's become one set, on both, and Game Center hears of every one,
    /// quietly, since none is new.
    func syncWithGameCenter() async {
        let player = await account.earnings()
        if let player { merge(player) }
        let unlocked = achievements.filter(\.isUnlocked)
        let missing = unlocked.map(\.id).filter { player?.achievements[$0] != true }
        if !missing.isEmpty || totalWins > 0 || !winningOpenings.isEmpty {
            reportProgress(unlocked: missing)
        }
        gameCenter.reportEarlierAchievements(
            identifiers: unlocked.compactMap { AchievementID(rawValue: $0.id)?.gameCenterIdentifier })
    }

    /// Takes what the server's copy has unlocked, and the progress it has of every device's.
    private func merge(_ player: ServerPlayer) {
        for (id, isUnlocked) in player.achievements where isUnlocked {
            if let index = achievements.firstIndex(where: { $0.id == id }) {
                achievements[index].isUnlocked = true
                defaults.set(true, forKey: id)
            }
        }

        // Restore cross-game progress after a reinstall. Merged rather than overwritten, so that
        // a win earned while offline isn't thrown away by a staler remote copy.
        takeWins(from: player.progress)
        if let remoteOpenings = player.progress.winningOpenings {
            let merged = winningOpenings.union(remoteOpenings)
            defaults.set(Array(merged), forKey: winningOpeningsKey)
        }

        // The last of the others may have come from the server, earned on another device: then
        // nothing unlocked here would ever ask.
        unlockSeasonedHexpertIfEarned()
        shareWins()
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
        let isAlreadyUnlockedLocally = defaults.bool(forKey: id)
        if isAlreadyUnlockedLocally { //do nothing, its alread unlocked!
            //print("Achievement \(id) is already unlocked locally.")
            return
        }
        
        // Mark it unlocked in the local achievements array
        guard let index = achievements.firstIndex(where: { $0.id == id }) else { return }
        achievements[index].isUnlocked = true
        
        // Save to UserDefaults
        defaults.set(true, forKey: id)
        //print("Achievement \(id) set to unlocked in UserDefaults.")
        
        // And on the server, so that it survives a reinstall.
        account.report(AchievementReport(unlocked: [id], progress: AchievementProgress()))

        // This unlock may have been the last one outstanding. Safe to call unconditionally: the
        // early return at the top of this function makes a repeat unlock a no-op, so the mutual
        // recursion between these two bottoms out immediately.
        if id != "seasoned_hexpert" {
            unlockSeasonedHexpertIfEarned()
        }
    }
    
    // MARK: - Cross-game progress
    //
    // Hexathon, Hextraordinary and Hexperimenter count across games, so unlike everything else here they need a
    // running tally rather than a one-shot flag. Stored in UserDefaults for immediacy and reported
    // to the server, which keeps every opening and adds up the wins of the player's devices, so a
    // reinstall doesn't wipe 25 wins' worth of progress and 13 wins on each of two devices are 26
    // (Sawyer, December 2026).
    //
    // Two counts, for that: every win the device knows of, wherever it was won, which is what the
    // achievements go by, and the device's own since 2.1 (`tally`), which is what the server adds
    // up. Adding up the first would count a win once for each device that had heard of it.
    //
    // The player's iCloud adds the wins of devices the server knows nothing of
    // (`AchievementManager+Cloud`). They are in neither count, and the server never hears of them.

    private let winCountKey = "achievement_total_wins"
    private let tallyKey = "achievement_win_tally"
    private let tallyIDKey = "achievement_win_tally_id"
    private let knownTalliesKey = "achievement_known_tallies"
    private let winningOpeningsKey = "achievement_winning_openings"

    /// Threshold constants, kept next to the logic so the numbers in the achievement descriptions
    /// and the code can't drift apart.
    static let hexathonWinTarget = 26
    static let hextraordinaryWinTarget = 100
    static let hexperimenterOpeningTarget = 10

    var totalWins: Int {
        defaults.integer(forKey: winCountKey)
    }

    /// The games won on this device since the server last started counting them apart. Nil before
    /// the first.
    private var tally: WinTally? {
        defaults.string(forKey: tallyIDKey).map { WinTally(id: $0, wins: defaults.integer(forKey: tallyKey)) }
    }

    var winningOpenings: Set<String> {
        Set(defaults.stringArray(forKey: winningOpeningsKey) ?? [])
    }

    /// Call once per game the local player wins. `openingKey` is that player's own first move
    /// (`GameState.openingKey(for:)`); pass nil when it isn't known.
    func recordWin(openingKey: String?) {
        countWins(1)

        var openings = winningOpenings
        if let openingKey {
            openings.insert(openingKey)
            defaults.set(Array(openings), forKey: winningOpeningsKey)
        }

        if openings.count >= AchievementManager.hexperimenterOpeningTarget {
            unlock(.hexperimenter)
        }

        reportProgress()
        shareWins()
    }

    /// The app came to the front, maybe from Messages, or iCloud has something new: counts the games
    /// won there since. Not before GameKit has said at launch who is signed in, since an achievement
    /// unlocked before then never reaches Game Center; `AppComposition` counts them once it has.
    func appBecameActive() {
        guard gameCenter.hasCompletedInitialAuthenticationAttempt else { return }
        countWinsElsewhere()
    }

    /// Counts the games won in the iMessage app since it was last asked. They count toward the
    /// achievements for winning many games and nothing else (Sawyer, December 2026): the iMessage
    /// app says how many were won, not how.
    func countMessagesWins() {
        let wins = messagesWins.take(keptIn: defaults, besides: cloud?.others.compactMap(\.messages) ?? [])
        guard wins > 0 else { return }
        countWins(wins)
        reportProgress()
    }

    /// Counts games just won on this device.
    private func countWins(_ number: Int) {
        defaults.set((tally?.wins ?? 0) + number, forKey: tallyKey)
        if tally == nil { defaults.set(UUID().uuidString, forKey: tallyIDKey) }
        setTotalWins(totalWins + number)
    }

    private func setTotalWins(_ wins: Int) {
        defaults.set(wins, forKey: winCountKey)

        if wins >= AchievementManager.hexathonWinTarget {
            unlock(.hexathon)
        }

        if wins >= AchievementManager.hextraordinaryWinTarget {
            unlock(.hextraordinary)
        }
    }

    /// Tells the server the tallies, with any achievements it lacks, and takes its count, which has
    /// the other devices' wins in it: this win may be the one that makes 26 with theirs.
    private func reportProgress(unlocked: [String] = []) {
        let sent = tally
        account.report(AchievementReport(unlocked: unlocked, progress: progress, tally: sent)) { [weak self] kept in
            // Not if the device has started counting again meanwhile, for another player.
            guard let self, tally?.id == sent?.id else { return }
            takeWins(from: kept)
            // A server that does not keep devices apart has these wins in its larger count, so
            // they are not to be added to it once it does.
            if let sent, kept.tallies?[sent.id] == nil { forgetTally() }
            shareWins()
        }
    }

    /// Takes the server's count of the wins, and those won here since it last heard.
    private func takeWins(from kept: AchievementProgress) {
        defaults.set(kept.tallies, forKey: knownTalliesKey)
        guard let wins = kept.totalWins else { return }
        let unheard = tally.flatMap { own in kept.tallies?[own.id].map { max(0, own.wins - $0) } } ?? 0
        if wins + unheard > totalWins { setTotalWins(wins + unheard) }
    }

    /// The next win starts another, under another id.
    private func forgetTally() {
        defaults.removeObject(forKey: tallyKey)
        defaults.removeObject(forKey: tallyIDKey)
    }

    /// The cross-game tallies, as the server keeps them.
    private var progress: AchievementProgress {
        AchievementProgress(totalWins: totalWins, winningOpenings: winningOpenings.sorted())
    }

    /// The same with each device's wins apart, this one's and those the server has told of.
    var progressByDevice: AchievementProgress {
        var known = progress
        var tallies = defaults.dictionary(forKey: knownTalliesKey) as? [String: Int] ?? [:]
        if let tally { tallies[tally.id] = max(tally.wins, tallies[tally.id] ?? 0) }
        known.tallies = tallies
        return known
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
            defaults.removeObject(forKey: achievement.id)
        }
        defaults.removeObject(forKey: winCountKey)
        defaults.removeObject(forKey: winningOpeningsKey)
        defaults.removeObject(forKey: knownTalliesKey)
        forgetTally()
        // Won in Messages by the player who is leaving, and not counted yet: they are not the next
        // player's.
        _ = messagesWins.take(keptIn: defaults)
        shareWins()
    }
}
