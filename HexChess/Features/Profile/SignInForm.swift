import AuthenticationServices
import SwiftUI

/// Signing in with Google or Apple: for a 1.x player coming back to the account they made with one
/// of them, from the guest's profile (`GuestProfile`). 2.0 makes no new accounts this way; a new
/// player is a Game Center player, or a guest.
struct SignInForm: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.menuScale) private var scale
    @EnvironmentObject private var account: Account

    var body: some View {
        VStack(spacing: 12 * scale) {
            GoogleButton("Sign in with Google") {
                Task { await account.signInWithGoogle() }
            }
            appleButton

            if !account.errorMessage.isEmpty {
                Text(account.errorMessage)
                    .font(.system(size: 15 * scale))
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: MenuButtonLabel.width * scale)
    }

    private var appleButton: some View {
        SignInWithAppleButton { request in
            account.signInWithAppleRequest(request)
        } onCompletion: { result in
            account.signInWithAppleCompletion(result)
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .id(colorScheme) //this forces swiftui to switch the button color scheme when the user changes the scheme
        .frame(height: 50 * scale)
        .clipShape(Capsule()) //also gives rounded edges
    }
}

/// As tall as Apple's button and the same shape, the logo beside the words as Apple's is; white
/// with a grey edge (dark in dark mode), as Google asks. Signing in, and linking Google to a Game
/// Center account.
struct GoogleButton: View {
    private let title: LocalizedStringKey
    private let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.menuScale) private var scale

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10 * scale) {
                Image("google_logo")
                    .resizable()
                    .frame(width: 24 * scale, height: 24 * scale)
                Text(title)
                    .font(.system(size: 19 * scale, weight: .medium))
            }
            .foregroundStyle(colorScheme == .dark ? Color.white : Color.black)
            .frame(maxWidth: .infinity)
            .frame(height: 50 * scale)
            .background(Capsule().fill(colorScheme == .dark ? Color.black : Color.white))
            .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1))
            .contentShape(Capsule())
        }
        .crossPlatformHoverEffect()
    }
}
