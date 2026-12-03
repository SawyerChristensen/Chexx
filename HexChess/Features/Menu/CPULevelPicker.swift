import HexChessEngine
import HexChessUI
import SwiftUI

/// How hard the CPU plays, under the side picker in the single-player menu. Remembered between
/// games; Medium until chosen.
struct CPULevelPicker: View {
    @AppStorage(SettingsKey.cpuLevel.name) private var level = CPULevel.medium.id

    var body: some View {
        MenuOption("Level") {
            MenuPicker(selection: $level, options: CPULevel.all.map(\.id)) { id in
                Text(Self.name(of: CPULevel.all.first { $0.id == id } ?? .medium))
            }
            .accessibilityIdentifier(A11y.Menu.levelPicker)
        }
    }

    static func name(of level: CPULevel) -> LocalizedStringKey {
        switch level {
        case .easy: "Easy"
        case .hard: "Hard"
        case .extraHard: "Extra Hard"
        default: "Medium"
        }
    }
}
