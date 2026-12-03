import AuthenticationServices
import GoogleSignInSwift
import SwiftUI

/// The profile page while nobody is signed in: email and password, Google, or Apple. In the
/// menu's look: its serif, fields on the pickers' track, and its buttons, all of it times
/// `menuScale`.
struct SignInForm: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.menuScale) private var scale
    @EnvironmentObject private var account: Account
    @FocusState private var focus: ProfileField?

    @State private var password = ""

    var body: some View {
        VStack(spacing: 14 * scale) {
            Text("Login")
                .font(.system(size: 34 * scale, weight: .semibold, design: .serif))
                .padding(.bottom, 10 * scale)

            TextField("Email", text: $account.email)
                .crossPlatformTextInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .menuField()
                .focused($focus, equals: .email)
                .submitLabel(.next) // "Next" on the keyboard, which moves to the password
                .onSubmit { focus = .password }

            SecureField("Password", text: $password)
                .crossPlatformTextInputAutocapitalization(.never)
                .disableAutocorrection(true)
                .menuField()
                .focused($focus, equals: .password)
                .submitLabel(.go) // "Go" on the keyboard, which signs in
                .onSubmit { account.signIn(email: account.email, password: password) }

            if !account.errorMessage.isEmpty {
                Button(action: {
                    account.sendPasswordReset(email: account.email)
                }) {
                    Text(resetPasswordTextAppend())
                        .padding()
                        .foregroundColor(.red)
                }
                .crossPlatformHoverEffect()
            }

            emailButtons
                .padding(.top, 6 * scale)

            HStack(spacing: 12 * scale) {
                VStack { Divider() }
                Text("or")
                    .font(.system(size: 17 * scale, design: .serif))
                    .foregroundStyle(.secondary)
                VStack { Divider() }
            }
            .padding(.vertical, 8 * scale)

            googleButton
            appleButton
        }
        .frame(maxWidth: MenuButtonLabel.width * scale)
    }

    private var emailButtons: some View {
        HStack(spacing: 12 * scale) {
            Button {
                account.signIn(email: account.email, password: password)
            } label: {
                MenuButtonLabel("Sign In", size: .regular)
            }
            .crossPlatformHoverEffect()

            Button {
                account.register(email: account.email, password: password)
            } label: {
                MenuButtonLabel("Register", size: .regular, style: .outlined)
            }
            .crossPlatformHoverEffect()
        }
    }

    /// As tall as Apple's and the same shape, the logo beside the words as Apple's is; white with a
    /// grey edge (dark in dark mode), as Google asks.
    private var googleButton: some View {
        Button {
            Task { await account.signInWithGoogle() }
        } label: {
            HStack(spacing: 10 * scale) {
                Image("google_logo")
                    .resizable()
                    .frame(width: 24 * scale, height: 24 * scale)
                Text("Sign in with Google")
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

    private func resetPasswordTextAppend() -> AttributedString {
        var attributedString = AttributedString(account.errorMessage)

        if account.errorMessage == "The email address is already in use by another account." {
            attributedString += AttributedString(" Reset Password?")

            // Apply underline to "Reset Password?"
            if let range = attributedString.range(of: "Reset Password?") {
                attributedString[range].underlineStyle = .single
            }
        }

        return attributedString
    }
}
