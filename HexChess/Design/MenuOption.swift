import SwiftUI

/// One choice in a submenu: a small caption over its control, as wide as the menu's buttons.
struct MenuOption<Control: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let control: Control

    init(_ title: LocalizedStringKey, @ViewBuilder control: () -> Control) {
        self.title = title
        self.control = control()
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 15, weight: .medium, design: .serif))
                .foregroundStyle(.secondary)
            control
                .frame(width: MenuButtonLabel.width)
        }
    }
}
