import SwiftUI

/// The profile of a signed-in player: picture, name, country, rating, account buttons and
/// achievements.
struct ProfileDetails: View {
    /// Shown when the account has no picture of its own.
    let gameCenterImage: PlatformImage?

    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var account: Account
    @FocusState private var focus: ProfileField?

    @State private var isEditing = false
    @State private var showDeleteConfirmation = false
    @State private var newDisplayName: String = ""
    @State private var selectedCountry: Country? = nil
    @State private var showCountryPicker = false

    var body: some View {
        VStack(spacing: 10) {
            picture
            displayName
            country

            // account.elo is kept fresh without a server round trip on every appearance: Account
            // syncs it once per launch, and an online game updates it the moment it ends.
            Text("Hex Chess Elo Rating:  \(account.elo)")
                .font(.system(.title3, design: .serif).weight(.medium))
                .onAppear {
                    // verifying happens outside the app (in the user's mail client), so re-check status whenever the profile is shown
                    account.refreshEmailVerification()
                }

            if !account.isEmailVerified {
                verificationBanner
            }

            accountButtons

            Divider()
                .padding(5)

            AchievementList()
        }
    }

    // MARK: - Picture and name

    @ViewBuilder
    private var picture: some View {
        if let theProfileImageURL = account.profileImageURL {
            CachedAsyncImage(url: theProfileImageURL) { image in
                image
                    .resizable()
                    .scaledToFit()
                    .clipShape(Circle())
                    .frame(width: 100, height: 100)
                    .padding(.bottom)
            } placeholder: {
                Circle()
                    .fill(Color.gray)
                    .frame(width: 100, height: 100)
                    .padding(.bottom)
            }
        } else if let gcImage = gameCenterImage {
            Image(platformImage: gcImage)
                .resizable()
                .scaledToFit()
                .clipShape(Circle())
                .frame(width: 100, height: 100)
                .padding(.bottom)
        }
    }

    private var displayName: some View {
        VStack {
            if isEditing {
                TextField("Enter new display name", text: $newDisplayName)
                    .focused($focus, equals: .displayName)
                    .onSubmit {
                        if !newDisplayName.isEmpty {
                            account.rename(to: newDisplayName)
                            newDisplayName = ""
                        }
                        isEditing = false
                        focus = nil
                    }
                    .padding()
                    .background(Color.platformSystemGray6)
                    .cornerRadius(8)
                    .padding(.horizontal)
                    .crossPlatformTextInputAutocapitalization(.words)
                    .disableAutocorrection(true)
            } else {
                HStack {
                    Text("Display Name:  \(account.displayName)")
                        .font(.system(.title3, design: .serif).weight(.medium))
                        .lineLimit(1)
                        .multilineTextAlignment(.leading)

                    Button(action: {
                        newDisplayName = ""
                        isEditing = true // Enter editing mode
                        focus = .displayName
                    }) {
                        Image(systemName: "pencil")
                            .font(.headline)
                            .foregroundColor(colorScheme == .dark ? Color.white : Color.black)
                    }
                    .crossPlatformHoverEffect()
                    .padding(.leading, 5)
                }
                .onChange(of: isEditing) {
                    if isEditing {
                        focus = .displayName
                    }
                }
            }
        }
    }

    // MARK: - Country

    private var country: some View {
        HStack {
            Text("Representing:")
                .font(.system(.title3, design: .serif).weight(.medium))
                .lineLimit(1)
                .layoutPriority(1)

            // A button (not a Menu) because a 200-item menu is unwieldy on large screens;
            // it opens a searchable list sheet instead.
            Button {
                showCountryPicker = true
            } label: {
                if let selectedCountry {
                    Text("\(selectedCountry.emoji) \(selectedCountry.localizedName)")
                } else {
                    Text("Country")
                }
            }
            .crossPlatformHoverEffect()
            .sheet(isPresented: $showCountryPicker) {
                CountryPickerSheet(countries: Country.sortedByName, selection: $selectedCountry)
            }
            .onAppear(perform: loadSelectedCountry)
            .onChange(of: selectedCountry) {
                guard let code = selectedCountry?.code else { return }
                // update memory and server storage:
                account.setCountry(code)
                // update local long-term storage:
                UserDefaults.standard.set(code, for: .country)
            }
        }
    }

    private func loadSelectedCountry() {
        // Account syncs the country from the server into UserDefaults once per launch, so local
        // storage is up to date without asking the server each time the profile shows.
        if let savedCountryCode = UserDefaults.standard.string(for: .country),
           let matchingCountry = Country.withCode(savedCountryCode) {
            self.selectedCountry = matchingCountry
        }
    }

    // MARK: - Account

    private var verificationBanner: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.yellow)
                Text("Please verify your email address (\(account.email))")
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
            }

            Button(action: {
                account.resendEmailVerification()
            }) {
                Text("Resend Verification Email")
                    .font(.subheadline)
                    .underline()
            }
            .crossPlatformHoverEffect()
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(Color.platformSystemGray5)
        .cornerRadius(12)
    }

    private var accountButtons: some View {
        HStack(spacing: 20) {
            Button(action: account.signOut) {
                Text("Sign Out")
                    .font(.system(.title3, design: .serif).weight(.medium))
                    .underline()
                    .padding(5)
                    .foregroundColor(colorScheme == .dark ? Color.white : Color.red)
            }
            .crossPlatformHoverEffect()

            Button(action: { showDeleteConfirmation = true }) {
                Text("Delete Account")
                    .font(.system(.title3, design: .serif).weight(.medium))
                    .underline()
                    .padding(5)
                    .foregroundColor(colorScheme == .dark ? Color.white : Color.red)
            }
            .crossPlatformHoverEffect()
            .alert(isPresented: $showDeleteConfirmation) {
                Alert(
                    title: Text("Delete Account"),
                    message: Text("Are you sure you want to delete your account? This action cannot be undone."),
                    primaryButton: .destructive(Text("Delete")) {
                        account.deleteAccount()
                    },
                    secondaryButton: .cancel()
                )
            }
        }
    }
}
