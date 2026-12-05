import SwiftUI

/// A game's code on the featured button, a letter to a slot, as Pocket Poker shows a table's: the
/// code Host made, in place of Game Code, or the one being typed on Join's page, in place of Enter
/// Code, with the slots still to be typed left as dashes.
struct CodeSlots: View {
    let code: String

    /// Six capital letters, as 1.x and the matchmaking function make them (`OnlineLobby.newCode`).
    static let length = 6

    @Environment(\.menuScale) private var scale

    var body: some View {
        let letters = Array(code.prefix(Self.length))
        HStack(spacing: 6 * scale) {
            ForEach(0..<Self.length, id: \.self) { index in
                let isTyped = index < letters.count
                Text(verbatim: isTyped ? String(letters[index]) : "–")
                    .opacity(isTyped ? 1 : 0.4)
                    .frame(width: 28 * scale)
                    .contentTransition(.numericText())
            }
        }
        // The menu's serif, each letter in a slot of its own width, so the code is as even as a
        // monospaced one.
        .font(.system(size: 30 * scale, weight: .semibold, design: .serif))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .animation(.snappy, value: code)
    }

    /// What can be part of a code, typed in any case: its letters, made capitals, and no more of
    /// them than a code has. Anything else, a slash included (it would name another document on the
    /// server), is left out.
    static func cleaned(_ text: String) -> String {
        String(text.uppercased().filter { ("A"..."Z").contains($0) }.prefix(length))
    }
}

/// The featured button while it waits on something: a spinner where its words were, in the colour
/// of a filled button's words.
struct MenuButtonSpinner: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ProgressView()
            .tint(colorScheme == .dark ? MenuBackground.color(colorScheme) : .white)
    }
}
