import HexChessUI
import SwiftUI

/// The player's rating and the country they represent, as two cards side by side. The country's
/// card opens the list of countries.
struct ProfileStats: View {
    @EnvironmentObject private var account: Account

    @State private var selectedCountry: Country?
    @State private var showsCountryPicker = false

    var body: some View {
        HStack(spacing: 12) {
            // account.elo is kept fresh without a server round trip on every appearance: Account
            // syncs it once per launch, and an online game updates it the moment it ends.
            StatCard(title: "Rating", systemImage: "chart.line.uptrend.xyaxis") {
                Text(verbatim: "\(account.elo)")
                    .font(.system(.title, design: .serif).weight(.bold))
                    .monospacedDigit()
            }
            .accessibilityIdentifier(A11y.Profile.rating)

            // A list sheet (not a Menu), because a 200-item menu is unwieldy on large screens.
            Button {
                showsCountryPicker = true
            } label: {
                StatCard(title: "Representing", systemImage: "flag.fill", opens: true) {
                    country
                }
            }
            .buttonStyle(.plain)
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Profile.country)
        }
        .fixedSize(horizontal: false, vertical: true)
        .sheet(isPresented: $showsCountryPicker) {
            CountryPickerSheet(countries: Country.sortedByName, selection: $selectedCountry)
        }
        .onAppear(perform: loadSelectedCountry)
        .onChange(of: selectedCountry) {
            guard let code = selectedCountry?.code else { return }
            account.setCountry(code)
            UserDefaults.standard.set(code, for: .country)
        }
    }

    @ViewBuilder
    private var country: some View {
        if let selectedCountry {
            HStack(spacing: 8) {
                Text(verbatim: selectedCountry.emoji)
                    .font(.title)
                Text(verbatim: selectedCountry.localizedName)
                    .font(.system(.headline, design: .serif))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
        } else {
            Text("Country")
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(.secondary)
        }
    }

    private func loadSelectedCountry() {
        // Account syncs the country from the server into UserDefaults once per launch, so local
        // storage is up to date without asking the server each time the profile shows.
        if let code = UserDefaults.standard.string(for: .country), let country = Country.withCode(code) {
            selectedCountry = country
        }
    }
}

/// A small heading over a value, on a card, both in the middle of it across. A chevron in the top
/// corner says that tapping the card opens something.
private struct StatCard<Value: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    /// Whether tapping it opens something, which a chevron says.
    var opens = false
    @ViewBuilder let value: Value

    var body: some View {
        VStack(spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                // As clear of the chevron on one side as on the other, to stay in the middle.
                .padding(.horizontal, opens ? 14 : 0)
            Spacer(minLength: 0)
            value
        }
        .multilineTextAlignment(.center)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if opens {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .padding(14)
            }
        }
        .profileCard()
        .contentShape(.rect(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
