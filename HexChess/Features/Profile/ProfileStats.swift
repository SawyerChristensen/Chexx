import HexChessUI
import SwiftUI

/// The player's rating and the country they represent, in one slim card: two cells either side of a
/// hairline, each a small heading over a single line, and under them the switch between their
/// achievements and their past games (`ProfileListSwitch`). The country's cell opens the list of
/// countries. A tap on the rating's opens the leaderboard, as the main menu's trophy does: an extra,
/// not a button (Sawyer, December 2026), so nothing marks it as one or says so, not to VoiceOver or
/// Voice Control either.
struct ProfileStats: View {
    @Binding var list: ProfileList

    @EnvironmentObject private var account: Account
    @Environment(OnlineLobby.self) private var lobby

    @State private var showsLeaderboard = false
    @State private var showsCountryPicker = false

    var body: some View {
        VStack(spacing: 0) {
            ratingAndCountry
            Divider()
                .padding(.horizontal, 16)
            ProfileListSwitch(list: $list)
        }
        .profileCard()
        .crossPlatformFullScreenCover(isPresented: $showsLeaderboard) {
            // Handed on explicitly: a full-screen cover is its own presentation.
            LeaderboardView()
                .environment(lobby)
        }
        .sheet(isPresented: $showsCountryPicker) {
            CountryPickerSheet(countries: Country.offered(), selection: selection)
        }
    }

    private var ratingAndCountry: some View {
        HStack(spacing: 0) {
            // account.elo is kept fresh without a server round trip on every appearance: Account
            // syncs it once per launch, and an online game updates it the moment it ends.
            StatCell(title: "Elo Rating") {
                Text(verbatim: "\(account.elo)")
                    .font(.phone(.title3, design: .serif, weight: .bold))
                    .monospacedDigit()
            }
            .onTapGesture { showsLeaderboard = true }
            .accessibilityRespondsToUserInteraction(false)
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
                        StatChevron()
                    }
                }
            }
            .buttonStyle(.plain)
            .crossPlatformHoverEffect()
            .accessibilityIdentifier(A11y.Profile.country)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The account's flag, which may arrive while the page is up: the server's, or the device's
    /// for a player who has chosen none. One hidden here (`HiddenFlags`) shows as none.
    private var selection: Binding<Country?> {
        Binding(
            get: {
                let code = account.country
                return code == Country.noFlag.code || HiddenFlags.here.hides(code) ? .noFlag : Country.withCode(code)
            },
            set: { if let code = $0?.code { account.setCountry(code) } })
    }

    @ViewBuilder
    private var country: some View {
        if selection.wrappedValue == .noFlag {
            Text("None")
                .font(.phone(.headline, design: .serif))
        } else if let selectedCountry = selection.wrappedValue {
            HStack(spacing: 6) {
                Text(verbatim: selectedCountry.emoji)
                    .font(.phone(.title3))
                    // The name beside it, twice.
                    .accessibilityHidden(true)
                Text(verbatim: selectedCountry.localizedName)
                    .font(.phone(.headline, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        } else {
            Text("Country")
                .font(.phone(.headline, design: .serif))
                .foregroundStyle(.secondary)
        }
    }
}

/// What the profile has under it, or beside it: the player's achievements, or their past games.
enum ProfileList {
    case achievements, games

    var other: ProfileList { self == .achievements ? .games : .achievements }
}

/// Turns the achievements into the player's past games and back: "Game History" while the
/// achievements are there and "Achievements" while the games are, on every device (Sawyer,
/// December 2026). Across the foot of the rating's card, and on a guest's profile a card of its own.
/// The words and the arrow alone, with no count of the games.
struct ProfileListSwitch: View {
    @Binding var list: ProfileList

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.3)) { list = list.other }
        } label: {
            HStack(spacing: 6) {
                Text(list == .achievements ? "Game History" : "Achievements")
                    .font(.phone(.headline, design: .serif))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .contentTransition(.opacity)
                StatChevron()
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .crossPlatformHoverEffect()
        .accessibilityIdentifier(A11y.Profile.listSwitch)
    }
}

/// Beside the value of a cell that opens something: inside the value, so that the pair stays in the
/// middle of the cell.
private struct StatChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.phone(.caption2, weight: .bold))
            .foregroundStyle(.tertiary)
            .accessibilityHidden(true)
    }
}

/// A small heading in capitals over a value on one line, both in the middle of the cell, which
/// is half the card wide and is all of it to press. The card on Random Match's sheet has them too.
struct StatCell<Value: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let value: Value

    var body: some View {
        VStack(spacing: 3) {
            Text(title)
                .font(.phone(.caption2, weight: .semibold))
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
