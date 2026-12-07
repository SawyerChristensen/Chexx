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
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(entries.enumerated().dropFirst(3)), id: \.element.id) { index, entry in
                let isYou = entry.id == playerID
                if index > 3 {
                    Divider().padding(.horizontal, 16)
                }
                LeaderboardRow(rank: index + 1, entry: entry, isYou: isYou)
                    .background(isYou ? MenuBackground.track(colorScheme, theme) : .clear)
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

            PlayerAvatar(photo: entry.photo, width: avatarWidth)

            HStack(spacing: 8) {
                Text(entry.name)
                    .font(.system(.body, design: .serif).weight(isYou ? .semibold : .regular))
                    .lineLimit(1)
                if let flag = Country.flagEmoji(forCode: entry.country) {
                    Text(verbatim: flag)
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
    let photo: PlayerPhoto?
    let width: CGFloat

    var body: some View {
        let height = width * CGFloat(3).squareRoot() / 2
        Group {
            if let photo {
                PlayerPhotoView(photo: photo) { image in
                    image
                        .resizable()
                        .scaledToFill()
                } placeholder: {
                    Color.clear
                }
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

/// A player's photo, from the server's link to it (kept in the environment's `ImageCache`) or
/// from the JPEG itself, with `placeholder` until it is there.
struct PlayerPhotoView<Content: View, Placeholder: View>: View {
    let photo: PlayerPhoto
    @ViewBuilder var content: (Image) -> Content
    @ViewBuilder var placeholder: () -> Placeholder

    var body: some View {
        switch photo {
        case .url(let url):
            CachedAsyncImage(url: url, content: content, placeholder: placeholder)
        case .jpeg(let data):
            if let image = PlatformImage(data: data) {
                content(Image(platformImage: image))
            } else {
                placeholder()
            }
        }
    }
}

/// "You", beside the player's own name.
struct YouTag: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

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
            .background(theme.words(in: colorScheme), in: Capsule())
    }
}
