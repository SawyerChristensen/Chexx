import HexChessUI
import SwiftUI

/// The player's rating and the country they represent, in one slim card: two cells either side of
/// a hairline, each a small heading over a single line. The country's cell opens the list of
/// countries.
struct ProfileStats: View {
    @EnvironmentObject private var account: Account

    @State private var selectedCountry: Country?
    @State private var showsCountryPicker = false

    var body: some View {
        HStack(spacing: 0) {
            // account.elo is kept fresh without a server round trip on every appearance: Account
            // syncs it once per launch, and an online game updates it the moment it ends.
            StatCell(title: "Elo Rating") {
                Text(verbatim: "\(account.elo)")
                    .font(.system(.title3, design: .serif).weight(.bold))
                    .monospacedDigit()
            }
            .accessibilityIdentifier(A11y.Profile.rating)

            Divider()
                .padding(.vertical, 12)

            // A list sheet (not a Menu), because a 200-item menu is unwieldy on large screens.
            Button {
                showsCountryPicker = true
            } label: {
                StatCell(title: "Representing") {
                    HStack(spacing: 6) {
                        country
                        // Inside the value, so that the pair stays in the middle of the cell.
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(.plain)
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Profile.country)
        }
        .fixedSize(horizontal: false, vertical: true)
        .profileCard()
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
            HStack(spacing: 6) {
                Text(verbatim: selectedCountry.emoji)
                    .font(.title3)
                Text(verbatim: selectedCountry.localizedName)
                    .font(.system(.headline, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        } else {
            Text("Country")
                .font(.system(.headline, design: .serif))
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

/// A small heading in capitals over a value on one line, both in the middle of the cell, which
/// is half the card wide and is all of it to press.
private struct StatCell<Value: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let value: Value

    var body: some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            value
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
