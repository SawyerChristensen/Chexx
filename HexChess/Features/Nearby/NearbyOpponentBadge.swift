import HexChessUI
import SwiftUI

/// "Opponent:" and the name the other player goes by, above a game played nearby. Nothing, for a
/// player with no name.
struct NearbyOpponentBadge: View {
    let match: NearbyMatch

    var body: some View {
        if let name = match.opponentName, !name.isEmpty {
            HStack(spacing: 10) {
                Text("Opponent:")
                    .font(.system(.title2, design: .serif))
                Text(verbatim: name)
                    .font(.system(.title2, design: .serif).weight(.semibold))
            }
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(A11y.Online.opponent)
        }
    }
}
