import HexChessUI
import SwiftUI

/// The achievements on the profile page, under their heading (`AchievementHeading`), which stays
/// in place as they scroll (`ProfileView`): each in one card, earned first, with Game Center's
/// artwork beside the ones earned. Under them, a Game Center player can open them in Game Center;
/// a player with an account but signed out of Game Center can sign in to it instead. A guest is
/// asked to at the top of the page, which stays in place (`GuestProfile`), so not here again.
struct AchievementList: View {
    @EnvironmentObject private var achievementManager: AchievementManager
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var account: Account

    /// The space above the Game Center button, and below it to the account's buttons (`ProfileView`).
    static let buttonSpacing: CGFloat = 16

    /// Earned first, each half in `AchievementID`'s order.
    private var ordered: [Achievement] {
        achievementManager.achievements.filter(\.isUnlocked) + achievementManager.achievements.filter { !$0.isUnlocked }
    }

    private var earned: Int { achievementManager.achievements.filter(\.isUnlocked).count }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.buttonSpacing) {
            VStack(spacing: 0) {
                ForEach(Array(ordered.enumerated()), id: \.element.id) { index, achievement in
                    if index > 0 {
                        // Level with the titles, clear of the badges.
                        Divider().padding(.leading, 72)
                    }
                    AchievementRow(achievement: achievement, badge: badge(for: achievement))
                }
            }
            .profileCard()
            if account.isLoggedIn {
                gameCenterButton
                    .profileButtonStyle()
                    .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            achievementManager.loadUserAchievements()
        }
        .task(id: earned) {
            await gameCenter.loadAchievementBadges(for: achievementManager.achievements.filter(\.isUnlocked)
                .compactMap { AchievementID(rawValue: $0.id)?.gameCenterIdentifier })
        }
    }

    @ViewBuilder
    private var gameCenterButton: some View {
        // The words' font is on the words themselves: a Mac's button sets its own over one given to it.
        if account.isGameCenterAccount, !gameCenter.isSignedOut {
            Button(action: gameCenter.showAchievements) {
                Label("View in Game Center", systemImage: "gamecontroller.fill")
                    .font(.phone(.body, weight: .medium))
            }
        } else {
            Button(action: gameCenter.signIn) {
                Label("Sign In to Game Center", systemImage: "gamecontroller.fill")
                    .font(.phone(.body, weight: .medium))
            }
            .accessibilityIdentifier(A11y.Profile.gameCenterSignIn)
        }
    }

    private func badge(for achievement: Achievement) -> PlatformImage? {
        guard achievement.isUnlocked, let id = AchievementID(rawValue: achievement.id) else { return nil }
        return gameCenter.achievementBadges[id.gameCenterIdentifier]
    }
}

/// Over the achievements: their title, how many are earned, and a bar that fills as they are.
struct AchievementHeading: View {
    @EnvironmentObject private var achievementManager: AchievementManager

    private var earned: Int { achievementManager.achievements.filter(\.isUnlocked).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Achievements")
                    .font(.phone(.title2, design: .serif, weight: .semibold))
                Spacer()
                Text(verbatim: "\(earned)/\(achievementManager.achievements.count)")
                    .font(.phone(.subheadline, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(earned), total: Double(max(achievementManager.achievements.count, 1)))
                .tint(Medal.color(forPlace: 1))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 4)
    }
}

/// One achievement: its badge, its name and what it takes, and a seal once it is earned. A secret
/// one says "???" for both until then, as Game Center hides it (Sawyer, December 2026).
private struct AchievementRow: View {
    let achievement: Achievement
    /// Game Center's artwork, for one earned; nil without Game Center, or until it loads.
    let badge: PlatformImage?

    @ScaledMetric(relativeTo: .body) private var badgeSide: CGFloat = 44

    var body: some View {
        HStack(spacing: 14) {
            badgeView
                .frame(width: badgeSide, height: badgeSide)
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: achievement.isHidden ? "???" : achievement.title)
                    .font(.phone(.body, design: .serif, weight: .semibold))
                Text(verbatim: achievement.isHidden ? "???" : achievement.description)
                    .font(.phone(.footnote))
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            if achievement.isUnlocked {
                // In the same gold gradient as the trophy's disc beside it.
                Image(systemName: "checkmark.seal.fill")
                    .font(.phone(.title3))
                    .foregroundStyle(Medal.color(forPlace: 1).gradient)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(LocalizedStringKey(achievement.isUnlocked ? "Unlocked" : "Locked")))
        .accessibilityIdentifier(A11y.Profile.achievement(achievement.id))
    }

    /// Game Center's artwork once earned; a trophy on gold while it has not come (or never will,
    /// without Game Center); a lock on a faint disc until then.
    @ViewBuilder
    private var badgeView: some View {
        if let badge {
            Image(platformImage: badge)
                .resizable()
                .scaledToFill()
        } else if achievement.isUnlocked {
            Circle()
                .fill(Medal.color(forPlace: 1).gradient)
                .overlay {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: badgeSide * 0.4, weight: .semibold))
                        .foregroundStyle(.white)
                }
        } else {
            Circle()
                .fill(.quaternary)
                .overlay {
                    Image(systemName: "lock.fill")
                        .font(.system(size: badgeSide * 0.36, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
        }
    }
}
