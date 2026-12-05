import HexChessUI
import SwiftUI

/// Everyone below the podium, in one card with a hairline between rows. The player's own row is
/// tinted with the accent.
struct LeaderboardList: View {
    /// The whole board, best first; the list starts at fourth.
    let entries: [LeaderboardEntry]
    let playerID: String?
    let ownPlaceIsVisible: Binding<Bool>

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated().dropFirst(3)), id: \.element.id) { index, entry in
                let isYou = entry.id == playerID
                if index > 3 {
                    Divider().padding(.horizontal, 16)
                }
                LeaderboardRow(rank: index + 1, entry: entry, isYou: isYou)
                    .background(isYou ? MenuBackground.track(colorScheme) : .clear)
                    .tracksVisibility(isYou ? ownPlaceIsVisible : nil)
                    .accessibilityIdentifier(isYou ? A11y.Leaderboard.ownRow : A11y.Leaderboard.row(index + 1))
                    .id(entry.id)
            }
        }
        .background(Self.card(colorScheme))
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
    }

    /// A step off the menu's white, or its dark grey.
    static func card(_ colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? .platformSystemGray5 : .platformSystemGray6
    }
}

/// One player's line: place, picture, name and flag, and rating.
struct LeaderboardRow: View {
    let rank: Int
    let entry: LeaderboardEntry
    let isYou: Bool

    @ScaledMetric(relativeTo: .subheadline) private var rankWidth: CGFloat = 30
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 52
    @ScaledMetric(relativeTo: .body) private var avatarWidth: CGFloat = 36

    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: "\(rank)")
                .font(.system(.subheadline, design: .serif).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: rankWidth, alignment: .leading)

            PlayerAvatar(avatar: entry.avatar, width: avatarWidth)

            HStack(spacing: 8) {
                Text(entry.name)
                    .font(.system(.body, design: .serif).weight(isYou ? .semibold : .regular))
                    .lineLimit(1)
                if !entry.country.isEmpty {
                    Text(Country.flagEmoji(forCode: entry.country))
                        .font(.body)
                }
                if isYou {
                    YouTag()
                }
            }

            Spacer(minLength: 8)

            Text(verbatim: "\(entry.elo)")
                .font(.system(.body, design: .serif).weight(.semibold))
                .monospacedDigit()
        }
        .padding(.horizontal, 16)
        .frame(minHeight: height)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A player's Game Center or Play Games photo, in a hexagon like the board's tiles; for a player
/// who has not moved to either, a small faint hexagon, as the board drew for a player with no flag
/// before photos came.
struct PlayerAvatar: View {
    let avatar: Data?
    let width: CGFloat

    var body: some View {
        let height = width * CGFloat(3).squareRoot() / 2
        Group {
            if let image = avatar.flatMap(PlatformImage.init(data:)) {
                Image(platformImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipShape(FlatHexagon())
            } else {
                FlatHexagon()
                    .stroke(.tertiary, lineWidth: 1.5)
                    .frame(width: width * 0.47, height: width * 0.47 * CGFloat(3).squareRoot() / 2)
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}

/// "You", beside the player's own name.
struct YouTag: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("You")
            .font(.system(.caption, design: .serif).weight(.bold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(colorScheme == .dark ? MenuBackground.color(colorScheme) : .white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            // The darker accent the outlined buttons' words are in: white on the accent itself is
            // too faint at this size.
            .background(MenuButtonLabel.outlinedText(colorScheme), in: Capsule())
    }
}
