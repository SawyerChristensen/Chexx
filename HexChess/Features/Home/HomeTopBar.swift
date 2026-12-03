import HexChessUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The row across the top of each tab: what the tab puts on the left, then anything it adds on the
/// right, then the settings button, which every tab has.
struct HomeTopBar<Leading: View, Trailing: View>: View {
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 16) {
            leading
            Spacer(minLength: 0)
            trailing
            SettingsButton()
        }
        .font(.system(size: 32))
        .foregroundStyle(Color.accentColor)
        .frame(height: 44)
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }
}

/// The name of the tab or page at the left of the top bar, the same size on every tab.
struct TopBarTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.system(size: 26, weight: .semibold, design: .serif))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// A plain icon button for the top bar.
struct TopBarIcon: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }
}

/// The gear, which opens the settings over whatever is showing.
private struct SettingsButton: View {
    var body: some View {
        Button(action: showSettings) {
            TopBarIcon(systemName: "gearshape.fill")
        }
        .crossPlatformHoverEffect()
        .accessibilityLabel("Settings")
        .accessibilityIdentifier(A11y.Menu.settings)
    }

    private func showSettings() {
        #if canImport(UIKit)
        if let rootViewController = UIApplication.shared.activeRootViewController {
            let settingsViewController = UIHostingController(rootView: SettingsWindow())
            settingsViewController.modalPresentationStyle = .overCurrentContext
            settingsViewController.view.backgroundColor = .clear // Transparent background
            rootViewController.present(settingsViewController, animated: true, completion: nil)
        }
        #elseif os(macOS)
        if let hostViewController = NSApplication.shared.activeWindow?.contentViewController {
            // Built empty, then given a root view that can dismiss it: the closure needs the
            // controller, which does not exist yet on the first line. Without this, SettingsWindow's
            // Close button has no way to dismiss an AppKit-presented sheet — `presentationMode` does
            // not cross the NSHostingController boundary.
            let settingsViewController = NSHostingController(rootView: SettingsWindow())
            settingsViewController.rootView = SettingsWindow(
                dismissAction: { [weak settingsViewController] in
                    settingsViewController?.dismiss(nil)
                }
            )
            hostViewController.presentAsSheet(settingsViewController)
        }
        #endif
    }
}
