import HexChessUI
import SwiftUI

/// The Profile tab: the player's profile and achievements when signed in, the ways to sign in when
/// not, and the leaderboard behind the trophy. The sign-in form sits where the Play tab's pages do,
/// a little above the middle, and is drawn larger where there is room, by `MenuScale`; the
/// profile, being long, starts at the top.
struct ProfileTab: View {
    @Environment(OnlineLobby.self) private var lobby
    @EnvironmentObject private var account: Account

    @State private var isLeaderboardPresented = false
    /// The space below the top bar as if there were no keyboard: the form's scale comes from it,
    /// so the form does not shrink as the keyboard comes up to type in it.
    @State private var spaceWithoutKeyboard = CGSize.zero

    var body: some View {
        VStack(spacing: 0) {
            HomeTopBar {
                TopBarTitle("Profile")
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

            GeometryReader { space in
                ScrollView {
                    ProfileView()
                        .environment(\.menuScale, formScale)
                        .frame(maxWidth: account.isLoggedIn ? 600 : nil)
                        .frame(
                            maxWidth: .infinity,
                            minHeight: account.isLoggedIn ? nil : space.size.height,
                            alignment: Alignment(horizontal: .center, vertical: .menuGroup))
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            .background {
                GeometryReader { space in
                    Color.clear.onChange(of: space.size, initial: true) {
                        spaceWithoutKeyboard = space.size
                    }
                }
                .ignoresSafeArea(.keyboard)
            }
        }
        .crossPlatformFullScreenCover(isPresented: $isLeaderboardPresented) { leaderboardPage }
    }

    private var formScale: CGFloat {
        account.isLoggedIn ? 1 : MenuScale.scale(for: spaceWithoutKeyboard, sideBySide: false)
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
