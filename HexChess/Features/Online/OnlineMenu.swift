import HexChessUI
import SwiftUI

/// The online submenu: carry on the last game, be paired with a stranger, or, side by side, make a
/// game and share its code or join one by its code. Each opens the game screen once the server has
/// the game. Laid out like the main menu's buttons, whose places Random Match, Create Game and
/// Join Game take as the page opens (`MenuMorph`).
struct OnlineMenu: View {
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    @Environment(OnlineLobby.self) private var lobby
    @AppStorage(SettingsKey.hasEnteredOnlineGame.name) private var hasEnteredOnlineGame = false

    @State private var match: OnlineMatch?
    @State private var showsGame = false
    /// A game was made and its code is showing.
    @State private var showsCode = false
    @State private var startsMadeGame = false
    @State private var showsJoin = false
    @State private var showsSearch = false
    @State private var search: Task<Void, Never>?
    @State private var error: String?

    @Environment(\.menuScale) private var scale

    var body: some View {
        VStack(spacing: 26 * scale) {
            if lobby.hasGameToResume {
                menuButton("Resume", A11y.Online.resume, action: resume)
                    .fadesAsPageLeaves()
            }
            menuButton(
                "Random Match", A11y.Online.randomMatch,
                size: lobby.hasGameToResume ? .regular : .large,
                style: lobby.hasGameToResume ? .outlined : .filled,
                action: findRandomMatch
            )
            .morphs(as: .singlePlayer)
            .sheet(isPresented: $showsSearch, onDismiss: stopSearching) {
                RandomMatchSheet(onCancel: { showsSearch = false })
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
            HStack(spacing: 12 * scale) {
                menuButton(
                    "Create Game", A11y.Online.create, size: .regular, style: .outlined,
                    action: create
                )
                .morphs(as: .passAndPlay)
                .sheet(isPresented: $showsCode, onDismiss: discardUnplayedGame) {
                    GameLinkSheet(code: match?.code ?? "") {
                        startsMadeGame = true
                        showsCode = false
                        showsGame = true
                    }
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
                }
                menuButton("Join Game", A11y.Online.joinGame, size: .regular, style: .outlined) {
                    showsJoin = true
                }
                .morphs(as: .online)
                .sheet(isPresented: $showsJoin) {
                    JoinGameSheet { code in try await play(lobby.join(code)) }
                        .presentationDetents([.medium])
                        .presentationDragIndicator(.visible)
                }
            }
        }
        .alert("Error", isPresented: Binding { error != nil } set: { if !$0 { error = nil } }) {
            Button("OK") {}
        } message: {
            Text(verbatim: error ?? "")
        }
        .navigationDestination(isPresented: $showsGame) {
            if let match {
                GameScreen(setup: .online(match)).onAppear {
                    hasEnteredOnlineGame = true
                    onPlay()
                }
            }
        }
    }

    // MARK: - Starting a game

    private func create() {
        match = nil
        startsMadeGame = false
        showsCode = true
        Task {
            do {
                match = try await lobby.create()
            } catch {
                showsCode = false
                self.error = "Failed to create a game."
            }
        }
    }

    /// The code was shown but the game was not started: nobody should be able to join it.
    private func discardUnplayedGame() {
        guard !startsMadeGame, let match else { return }
        lobby.discard(match)
        self.match = nil
    }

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
                self.error = "Failed to join matchmaking queue."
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

    private func play(_ match: OnlineMatch) {
        self.match = match
        showsJoin = false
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
