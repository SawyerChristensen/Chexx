import SwiftUI

// Searchable list of countries, shown as a sheet from the Profile screen.
struct CountryPickerSheet: View {
    let countries: [Country]
    @Binding var selection: Country?
    @Environment(\.dismiss) private var dismiss
    @State private var searchText = ""

    /// "None" above the list, until the player searches it.
    private var filteredCountries: [Country] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [.noFlag] + countries }
        return countries.filter { $0.localizedName.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            List(filteredCountries, id: \.self) { country in
                Button {
                    selection = country
                    dismiss()
                } label: {
                    HStack {
                        name(of: country)
                            .foregroundStyle(.primary)
                        Spacer()
                        if country == selection {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                }
            }
            .searchable(text: $searchText)
            .navigationTitle("Country")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
    }

    private func name(of country: Country) -> Text {
        country == .noFlag ? Text("None") : Text("\(country.emoji) \(country.localizedName)")
    }
}
