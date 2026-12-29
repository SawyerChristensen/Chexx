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
                    Divider()
                        .padding(.horizontal, 16)
                    // Off for now on every platform (Sawyer, December 2026): a thicker line after
                    // every fifth place, three of the system's hairlines under one another. `TO DO.md`
                    // has the item to find a better way to group places in fives.
                    // VStack(spacing: 0) {
                    //     ForEach(0..<Self.hairlines(before: index), id: \.self) { _ in
                    //         Divider()
                    //     }
                    // }
                    // .padding(.horizontal, 16)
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

    // Off for now, with the lines above that read it.
    // /// How many of the system's hairlines, one under another, go over the row at `index`: three
    // /// after every fifth place, so places can be counted in fives (Sawyer, December 2026: twice was
    // /// barely seen).
    // private static func hairlines(before index: Int) -> Int {
    //     index.isMultiple(of: 5) ? 3 : 1
    // }

    /// A step off the menu's white, or its dark background: on iPhone and iPad the grey iOS sets a
    /// grouped list's rows in on black (#1C1C1E), as the Settings app does (Sawyer, December 2026: a
    /// step lighter, it was chosen for the dark grey page that was). A Mac's stand-in for that grey
    /// is its dark page's own colour, so there a step lighter.
    static func card(_ colorScheme: ColorScheme) -> Color {
        #if os(macOS)
        colorScheme == .dark ? .platformSystemGray5 : .platformSystemGray6
        #else
        .platformSystemGray6
        #endif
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
                .font(.phone(.subheadline, design: .serif, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: rankWidth, alignment: .leading)

            PlayerAvatar(photo: entry.photo, name: entry.name, width: avatarWidth)

            nameLine

            Spacer(minLength: 8)

            Text(verbatim: "\(entry.elo)")
                .font(.phone(.body, design: .serif, weight: .semibold))
                .monospacedDigit()
                .accessibilityLabel(Text("Elo: \(String(entry.elo))"))
        }
        .padding(.horizontal, 16)
        .frame(minHeight: height)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The name, the flag and, on the player's own row, "You", as much as fits without cutting the
    /// name short: "You" goes first, then the flag, and only a name too long alone is cut short
    /// (Sawyer, December 2026: the player knows their own row, and their name matters more).
    /// VoiceOver still reads all three.
    private var nameLine: some View {
        let withFlag = Country.name(entry.name, withFlagOf: entry.country)
        let you = isYou ? Text("You") : Text(verbatim: "")
        return ViewThatFits(in: .horizontal) {
            if isYou {
                HStack(spacing: 8) {
                    name(withFlag).fixedSize()
                    YouTag()
                }
            }
            name(withFlag).fixedSize()
                .accessibilityValue(you)
            name(entry.name)
                .accessibilityLabel(Text(verbatim: withFlag))
                .accessibilityValue(you)
        }
    }

    private func name(_ words: String) -> some View {
        Text(verbatim: words)
            .font(.phone(.body, design: .serif, weight: isYou ? .semibold : .regular))
            .lineLimit(1)
    }
}

/// A player's Game Center or Play Games photo, in a hexagon like the board's tiles; for a player
/// who has not moved to either, their initial in the hexagon, filled (Sawyer, December 2026: the
/// small faint hexagon that stood there looked empty).
struct PlayerAvatar: View {
    let photo: PlayerPhoto?
    let name: String
    let width: CGFloat

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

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
                ZStack {
                    // The board's darkest tile, and in dark mode the accent (Sawyer, December 2026:
                    // the darker brown the words are in looked too brown).
                    FlatHexagon().fill(colorScheme == .dark ? theme.accent : theme.tiles[1])
                    PlayerInitial(
                        name: name, width: width,
                        color: colorScheme == .dark ? MenuBackground.color(colorScheme) : .white)
                }
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}

/// The letter a hexagon this wide shows for a player with no picture: the first letter of their
/// name, a capital in a script that has them and as it is in one that has not (李, ع), passing over
/// anything before it that is no letter or digit ("_ada" is A). Nothing for an empty name.
struct PlayerInitial: View {
    let name: String
    let width: CGFloat
    let color: Color

    var body: some View {
        if let initial = Self.initial(of: name) {
            Text(verbatim: initial)
                .font(.system(size: width * 0.38, weight: .semibold, design: .serif))
                .foregroundStyle(color)
                .accessibilityHidden(true)
        }
    }

    static func initial(of name: String) -> String? {
        guard let first = name.first(where: { $0.isLetter || $0.isNumber })
            ?? name.first(where: { !$0.isWhitespace })
        else { return nil }
        // A few letters have no one-letter capital ("ß" is "SS"): those stay as they are.
        let capital = String(first).uppercased()
        return capital.count == 1 ? capital : String(first)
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

/// "You", beside the player's own name, or over their picture on the podium.
struct YouTag: View {
    /// On the podium, the place's medal, with the dark words its number has (Sawyer, December
    /// 2026); nil in the list.
    var medal: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        Text("You")
            .font(.phone(.caption, design: .serif, weight: .bold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(words)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            // The darker accent the outlined buttons' words are in: white on the accent itself is
            // too faint at this size.
            .background(medal ?? theme.words(in: colorScheme), in: Capsule())
    }

    private var words: Color {
        if medal != nil { return Medal.words }
        return colorScheme == .dark ? MenuBackground.color(colorScheme) : .white
    }
}
