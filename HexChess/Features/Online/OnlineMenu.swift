import HexChessKit
import HexChessUI
import SwiftUI

/// The online submenu: make a game and share its code, join one by its code, be paired with a
/// stranger, or carry on the last game. Each opens the game screen once the server has the game.
struct OnlineMenu: View {
    /// Called as a game opens, to stop the menu's music.
    let onPlay: () -> Void

    @Environment(OnlineLobby.self) private var lobby
    @Environment(\.colorScheme) private var colorScheme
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

    var body: some View {
        VStack {
            menuButton("Create Game", A11y.Online.create, action: create)
                .sheet(isPresented: $showsCode, onDismiss: discardUnplayedGame) {
                    GameLinkSheet(code: match?.code ?? "") {
                        startsMadeGame = true
                        showsCode = false
                        showsGame = true
                    }
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
                }
            menuButton("Join Game", A11y.Online.joinGame) { showsJoin = true }
                .sheet(isPresented: $showsJoin) {
                    JoinGameSheet { code in try await play(lobby.join(code)) }
                        .presentationDetents([.medium])
                        .presentationDragIndicator(.visible)
                }
            menuButton("Random Match", A11y.Online.randomMatch, action: findRandomMatch)
                .sheet(isPresented: $showsSearch, onDismiss: stopSearching) {
                    RandomMatchSheet(onCancel: { showsSearch = false })
                        .presentationDetents([.medium])
                        .presentationDragIndicator(.visible)
                }
            if lobby.hasGameToResume {
                menuButton("Resume", A11y.Online.resume, action: resume)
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
        _ title: LocalizedStringKey, _ identifier: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 26, weight: .semibold, design: .serif))
                .padding()
                .frame(minWidth: 273, maxHeight: 71)
                .background(Color.accentColor)
                .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                .clipShape(HexagonEdgeRectangleShape())
        }
        .crossPlatformHoverEffect()
        .padding(8)
        .accessibilityIdentifier(identifier)
    }
}
