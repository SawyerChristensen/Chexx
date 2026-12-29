import Foundation

/// The games won on the player's other devices, through their own iCloud (Sawyer, December 2026).
/// What a device writes there is what it knows without iCloud, each device's wins apart, so a win
/// is counted once however many files it is in, and one the server has told of too.
extension AchievementManager {
    /// Counts the games won since in the iMessage app and on the player's other devices. The others'
    /// are read first: a friend's resignation may have been opened, and counted, there.
    func countWinsElsewhere() {
        guard let cloud else { return countMessagesWins() }
        cloud.read { [weak self] couldRead in
            guard let self else { return }
            countMessagesWins()
            // Otherwise the iMessage app's number stays as it was, rather than drop.
            if couldRead { messagesWins.hear(of: cloud.others.compactMap(\.messages)) }
            unlockWithOtherDevices()
            shareWins()
        }
    }

    /// Writes what this device knows for the others, and sees whether a win here was the one that
    /// makes 26 with theirs.
    func shareWins() {
        guard let cloud else { return }
        cloud.write(DeviceWins(player: player, progress: progressByDevice, messages: messagesWins.count))
        unlockWithOtherDevices()
    }

    /// Nil for a guest, whose account is the device's and not theirs elsewhere.
    private var player: String? { account.isGuest ? nil : account.playerID }

    private func unlockWithOtherDevices() {
        guard let others = cloud?.others(of: player), !others.isEmpty else { return }
        let all = others.reduce(progressByDevice) { $0.joined(with: $1.progress) }
        let wins = all.totalWins ?? 0
        let earned: [(AchievementID, Bool)] = [
            (.hexathon, wins >= Self.hexathonWinTarget),
            (.hextraordinary, wins >= Self.hextraordinaryWinTarget),
            (.hexperimenter, (all.winningOpenings ?? []).count >= Self.hexperimenterOpeningTarget),
        ]
        for (achievement, isEarned) in earned where isEarned {
            if achievements.contains(where: { $0.id == achievement.rawValue && !$0.isUnlocked }) { unlock(achievement) }
        }
    }
}
