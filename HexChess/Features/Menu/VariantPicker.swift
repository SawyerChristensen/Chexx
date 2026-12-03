import HexChessCore
import HexChessUI
import SwiftUI

/// Which game a new one is, in the single-player and Pass & Play menus: Gliński's or another
/// variant. Remembered between games; Gliński's until chosen. Lists `Variant.all`, so a new
/// variant appears here by itself, and nothing shows while there is only one.
///
/// It has no heading, unlike the side and level pickers under it: the names say what it is, and the
/// single-player menu has no room for another line under a full-size logo on an iPhone 17e or in the
/// smallest Mac window (`MenuNavigationUITests.testTheTallestSubmenuFitsUnderTheLogo`). VoiceOver
/// reads it as "Variant".
struct VariantPicker: View {
    @AppStorage(SettingsKey.variant.name) private var variant = Variant.glinski.id.rawValue

    var body: some View {
        if Variant.all.count > 1 {
            Picker("Variant", selection: $variant) {
                ForEach(Variant.all) { Text($0.localizedName).tag($0.id.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 273)
            .accessibilityIdentifier(A11y.Menu.variantPicker)
        }
    }

    /// The variant a new game is played in: the one last chosen here, or Gliński's.
    static func chosen(in defaults: UserDefaults) -> Variant {
        defaults.string(for: .variant).flatMap { Variant.withID(Variant.ID(rawValue: $0)) } ?? .glinski
    }
}
