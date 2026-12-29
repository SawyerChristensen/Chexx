import HexChessUI
import SwiftUI

/// The achievements on the profile page, under their heading (`AchievementHeading`), which stays
/// in place as they scroll (`ProfileView`): each in one card, earned first and secret ones last
/// (`asListed`), with Game Center's artwork beside the ones earned. A Game Center player's tap on
/// one opens it in Game Center, as in Pocket Poker (Sawyer, December 2026), and the button under
/// them opens them all there; a player with an account but signed out of Game Center can sign in
/// to it instead. A guest is asked to at the top of the page, which stays in place
/// (`GuestProfile`), so not here again.
struct AchievementList: View {
    @EnvironmentObject private var achievementManager: AchievementManager
    @EnvironmentObject private var gameCenter: GameCenterManager
    @EnvironmentObject private var account: Account

    /// The space above the Game Center button, and below it to the account's buttons (`ProfileView`).
    static let buttonSpacing: CGFloat = 16

    private var earned: Int { achievementManager.achievements.filter(\.isUnlocked).count }

    var body: some View {
        VStack(alignment: .leading, spacing: Self.buttonSpacing) {
            VStack(spacing: 0) {
                ForEach(Array(achievementManager.achievements.asListed.enumerated()), id: \.element.id) { index, achievement in
                    if index > 0 {
                        // Level with the titles, clear of the badges.
                        Divider().padding(.leading, 72)
                    }
                    AchievementRow(achievement: achievement, badge: badge(for: achievement),
                                   open: opening(achievement))
                }
            }
            // The first and last rows' highlight, to the card's round corners.
            .clipShape(ProfileCard.shape)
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

    /// Whether the player's achievements are in Game Center, to be opened there.
    private var areInGameCenter: Bool { account.isGameCenterAccount && !gameCenter.isSignedOut }

    /// What a tap on an achievement does: opens it in Game Center. Nil where it is not there.
    private func opening(_ achievement: Achievement) -> (() -> Void)? {
        guard areInGameCenter, let id = AchievementID(rawValue: achievement.id) else { return nil }
        return { gameCenter.showAchievement(id) }
    }

    @ViewBuilder
    private var gameCenterButton: some View {
        // The words' font is on the words themselves: a Mac's button sets its own over one given to it.
        if areInGameCenter {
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
                    .accessibilityAddTraits(.isHeader)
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

/// One achievement: its badge, its name and what it takes, and a seal once it is earned. Until
/// then a secret one is "???", with "Secret Achievement" under it, as Game Center hides it (Sawyer,
/// December 2026). The whole row is a button where it can be opened in Game Center.
private struct AchievementRow: View {
    let achievement: Achievement
    /// Game Center's artwork, for one earned; nil without Game Center, or until it loads.
    let badge: PlatformImage?
    /// Opens it in Game Center; nil for a player without it, whose rows are not buttons.
    let open: (() -> Void)?

    @ScaledMetric(relativeTo: .body) private var badgeSide: CGFloat = 44

    var body: some View {
        Group {
            if let open {
                Button(action: open) { row }
                    .buttonStyle(CardRowPress())
                    .accessibilityHint(Text("View in Game Center"))
            } else {
                row.accessibilityElement(children: .combine)
            }
        }
        .accessibilityValue(Text(LocalizedStringKey(achievement.isUnlocked ? "Unlocked" : "Locked")))
        .accessibilityIdentifier(A11y.Profile.achievement(achievement.id))
    }

    private var row: some View {
        HStack(spacing: 14) {
            badgeView
                .frame(width: badgeSide, height: badgeSide)
                .clipShape(Circle())
                // The row's value says whether it is earned.
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: achievement.isHidden ? "???" : achievement.title)
                    .font(.phone(.body, design: .serif, weight: .semibold))
                (achievement.isHidden ? Text("Secret Achievement") : Text(verbatim: achievement.description))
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
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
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

/// A row of a card (`profileCard`), an achievement's or a past game's, darkens a touch while
/// pressed, from edge to edge, as a list's row does. Under a pointer it
/// darkens half as much on the Mac, and on an iPad takes the system's highlight.
struct CardRowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardRowFace(label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct CardRowFace<Label: View>: View {
    let label: Label
    let isPressed: Bool

    #if os(macOS)
    @State private var isHovering = false
    /// Under a sheet, which takes the clicks but not the pointer (`macSheet`).
    @Environment(\.isUnderSheet) private var isUnderSheet
    #endif

    private var shade: Double {
        if isPressed { return 0.08 }
        #if os(macOS)
        if isHovering, !isUnderSheet { return 0.04 }
        #endif
        return 0
    }

    var body: some View {
        label
            .contentShape(.rect)
            .background(.primary.opacity(shade))
            .animation(.easeOut(duration: 0.15), value: shade)
            #if os(macOS)
            .onHover { isHovering = $0 }
            #else
            .hoverEffect(.highlight)
            #endif
    }
}
