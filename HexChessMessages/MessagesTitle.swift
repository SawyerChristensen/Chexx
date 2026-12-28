import SwiftUI
import UIKit

/// The king and "Hex Chess": small and level with the gear in the keyboard's place, large over
/// the menu at the window's full height. Two views, placed apart by `MessagesLayout`: once a game
/// against someone playing White is open at full height, the king leaves the name and stands in
/// their bar as their king, and goes back beside the name when the game is put away; where the
/// player here plays White it fades out instead, and their own bar has its king (Sawyer, December
/// 2026). The name stays at the top, in the middle.
enum MessagesTitle {
    /// How much smaller it is drawn in the keyboard's place and over a game.
    static let smallScale: CGFloat = 0.64
    /// The king's height: in the keyboard's place, before it is drawn smaller, it is the taller,
    /// so that the king is large beside its name there (Sawyer, December 2026).
    static let kingHeight: CGFloat = 46
    static let smallKingHeight: CGFloat = 64
    /// Between the king and the name, before either is drawn smaller: at full height, and in the
    /// keyboard's place, where at the large title's gap the king stood close to its name (Sawyer,
    /// December 2026).
    static let spacing: CGFloat = 8
    static let smallSpacing: CGFloat = 14
    static let fontSize: CGFloat = 36
    /// How tall it is as drawn in the keyboard's place: the king's height.
    static let smallHeight = smallKingHeight * smallScale
    /// How much larger the king is drawn while it goes between the name and the opponent's bar: as
    /// large as a piece picked up off the board, which it is carried as. Not used for now: see the
    /// king in `MessagesScene`.
    static let carriedScale: CGFloat = 1.25

    /// The widest name, at full size, that stands in the middle of the top row: a longer one starts
    /// at the row's leading edge, where it always stood (Sawyer, December 2026). English's is 175
    /// points; Chinese and Hindi, at 216 and 226, are the longest in the middle, and Japanese,
    /// Russian, Turkish, Armenian, Arabic and Italian, from 252 to 301, start at the edge.
    static let widestCentered: CGFloat = 240

    /// The name in the person's language, as wide as `MessagesTitleName` draws it at full size.
    static let nameWidth: CGFloat = {
        let plain = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        let font = plain.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: fontSize) } ?? plain
        return ceil((String(localized: "Hex Chess") as NSString).size(withAttributes: [.font: font]).width)
    }()
}

/// "Hex Chess", at full size drawn `scale` times smaller.
struct MessagesTitleName: View {
    let scale: CGFloat

    var body: some View {
        Text("Hex Chess")
            .font(.system(size: MessagesTitle.fontSize, weight: .semibold, design: .serif))
            .lineLimit(1)
            .fixedSize()
            .scaleEffect(scale)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The title's white king: the same picture as White's king in a player's bar, which it becomes
/// at a table against someone playing White.
struct MessagesTitleKing: View {
    var body: some View {
        Image("white_king_logo")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}
