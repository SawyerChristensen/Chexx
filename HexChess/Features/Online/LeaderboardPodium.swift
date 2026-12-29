import SwiftUI

/// The best three, side by side: first in the middle under a crown, second on its left and third on
/// its right, each in a hexagon of their medal's colour around their picture, or, for a player who
/// has not moved to Game Center (or Play Games), their initial on a hexagon of the medal itself.
struct LeaderboardPodium: View {
    /// The best three, best first; fewer while the board is short.
    let entries: [LeaderboardEntry]
    let playerID: String?
    let ownPlaceIsVisible: Binding<Bool>

    var body: some View {
        HStack(alignment: .podiumName, spacing: 8) {
            ForEach([2, 1, 3], id: \.self) { rank in
                if rank <= entries.count {
                    let entry = entries[rank - 1]
                    let isYou = entry.id == playerID
                    PodiumPlace(rank: rank, entry: entry, isYou: isYou)
                        .tracksVisibility(isYou ? ownPlaceIsVisible : nil)
                        .id(entry.id)
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct PodiumPlace: View {
    let rank: Int
    let entry: LeaderboardEntry
    let isYou: Bool

    private var medal: Color { Medal.color(forPlace: rank) }
    private var width: CGFloat { rank == 1 ? 108 : 86 }

    var body: some View {
        VStack(spacing: 6) {
            if rank == 1 {
                Image(systemName: "crown.fill")
                    .font(.system(size: 26))
                    .foregroundStyle(medal)
                    // Kept while the board loads, when everything else is greyed out.
                    .unredacted()
                    .accessibilityHidden(true)
            }
            // Over the picture, as the crown is, and under the crown (Sawyer, December 2026).
            if isYou {
                YouTag(medal: medal)
            }
            medallion
                // Room for the place, which hangs off the bottom.
                .padding(.bottom, 14)
            nameLine
                .alignmentGuide(.podiumName) { $0[.firstTextBaseline] }
            Text(verbatim: "\(entry.elo)")
                .font(.phone(rank == 1 ? .title2 : .title3, design: .serif, weight: .bold))
                .monospacedDigit()
                .accessibilityLabel(Text("Elo: \(String(entry.elo))"))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        // First, second, third, though second stands at the left; and the podium before the list.
        .accessibilitySortPriority(Double(4 - rank))
    }

    private var height: CGFloat { width * CGFloat(3).squareRoot() / 2 }

    /// The player's name and their flag (`Country.name`, so none where it is hidden here), taken
    /// apart: the flag is on the picture.
    private var nameAndFlag: (name: String, flag: String?) {
        Country.split(Country.name(entry.name, withFlagOf: entry.country))
    }

    /// The name alone, the flag being on the picture; smaller where it does not fit, and only a
    /// name too long even so is cut short (Sawyer, December 2026). VoiceOver still hears the flag
    /// with it.
    private var nameLine: some View {
        ViewThatFits(in: .horizontal) {
            name.fixedSize()
            name.minimumScaleFactor(0.75)
        }
        .accessibilityLabel(Text(verbatim: Country.name(entry.name, withFlagOf: entry.country)))
    }

    private var name: some View {
        Text(verbatim: nameAndFlag.name)
            .font(.phone(.subheadline, design: .serif, weight: .semibold))
            .lineLimit(1)
    }

    private var medallion: some View {
        ZStack {
            FlatHexagon().fill(medal.opacity(0.18))
            // Inside the edge, which is drawn over it.
            if entry.photo != nil {
                PlayerAvatar(photo: entry.photo, name: entry.name, width: width - 4)
            } else {
                metal
                    .frame(width: width - 4, height: (width - 4) * CGFloat(3).squareRoot() / 2)
            }
            FlatHexagon().stroke(medal, lineWidth: 3).padding(1.5)
        }
        .frame(width: width, height: height)
        .overlay {
            // The place hangs from the middle of the picture's foot; with a flag it steps left and
            // the flag stands beside it, over the picture, as the game-over card has a flag on a
            // picture (Sawyer, December 2026: at the two corners they were far too far apart, and
            // touching too close).
            if let flag = nameAndFlag.flag {
                place.position(x: width / 2 - 21, y: height)
                Text(verbatim: flag)
                    .font(.system(size: 32))
                    .position(x: width / 2 + 25, y: height)
                    .accessibilityHidden(true)
            } else {
                place.position(x: width / 2, y: height)
            }
        }
    }

    private var place: some View {
        Text(verbatim: "\(rank)")
            .font(.system(size: 15, weight: .bold, design: .serif))
            .foregroundStyle(Medal.words)
            .frame(width: 32, height: 28)
            .background(FlatHexagon().fill(medal))
    }

    /// For a player with no picture, their initial on the medal itself, lit from the top left as
    /// metal is, in the medal's edge where a photo would be (Sawyer, December 2026: without the
    /// edge it looked worse).
    private var metal: some View {
        let shade = Medal.shade(forPlace: rank)
        return ZStack {
            FlatHexagon().fill(Medal.metal(forPlace: rank))
            FlatHexagon().fill(LinearGradient(
                // A second, fainter light after the shade between them is what reads as polish.
                stops: [
                    .init(color: .white.opacity(0.7), location: 0),
                    .init(color: .white.opacity(0.05), location: 0.38),
                    .init(color: shade.opacity(0.12), location: 0.58),
                    .init(color: .white.opacity(0.22), location: 0.78),
                    .init(color: shade.opacity(0.38), location: 1),
                ],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            // Pressed into the metal a little, which keeps white legible on bright gold.
            PlayerInitial(name: entry.name, width: width, color: .white)
                .shadow(color: shade.opacity(0.4), radius: 1.5, y: 1)
        }
    }
}

extension VerticalAlignment {
    /// The three names on the podium, on one line, whatever stands above and below them.
    nonisolated private enum PodiumName: AlignmentID {
        static func defaultValue(in dimensions: ViewDimensions) -> CGFloat {
            dimensions[.bottom]
        }
    }

    fileprivate static var podiumName: VerticalAlignment { VerticalAlignment(PodiumName.self) }
}

/// Gold, silver and bronze, for the podium.
enum Medal {
    static func color(forPlace rank: Int) -> Color {
        switch rank {
        case 1: Color(red: 0.89, green: 0.70, blue: 0.22)
        case 2: Color(red: 0.66, green: 0.70, blue: 0.75)
        default: Color(red: 0.77, green: 0.50, blue: 0.29)
        }
    }

    /// The metal a player with no picture is shown on: gold brighter and paler than its edge, which
    /// looked dull lit and shaded, and a bright yellow too yellow (Sawyer, December 2026).
    static func metal(forPlace rank: Int) -> Color {
        rank == 1 ? Color(red: 0.95, green: 0.81, blue: 0.43) : color(forPlace: rank)
    }

    /// What shades that metal: for gold a brown, since black over yellow turns it olive, and a
    /// muted one, since a saturated one turned it orange (Sawyer, December 2026).
    static func shade(forPlace rank: Int) -> Color {
        rank == 1 ? Color(red: 0.42, green: 0.32, blue: 0.14) : .black
    }

    /// What is written on a medal: the place's number, and "You".
    static let words = Color(white: 0.12)
}

/// A regular hexagon, flat on top like the board's tiles, as large as fits.
nonisolated struct FlatHexagon: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width / 2, rect.height / CGFloat(3).squareRoot())
        let halfHeight = radius * CGFloat(3).squareRoot() / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: CGPoint(x: center.x - radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x - radius / 2, y: center.y - halfHeight))
        path.addLine(to: CGPoint(x: center.x + radius / 2, y: center.y - halfHeight))
        path.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x + radius / 2, y: center.y + halfHeight))
        path.addLine(to: CGPoint(x: center.x - radius / 2, y: center.y + halfHeight))
        path.closeSubpath()
        return path
    }
}
