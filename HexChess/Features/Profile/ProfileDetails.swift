import HexChessUI
import SwiftUI

/// The top of a signed-in player's profile, which stays in place as the achievements scroll
/// (`ProfileView`): their picture and name, and their rating and flag side by side over the switch
/// between their achievements and their past games.
struct ProfileDetails: View {
    /// Shown when no Google account gives the player a picture.
    let gameCenterImage: PlatformImage?
    @Binding var list: ProfileList

    var body: some View {
        VStack(spacing: 24) {
            ProfileHeader(gameCenterImage: gameCenterImage)
            ProfileStats(list: $list)
        }
    }
}

/// What a signed-in player can do with their account, under their achievements. For a 1.x player
/// without Game Center, signing out and deleting the account. A Game Center player signs out with
/// Game Center, in Settings, and has the account Game Center gave them, so they get neither; only
/// the Google link that takes them to Android.
struct ProfileAccountButtons: View {
    @EnvironmentObject private var account: Account

    var body: some View {
        if account.isGameCenterAccount {
            GoogleLink()
        } else {
            LegacyAccountButtons()
        }
    }
}

/// Google on a Game Center account, so that the player can sign in to the same account on Android.
private struct GoogleLink: View {
    @EnvironmentObject private var account: Account

    var body: some View {
        VStack(spacing: 10) {
            if account.hasGoogle {
                Label("Google Account Linked", systemImage: "checkmark.circle.fill")
                    .font(.phone(.footnote))
                    .foregroundStyle(.secondary)
            } else {
                GoogleButton("Link Google Account") {
                    Task { await account.linkGoogle() }
                }
                .frame(maxWidth: MenuButtonLabel.width)
            }
            ProfileError()
        }
    }
}

/// Signing out and deleting the account: for a 1.x player who signed in with Apple, Google or an
/// email address and has not moved to Game Center.
private struct LegacyAccountButtons: View {
    @EnvironmentObject private var account: Account
    @State private var confirmsDeletion = false

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button(action: account.signOut) {
                    Text("Sign Out")
                        .font(.phone(.body, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier(A11y.Profile.signOut)

                Button(role: .destructive) {
                    confirmsDeletion = true
                } label: {
                    Text("Delete Account")
                        .font(.phone(.body, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier(A11y.Profile.deleteAccount)
            }
            // On the words themselves: a Mac's button sets its own over one given to it.
            .profileButtonStyle()
            .frame(maxWidth: MenuButtonLabel.width)
            .alert("Delete Account", isPresented: $confirmsDeletion) {
                Button("Delete", role: .destructive, action: account.deleteAccount)
            } message: {
                Text("Are you sure you want to delete your account? This action cannot be undone.")
            }
            ProfileError()
        }
    }
}

/// What went wrong signing in or linking, if anything.
private struct ProfileError: View {
    @EnvironmentObject private var account: Account

    var body: some View {
        if !account.errorMessage.isEmpty {
            Text(account.errorMessage)
                .font(.phone(.footnote))
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .onAppear { Speech.say(account.errorMessage) }
                .onChange(of: account.errorMessage) { Speech.say(account.errorMessage) }
        }
    }
}

// MARK: - The profile's look

extension View {
    /// One of the profile's cards: a step off the menu's white, or its dark grey, with round
    /// corners, like the leaderboard's list. Content stays off Liquid Glass, which Apple keeps for
    /// the controls that float over it.
    func profileCard() -> some View {
        modifier(ProfileCard())
    }

    /// Glass from iOS 26 and macOS 26, a plain bordered button before. A `prominent` one, the
    /// thing to press, is filled with the accent. Large, and on the Mac, whose large is a phone's
    /// small, extra large.
    func profileButtonStyle(prominent: Bool = false) -> some View {
        modifier(ProfileButtonStyle(prominent: prominent))
    }
}

struct ProfileCard: ViewModifier {
    static let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background(LeaderboardList.card(colorScheme), in: Self.shape)
    }
}

private struct ProfileButtonStyle: ViewModifier {
    let prominent: Bool

    #if os(macOS)
    private let size = ControlSize.extraLarge
    #else
    private let size = ControlSize.large
    #endif

    func body(content: Content) -> some View {
        if #available(iOS 26, macOS 26, *) {
            if prominent {
                content.buttonStyle(.glassProminent).controlSize(size)
            } else {
                content.buttonStyle(.glass).controlSize(size)
            }
        } else if prominent {
            content.buttonStyle(.borderedProminent).controlSize(size)
        } else {
            content.buttonStyle(.bordered).controlSize(size)
        }
    }
}
