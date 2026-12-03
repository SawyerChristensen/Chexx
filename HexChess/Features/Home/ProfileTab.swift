import HexChessUI
import SwiftUI

/// The Profile tab: the player's profile and achievements when signed in, the ways to sign in when
/// not, and the leaderboard behind the trophy.
struct ProfileTab: View {
    @Environment(OnlineLobby.self) private var lobby

    @State private var isLeaderboardPresented = false

    var body: some View {
        VStack(spacing: 0) {
            HomeTopBar {
                Text("Profile")
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .foregroundStyle(Color.primary)
            } trailing: {
                Button {
                    isLeaderboardPresented = true
                } label: {
                    TopBarIcon(systemName: "trophy")
                }
                .crossPlatformHoverEffect()
                .accessibilityLabel("Leaderboard")
                .accessibilityIdentifier(A11y.Menu.leaderboard)
            }

            ScrollView {
                ProfileView()
                    .frame(maxWidth: 600)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .crossPlatformFullScreenCover(isPresented: $isLeaderboardPresented) { leaderboardPage }
    }

    private var leaderboardPage: some View {
        VStack {
            Spacer()

            // Handed on explicitly: a full-screen cover is its own presentation.
            LeaderboardView()
                .environment(lobby)

            Spacer()

            Button {
                isLeaderboardPresented = false
            } label: {
                CloseButtonLabel()
            }
            .crossPlatformHoverEffect()
        }
        .padding()
        .background { MenuBackground().ignoresSafeArea() }
    }
}
