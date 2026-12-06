import HexChessUI
import SwiftUI

/// The online submenu: be paired with a stranger, or, side by side, Host a game for a friend or
/// Join one; under them the last game if it can be carried on, with the page's Back where it has
/// one (`MenuBackButton`). Laid out like the main
/// menu, whose buttons Random Match, Host and Join take the places of as the page opens
/// (`MenuMorph`), and Host and Join open pages that turn them over again (`HostMenu`, `JoinMenu`).
struct OnlineMenu: View {
    /// Opens another page: Host's, Join's, or the main menu.
    let open: (PlayTab.Page) -> Void
    /// Shows a game in the menu's place (`PlayTab`).
    let play: (GameSetup) -> Void

    @Environment(OnlineLobby.self) private var lobby
    @EnvironmentObject private var quickActions: QuickActionManager
    @Environment(\.menuHasPageBack) private var hasPageBack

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

            if hasPageBack || lobby.hasGameToResume {
                MenuPair {
                    MenuBackButton(slot: nil) { open(.main) }
                    if lobby.hasGameToResume {
                        menuButton("Resume", A11y.Online.resume, size: .regular, style: .outlined, action: resume)
                            .fadesAsPageLeaves()
                    }
                }
            }
        }
        .onlineErrorAlert($error)
        .onChange(of: quickActions.pendingGame, initial: true, openNotifiedGame)
    }

    // MARK: - Starting a game

    private func findRandomMatch() {
        showsSearch = true
        search = Task {
            do {
                let found = try await lobby.findRandomMatch()
                showsSearch = false
                play(.online(found))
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
            do { try await play(.online(lobby.resume())) } catch {}
        }
    }

    /// The game a turn notification was tapped for. The page is on screen only while no game is.
    private func openNotifiedGame() {
        guard let code = quickActions.pendingGame else { return }
        quickActions.pendingGame = nil
        Task {
            do { try await play(.online(lobby.open(code))) } catch {
                self.error = error.onlineMessage(otherwise: "This game is no longer available.")
            }
        }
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
