import HexChessUI
import SwiftUI

/// Shown while the matchmaking queue looks for an opponent.
struct RandomMatchSheet: View {
    let onCancel: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme

    var body: some View {
        VStack {
            ProgressView()
                .padding()

            searching
                .padding()

            Button(action: onCancel) {
                Text("Cancel")
                    .font(.system(size: 26, weight: .semibold, design: .serif))
                    .padding()
                    .frame(minWidth: 200, maxHeight: 60)
                    .background(theme.accent)
                    .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : .white)
                    .clipShape(HexagonEdgeRectangleShape())
            }
            .crossPlatformHoverEffect()
            .padding()
        }
        .padding()
    }

    /// "Searching for opponent", then one, two and three dots, over and over.
    private var searching: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            let dots = Int(timeline.date.timeIntervalSinceReferenceDate * 2) % 4
            Text(NSLocalizedString("Searching for opponent", comment: "Random matchmaking searching text")
                 + String(repeating: ".", count: dots))
                .font(.system(size: 22, weight: .semibold, design: .serif))
                .foregroundColor(colorScheme == .dark ? .white : .black)
        }
    }
}
