import AuthenticationServices
import GoogleSignInSwift
import SwiftUI

/// The profile page while nobody is signed in: email and password, Google, or Apple.
struct SignInForm: View {
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var account: Account
    @FocusState private var focus: ProfileField?

    @State private var password = ""

    var body: some View {
        VStack(spacing: 10) {
            Text("Login")
                .font(.largeTitle)
                .fontWeight(.medium)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 10)

            HStack {
                TextField("Email", text: $account.email)
                    .crossPlatformTextInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .padding()
                    .background(Color.platformSystemGray5)
                    .cornerRadius(12)
                    .focused($focus, equals: .email)
                    .submitLabel(.next) //show "next" on the keyboard
                    .onSubmit {
                        self.focus = .password // Move to password field when "Next" is pressed
                    }
            }

            HStack {
                SecureField("Password", text: $password)
                    .crossPlatformTextInputAutocapitalization(.never)
                    .disableAutocorrection(true)
                    .padding()
                    .background(Color.platformSystemGray5)
                    .cornerRadius(12)
                    .focused($focus, equals: .password)
                    .submitLabel(.go) // Show "Go" on the keyboard
                    .onSubmit {
                        account.signIn(email: account.email, password: password) // Call login function when "Go" is pressed
                    }
            }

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

            HStack {
                VStack { Divider() }
                Text("or")
                VStack { Divider() }
            }
            .padding(.bottom, 10)

            googleButton
            appleButton
        }
    }

    private var emailButtons: some View {
        HStack {
            Button(action: { account.signIn(email: account.email, password: password) }) {
                Text("Sign In")
                    .padding()
                    .background(Color.platformSystemGray4)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            .crossPlatformHoverEffect()
            .padding()

            Button(action: { account.register(email: account.email, password: password) }) {
                Text("Register")
                    .padding()
                    .background(Color.platformSystemGray4)
                    .foregroundColor(.white)
                    .cornerRadius(12)
            }
            .crossPlatformHoverEffect()
            .padding()
        }
    }

    private var googleButton: some View {
        Button(action: {
            Task {
                await account.signInWithGoogle()
            }
        }) {
            Text("Sign in with Google")
                .fontWeight(.medium)
                .foregroundColor(colorScheme == .dark ? .white : .black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(alignment: .leading) {
                    Image("google_logo")
                        .resizable()
                        .frame(width: 32, height: 32, alignment: .center)
                }
        }
        .crossPlatformHoverEffect()
        .padding(.vertical, 10)
        .buttonStyle(.bordered) //gives rounded edges
    }

    private var appleButton: some View {
        SignInWithAppleButton { request in
            account.signInWithAppleRequest(request)
        } onCompletion: { result in
            account.signInWithAppleCompletion(result)
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        .id(colorScheme) //this forces swiftui to switch the button color scheme when the user changes the scheme
        .frame(height: 50)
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
