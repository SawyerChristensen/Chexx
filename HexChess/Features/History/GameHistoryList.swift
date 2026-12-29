import HexChessFormats
import HexChessUI
import SwiftUI

/// The player's past games, the last played first, whoever they were against and however they were
/// played: the CPU, two people at this device, online, nearby, on a FaceTime call, and in the
/// iMessage app. Each opens to be stepped through (`GameReviewPage`). On the profile, in the
/// achievements' place (`ProfileView`), under a heading that stays as they scroll
/// (`GameHistoryHeading`).
struct GameHistoryList: View {
    let open: (GameRecord) -> Void

    @Environment(\.gameServices) private var services
    @Environment(\.scenePhase) private var scenePhase

    /// Nil until the files have been read.
    @State private var games: [GameRecord]?

    var body: some View {
        Group {
            if let games {
                if games.isEmpty { nothing } else { list(games) }
            } else {
                Color.clear
            }
        }
        // Each time the tab, or the app, comes back: a game may have been played meanwhile, in the
        // Play tab or in Messages. And as games arrive from the player's other devices.
        .task(id: [scenePhase == .active ? 1 : 0, services.historyCloud?.arrivals ?? 0]) { await load() }
        .onAppear { services.historyCloud?.sync() }
    }

    /// Rows are made as they come into sight: there may be thousands.
    private func list(_ games: [GameRecord]) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(games.enumerated()), id: \.element.id) { index, game in
                VStack(spacing: 0) {
                    if index > 0 {
                        // Level with the names, clear of the kings.
                        Divider().padding(.leading, 69)
                    }
                    GameHistoryRow(record: game) { open(game) }
                        .accessibilityIdentifier(A11y.Profile.historyGame(index + 1))
                }
            }
        }
        // The first and last rows' highlight, to the card's round corners.
        .clipShape(ProfileCard.shape)
        .profileCard()
    }

    /// Games were not kept before 2.1, so a player of long standing has none here either.
    private var nothing: some View {
        Text("Play some games first to start seeing them here!")
            .font(.phone(.body, design: .serif))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 24)
            .padding(.vertical, 32)
            .profileCard()
    }

    private func load() async {
        guard let history = services.history else { return games = [] }
        // Hundreds of small files, off the main thread.
        let kept = await Task.detached(priority: .userInitiated) { history.games() }.value
        guard !Task.isCancelled, kept != games else { return }
        withAnimation(games == nil ? .smooth(duration: 0.2) : nil) { games = kept }
    }
}

/// Over the past games, where the achievements have their title and bar (`AchievementHeading`), and
/// as tall: the title, and a line in the bar's place for the games to scroll under.
struct GameHistoryHeading: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Game History")
                .font(.phone(.title2, design: .serif, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            // As tall as the achievements' bar, which is taller on a Mac.
            ProgressView(value: 0, total: 1)
                .hidden()
                .overlay { Divider() }
        }
        .padding(.horizontal, 4)
    }
}
