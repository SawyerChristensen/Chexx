import SwiftUI

/// The code being typed on Join's page, on the featured button in place of Enter Code, a letter to
/// a slot, as Pocket Poker shows a table's, with the slots still to be typed left as dashes. The
/// code Host made is shown in the page's title instead (`MenuTitle`).
struct CodeSlots: View {
    let code: String

    /// Six capital letters, as 1.x and the server make them.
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

    /// A code as VoiceOver says it, a letter at a time.
    static func spoken(_ code: String) -> String {
        code.map(String.init).joined(separator: " ")
    }

    /// What can be part of a code, typed in any case: its letters, made capitals, and no more of
    /// them than a code has. Anything else, a slash included (it would name another document on the
    /// server), is left out.
    static func cleaned(_ text: String) -> String {
        String(text.uppercased().filter { ("A"..."Z").contains($0) }.prefix(length))
    }

    /// The field may hold what no slot shows: a digit, or a seventh letter. A backspace that took
    /// only such a one away would seem to do nothing, so it takes the last letter shown too. This
    /// is what is then left in the field, or nothing where the backspace needs no help.
    static func backspaced(from before: String, to now: String) -> String? {
        guard now.count < before.count, before.hasPrefix(now) else { return nil }
        let code = cleaned(now)
        return code == cleaned(before) ? String(code.dropLast()) : nil
    }
}
