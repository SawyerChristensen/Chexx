import HexChessUI
import SwiftUI

/// Where a friend's game code is typed in.
struct JoinGameSheet: View {
    /// Throws if the game cannot be joined.
    let onJoin: (String) async throws -> Void

    @State private var code = ""
    @State private var joining = false
    @State private var failed = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack {
            Text("Enter Game ID:")
                .font(.title2)
            TextField("Game ID", text: Binding(get: { code }, set: { code = Self.cleaned($0) }))
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .autocorrectionDisabled()
                .crossPlatformASCIICapableKeyboard()
                .padding()
                .onSubmit(join)
                .accessibilityIdentifier(A11y.Online.codeField)
            Button(action: join) {
                Text("Join Game →")
                    .font(.system(size: 34, weight: .semibold, design: .serif))
                    .padding()
                    .frame(minWidth: 240, maxHeight: 60)
                    .background(Color.accentColor)
                    .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : .white)
                    .clipShape(HexagonEdgeRectangleShape())
            }
            .crossPlatformHoverEffect()
            .padding()
            .disabled(joining)
            .accessibilityIdentifier(A11y.Online.join)
        }
        .padding()
        .alert("Error", isPresented: $failed) {
            Button("OK") {}
        } message: {
            Text(verbatim: "Failed to join the game.")
        }
    }

    /// Codes are capital letters. A slash would name another document on the server.
    static func cleaned(_ text: String) -> String {
        text.replacingOccurrences(of: "/", with: "").replacingOccurrences(of: "\\", with: "").uppercased()
    }

    private func join() {
        guard !joining else { return }
        joining = true
        Task {
            do { try await onJoin(code) } catch { failed = true }
            joining = false
        }
    }
}
