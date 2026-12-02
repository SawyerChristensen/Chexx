import HexChessEngine
import HexChessUI
import SwiftUI
import enum HexChessKit.SettingsKey

/// How hard the CPU plays, under the side picker in the single-player menu. Remembered between
/// games; Medium until chosen.
struct CPULevelPicker: View {
    @AppStorage(SettingsKey.cpuLevel.name) private var level = CPULevel.medium.id
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 6) {
            Text("Level")
                .font(.system(size: 20, weight: .medium, design: .serif))
                .foregroundColor(colorScheme == .dark ? .white : .black)
            Picker("Level", selection: $level) {
                ForEach(CPULevel.all) { Text(Self.name(of: $0)).tag($0.id) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 320)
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
