import HexChessUI
import SwiftUI

/// The profile of a guest: a player not signed in to Game Center, the few without it. They play,
/// online too, and earn achievements, which stay on this device and their guest account until
/// they sign in to Game Center, when the guest account becomes the Game Center player's
/// (`Account.adoptGameCenter`). Game Center is the one way in that 2.0 offers: Apple and Google are
/// only for a player coming back to an account from before it, behind a small link
/// (`ReturningSignIn`).
///
/// This is the top of a guest's profile, which stays in place as the achievements scroll
/// (`ProfileView`): the figure where a picture goes, the card that asks them to sign in, and the
/// switch to their past games, which are on this device and need no account.
struct GuestProfile: View {
    @Binding var list: ProfileList

    @EnvironmentObject private var gameCenter: GameCenterManager
    @Environment(\.appTheme) private var theme
    @ScaledMetric(relativeTo: .title) private var avatarWidth = ProfileAvatar.width

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                ProfileAvatar(image: nil, url: nil, name: "", width: avatarWidth)
                Text("Guest")
                    .font(.phone(.title, design: .serif, weight: .semibold))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(A11y.Profile.name)
            }
            VStack(spacing: 12) {
                gameCenterCard
                ProfileListSwitch(list: $list)
                    .profileCard()
            }
        }
    }

    private var gameCenterCard: some View {
        VStack(spacing: 14) {
            Label {
                Text("Sign in to Game Center to get an Elo rating, a place on the leaderboard and your achievements on every device.")
            } icon: {
                Image(systemName: "gamecontroller.fill")
                    .foregroundStyle(theme.accent)
                    .accessibilityHidden(true)
            }
            .font(.phone(.subheadline))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            Button(action: gameCenter.signIn) {
                // On the words themselves: a Mac's button sets its own over one given to it.
                Text("Sign In to Game Center")
                    .font(.phone(.body, weight: .semibold))
                    .frame(maxWidth: .infinity)
            }
            .profileButtonStyle(prominent: true)
            .accessibilityIdentifier(A11y.Profile.gameCenterSignIn)
        }
        .padding(16)
        .profileCard()
    }
}

/// Apple and Google, folded away under a guest's achievements: for a 1.x player who signed in with
/// one of them and has not moved to Game Center. (Apple asks that Sign in with Apple stand
/// wherever Google does.)
struct ReturningSignIn: View {
    @State private var showsReturningSignIn = false

    var body: some View {
        VStack(spacing: 14) {
            Button {
                withAnimation(.snappy) { showsReturningSignIn.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Text("Signed in before 2.0?")
                    Image(systemName: "chevron.down")
                        .rotationEffect(.degrees(showsReturningSignIn ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .font(.phone(.footnote, weight: .medium))
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(A11y.Profile.returningSignIn)

            if showsReturningSignIn {
                SignInForm()
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}
