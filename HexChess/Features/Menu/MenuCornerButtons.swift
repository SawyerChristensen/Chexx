import HexChessUI
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// The four icons across the top of the menu: the profile and the leaderboard on the left, the
/// settings and the rules on the right. Each opens its own page over the menu.
struct MenuCornerButtons: View {
    // Built by AppComposition and handed down; this view owns none of them.
    @EnvironmentObject private var account: Account
    @EnvironmentObject private var achievements: AchievementManager
    @EnvironmentObject private var gameCenter: GameCenterManager
    @Environment(OnlineLobby.self) private var lobby
    @Environment(\.colorScheme) private var colorScheme
    /// Opens the macOS rules window. Declared unconditionally — the action exists on both
    /// platforms — and only used under `#if os(macOS)`, where iOS keeps its sheet.
    @Environment(\.openWindow) private var openWindow

    @State private var isProfilePresented = false
    @State private var isLeaderboardPresented = false
    @State private var isTutorialPresented = false
    /// While signing in on the profile page, the keyboard takes the Close button's place.
    @State private var isKeyboardVisible = false

    var body: some View {
        HStack(alignment: .top) {
            VStack {
                Button {
                    isProfilePresented = true
                } label: {
                    menuIcon("person.crop.circle", side: .leading)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.profile)
                .crossPlatformFullScreenCover(isPresented: $isProfilePresented) { profilePage }

                Button {
                    isLeaderboardPresented = true
                } label: {
                    menuIcon("trophy", side: .leading)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.leaderboard)
                .crossPlatformFullScreenCover(isPresented: $isLeaderboardPresented) { leaderboardPage }
            }

            Spacer()

            VStack {
                Button(action: showSettings) {
                    menuIcon("gearshape.fill", side: .trailing)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.settings)

                Button(action: showRules) {
                    menuIcon("text.book.closed", side: .trailing)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Menu.tutorial)
                .sheet(isPresented: $isTutorialPresented) {
                    TutorialSheet()
                        .presentationDragIndicator(.visible)
                }
            }
        }
    }

    // MARK: - Pages

    private var profilePage: some View {
        VStack {
            Spacer()

            // Handed on explicitly: a full-screen cover is its own presentation.
            ProfileView()
                .environmentObject(account)
                .environmentObject(achievements)
                .environmentObject(gameCenter)

            Spacer()

            if !isKeyboardVisible {
                Button {
                    isProfilePresented = false
                } label: {
                    CloseButtonLabel()
                }
                .crossPlatformHoverEffect()
            }
        }
        .padding()
        .background(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
        .onAppear {
            #if canImport(UIKit)
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { _ in
                isKeyboardVisible = true
            }
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
                isKeyboardVisible = false
            }
            #endif
        }
        .onDisappear {
            #if canImport(UIKit)
            NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
            NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
            #endif
        }
    }

    private var leaderboardPage: some View {
        VStack {
            Spacer()

            LeaderboardView()
                .environment(lobby)

            Spacer()

            Button {
                isLeaderboardPresented = false
            } label: {
                CloseButtonLabel()
            }
            .crossPlatformHoverEffect()
        }
        .padding()
        .background(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
    }

    // MARK: - Settings and rules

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

    private func showRules() {
        #if os(macOS)
        // Its own window, not a sheet — see RulesWindow. The `.sheet` stays attached
        // unconditionally rather than behind an `#if`, because a conditional modifier changes the
        // view's type; it simply never fires here, since this never sets the flag.
        openWindow(id: RulesWindow.id)
        #else
        isTutorialPresented = true
        #endif
    }

    /// One of the four icons.
    ///
    /// A function rather than four inline chains of six modifiers each: inline, they pushed the
    /// menu's `body` past the Swift type-checker's limit ("unable to type-check this expression in
    /// reasonable time"). A function with an explicit `some View` return is checked on its own.
    ///
    /// The tint is explicit because `customLabelButtonStyle()` applies `.buttonStyle(.plain)` on
    /// macOS, and `.plain` draws its label with no tint at all — so these took the primary label
    /// colour there rather than the beige accent they have on iOS.
    private func menuIcon(_ systemName: String, side: Edge.Set) -> some View {
        Image(systemName: systemName)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .foregroundColor(.accentColor)
            .frame(width: 56, height: 56)
            .contentShape(Rectangle())
            .padding(.top, 28)
            .padding(side, 28)
    }
}
