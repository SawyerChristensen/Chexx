import SwiftUI

/// The words on one of the menu's large hexagon-ended buttons.
struct MenuButtonLabel: View {
    let title: LocalizedStringKey

    @Environment(\.colorScheme) private var colorScheme

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 26, weight: .semibold, design: .serif))
            .padding()
            .frame(minWidth: 273, maxHeight: 71)
            .background(Color.accentColor)
            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
            .clipShape(HexagonEdgeRectangleShape())
    }
}

/// The smaller button that closes a full-screen page opened from the menu.
struct CloseButtonLabel: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text("Close")
            .font(.system(size: 24, weight: .semibold, design: .serif))
            .padding()
            .frame(minWidth: 189, maxHeight: 47)
            .background(Color.accentColor)
            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
            .clipShape(HexagonEdgeRectangleShape())
    }
}
