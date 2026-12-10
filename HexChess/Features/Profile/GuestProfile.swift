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
/// (`ProfileView`): the figure where a picture goes, and the card that asks them to sign in.
struct GuestProfile: View {
    @EnvironmentObject private var gameCenter: GameCenterManager
    @Environment(\.appTheme) private var theme
    @ScaledMetric(relativeTo: .title) private var avatarWidth = ProfileAvatar.width

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 12) {
                ProfileAvatar(image: nil, url: nil, name: "", width: avatarWidth)
                Text("Guest")
                    .font(.phone(.title, design: .serif, weight: .semibold))
                    .accessibilityIdentifier(A11y.Profile.name)
            }
            gameCenterCard
        }
        .alert("Sign In to Game Center", isPresented: $gameCenter.showsSignInHelp) {
            Button("OK", role: .cancel) {}
        } message: {
            #if os(macOS)
            Text("Open System Settings, click Game Center, and sign in with your Apple Account.")
            #else
            Text("Open Settings, tap Game Center, and sign in with your Apple Account.")
            #endif
        }
    }

    private var gameCenterCard: some View {
        VStack(spacing: 14) {
            Label {
                Text("Sign in to Game Center to get an Elo rating, a place on the leaderboard and your achievements on every device.")
            } icon: {
                Image(systemName: "gamecontroller.fill")
                    .foregroundStyle(theme.accent)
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
