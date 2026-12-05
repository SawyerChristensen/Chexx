import SwiftUI

/// The best three, side by side: first in the middle under a crown, second on its left and third on
/// its right, each in a hexagon of their medal's colour around their picture, which stays empty for
/// a player who has not moved to Game Center (or Play Games).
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
            medallion
                // Room for the place, which hangs off the bottom.
                .padding(.bottom, 14)
            HStack(spacing: 4) {
                Text(entry.name)
                    .font(.system(.subheadline, design: .serif).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if !entry.country.isEmpty {
                    Text(Country.flagEmoji(forCode: entry.country))
                        .font(.subheadline)
                }
            }
            .alignmentGuide(.podiumName) { $0[.firstTextBaseline] }
            if isYou {
                YouTag()
            }
            Text(verbatim: "\(entry.elo)")
                .font(.system(rank == 1 ? .title2 : .title3, design: .serif).weight(.bold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var medallion: some View {
        ZStack {
            FlatHexagon().fill(medal.opacity(0.18))
            if entry.avatar != nil {
                // Inside the edge, which is drawn over it.
                PlayerAvatar(avatar: entry.avatar, width: width - 4)
            }
            FlatHexagon().stroke(medal, lineWidth: 3).padding(1.5)
        }
        .frame(width: width, height: width * CGFloat(3).squareRoot() / 2)
        .overlay(alignment: .bottom) {
            Text(verbatim: "\(rank)")
                .font(.system(size: 15, weight: .bold, design: .serif))
                .foregroundStyle(Color(white: 0.12))
                .frame(width: 32, height: 28)
                .background(FlatHexagon().fill(medal))
                .offset(y: 14)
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
