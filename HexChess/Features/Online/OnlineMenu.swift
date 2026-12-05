import HexChessUI
import SwiftUI

/// The online submenu: be paired with a stranger, or, side by side, Host a game for a friend or
/// Join one; under them Back, and the last game if it can be carried on. Laid out like the main
/// menu, whose buttons Random Match, Host and Join take the places of as the page opens
/// (`MenuMorph`), and Host and Join open pages that turn them over again (`HostMenu`, `JoinMenu`).
struct OnlineMenu: View {
    /// Opens another page: Host's, Join's, or the main menu.
    let open: (PlayTab.Page) -> Void
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    @Environment(OnlineLobby.self) private var lobby
    @EnvironmentObject private var quickActions: QuickActionManager

    @State private var match: OnlineMatch?
    @State private var showsGame = false
    @State private var showsSearch = false
    @State private var search: Task<Void, Never>?
    @State private var error: String?

    var body: some View {
        MenuButtonStack {
            menuButton("Random Match", A11y.Online.randomMatch, action: findRandomMatch)
                .morphs(as: .featured)
                .sheet(isPresented: $showsSearch, onDismiss: stopSearching) {
                    RandomMatchSheet(onCancel: { showsSearch = false })
                        .presentationDetents([.medium])
                        .presentationDragIndicator(.visible)
                }

            MenuPair {
                menuButton("Host", A11y.Online.host, size: .regular, style: .outlined) { open(.host) }
                    .morphs(as: .leading)
                menuButton("Join", A11y.Online.join, size: .regular, style: .outlined) { open(.join) }
                    .morphs(as: .trailing)
            }

            MenuPair {
                MenuBackButton(slot: nil) { open(.main) }
                if lobby.hasGameToResume {
                    menuButton("Resume", A11y.Online.resume, size: .regular, style: .outlined, action: resume)
                        .fadesAsPageLeaves()
                }
            }
        }
        .onlineErrorAlert($error)
        .navigationDestination(isPresented: $showsGame) {
            if let match { OnlineGameScreen(match: match, onPlay: onPlay) }
        }
        .onChange(of: quickActions.pendingGame, initial: true, openNotifiedGame)
    }

    // MARK: - Starting a game

    private func findRandomMatch() {
        showsSearch = true
        search = Task {
            do {
                let found = try await lobby.findRandomMatch()
                showsSearch = false
                play(found)
            } catch is CancellationError {
            } catch {
                showsSearch = false
                self.error = error.onlineMessage(otherwise: "Failed to join matchmaking queue.")
            }
        }
    }

    private func stopSearching() {
        search?.cancel()
        search = nil
    }

    /// A game that has gone is forgotten without a word, as in 1.x.
    private func resume() {
        Task {
            do { try await play(lobby.resume()) } catch {}
        }
    }

    /// The game a turn notification was tapped for, unless one is open already.
    private func openNotifiedGame() {
        guard let code = quickActions.pendingGame, !showsGame else { return }
        quickActions.pendingGame = nil
        Task {
            do { try await play(lobby.open(code)) } catch {
                self.error = error.onlineMessage(otherwise: "This game is no longer available.")
            }
        }
    }

    private func play(_ match: OnlineMatch) {
        self.match = match
        showsGame = true
    }

    private func menuButton(
        _ title: LocalizedStringKey, _ identifier: String,
        size: MenuButtonLabel.Size = .large, style: MenuButtonLabel.Style = .filled,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            MenuButtonLabel(title, size: size, style: style)
        }
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(identifier)
    }
}

/// An online game's screen, opened from the Online, Host or Join page.
struct OnlineGameScreen: View {
    let match: OnlineMatch
    /// Called as the game opens, to stop the menu's music.
    let onPlay: () -> Void

    @AppStorage(SettingsKey.hasEnteredOnlineGame.name) private var hasEnteredOnlineGame = false

    var body: some View {
        GameScreen(setup: .online(match)).onAppear {
            hasEnteredOnlineGame = true
            onPlay()
        }
    }
}

extension View {
    /// The "Error" alert the online pages show when the server says no.
    func onlineErrorAlert(_ error: Binding<String?>) -> some View {
        alert("Error", isPresented: Binding { error.wrappedValue != nil } set: { if !$0 { error.wrappedValue = nil } }) {
            Button("OK") {}
        } message: {
            Text(verbatim: error.wrappedValue ?? "")
        }
    }
}

extension Error {
    /// What an online page says when this went wrong: that the server cannot be reached or wants
    /// a newer app, in those words, or else `fallback`.
    func onlineMessage(otherwise fallback: String) -> String {
        (self as? ServerError)?.message ?? fallback
    }
}
