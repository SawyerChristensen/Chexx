import HexChessUI
import SwiftUI

/// "Opponent:", their photo and their name with their flag, over an online game's heading.
///
/// A stranger from random matchmaking gets a plain figure instead of their photo.
struct OpponentBadge: View {
    let match: OnlineMatch

    var body: some View {
        if let opponent = match.opponent {
            HStack(spacing: 10) {
                Text("Opponent:")
                    .font(.system(.title2, design: .serif))
                photo(of: opponent)
                Text(opponent.country.isEmpty
                     ? opponent.displayName
                     : "\(Country.flagEmoji(forCode: opponent.country)) \(opponent.displayName)")
                    .font(.system(.title2, design: .serif).weight(.semibold))
            }
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(A11y.Online.opponent)
        }
    }

    @ViewBuilder
    private func photo(of opponent: PlayerProfile) -> some View {
        if match.isRandomMatch {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .foregroundColor(.gray)
                .frame(width: 40, height: 40)
        } else if let url = opponent.photoURL {
            CachedAsyncImage(url: url) { image in
                image.resizable().aspectRatio(contentMode: .fill)
                    .frame(width: 40, height: 40).clipShape(Circle())
            } placeholder: {
                Circle().fill(Color.gray).frame(width: 40, height: 40)
            }
        } else if let image = opponent.gameCenterPhoto.flatMap({ Data(base64Encoded: $0) }).flatMap(PlatformImage.init(data:)) {
            Image(platformImage: image)
                .resizable().aspectRatio(contentMode: .fill)
                .frame(width: 40, height: 40).clipShape(Circle())
        }
    }
}
