import HexChessUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The code of a game just made, to share with a friend, and the button that opens the game.
struct GameLinkSheet: View {
    /// Empty while the server makes the game.
    let code: String
    let onStart: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack {
            Text("Share this Game ID with your opponent:")
                .font(.title2)

            if code.isEmpty {
                ProgressView()
                    .padding()
            } else {
                Text(code)
                    .font(.system(size: 30, weight: .semibold, design: .monospaced))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                    .tracking(3)
                    .padding()
                    .accessibilityIdentifier(A11y.Online.code)

                Button(action: copy) {
                    Text("Copy to Clipboard")
                        .font(.system(size: 18, weight: .medium, design: .serif))
                        .underline()
                }
                .crossPlatformHoverEffect()
                .padding(.bottom, 24)
            }

            Button(action: onStart) {
                Text("Start Game →")
                    .font(.system(size: 34, weight: .semibold, design: .serif))
                    .padding()
                    .frame(minWidth: 240, maxHeight: 60)
                    .background(Color.accentColor)
                    .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : .white)
                    .clipShape(HexagonEdgeRectangleShape())
            }
            .crossPlatformHoverEffect()
            .padding()
            .disabled(code.isEmpty)
            .accessibilityIdentifier(A11y.Online.start)
        }
        .padding()
    }

    private func copy() {
        #if canImport(UIKit)
        UIPasteboard.general.string = code
        #elseif os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(code, forType: .string)
        #endif
    }
}
