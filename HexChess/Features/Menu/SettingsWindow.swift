//
//  SettingsView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 7/15/24.
//

import SwiftUI
import HexChessKit
import HexChessUI
import UserNotifications

struct SettingsWindow: View {
    @Environment(\.colorScheme) var colorScheme // Detecting the current color scheme
    @AppStorage(SettingsKey.highlightEnabled.name) private var highlightEnabled = true
    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @AppStorage(SettingsKey.soundEffectsEnabled.name) private var soundEffectsEnabled = true
    @AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false
    @AppStorage(SettingsKey.playerTurnNotifEnabled.name) private var playerTurnNotifEnabled = false
    @AppStorage(SettingsKey.hasEnteredOnlineGame.name) private var hasEnteredOnlineGame = false

    @Environment(\.presentationMode) var presentationMode // to dismiss the view

    /// How to dismiss, when the environment cannot do it.
    ///
    /// On native macOS this view is presented by AppKit — `NSHostingController` handed to
    /// `presentAsSheet` — and SwiftUI's `presentationMode` does not reach across that boundary,
    /// so `Close` did nothing at all. The Mac call site passes a closure that dismisses the
    /// hosting controller itself. iOS presents through `UIHostingController`, where the
    /// environment's dismissal does work, and passes nothing.
    var dismissAction: (() -> Void)? = nil

    private func close() {
        if let dismissAction {
            dismissAction()
        } else {
            presentationMode.wrappedValue.dismiss()
        }
    }

    var body: some View {
        // macOS draws a system bezel behind every button unless a style says otherwise.
        // `customLabelButtonStyle()` suppresses it, but it is applied once at the app root, to
        // MainMenuView — and this view is presented in its own hosting controller, a fresh
        // SwiftUI hierarchy that inherits nothing from there. Hence grey rectangles behind
        // every button except the main menu's. Applying it here means the style travels with
        // the view however it happens to be presented.
        content.customLabelButtonStyle()
    }

    private var content: some View {
        ZStack {
            // Tap-outside-to-dismiss, for the iOS presentation, which covers the whole screen
            // over the menu. Deliberately not on macOS: a sheet there has its own backdrop and
            // cannot be dismissed by clicking past it, and this layer is infinitely flexible —
            // inside a sheet sized to fit its content it stretched the ZStack and truncated the
            // settings.
            #if !os(macOS)
            Color.white.opacity(0.0001) //annoyingly, I can't seem to get this to be 100% clear or else it breaks
                .edgesIgnoringSafeArea(.all)
                .onTapGesture { close() }
            #endif

            VStack {
                //WaveText(text: "Settings", fontSize: 39)
                Text("Settings")
                    .font(.system(size: 39, weight: .semibold, design: .serif))
                    .padding()
                    .accessibilityIdentifier(A11y.Sheet.settings)

                Toggle("Show Legal Moves", isOn: $highlightEnabled) //note: toggle does not scale with font
                    .accessibilityIdentifier(A11y.Settings.highlightToggle)
                    .frame(maxWidth: 355)
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                    //.padding(.bottom, 2)

                Toggle("Background Music", isOn: $backgroundMusicEnabled)
                    .accessibilityIdentifier(A11y.Settings.backgroundMusicToggle)
                    .frame(maxWidth: 355)
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                    //.padding(.bottom, 2)

                Toggle("Sound Effects", isOn: $soundEffectsEnabled)
                    .accessibilityIdentifier(A11y.Settings.soundEffectsToggle)
                    .frame(maxWidth: 355)
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .foregroundColor(colorScheme == .dark ? .white : .black)

                Toggle("Low Motion", isOn: $lowMotionEnabled)
                    .frame(maxWidth: 355)
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .foregroundColor(colorScheme == .dark ? .white : .black)

                Toggle("Player Turn Notification", isOn: $playerTurnNotifEnabled)
                    .frame(maxWidth: 355)
                    .font(.system(size: 24, weight: .medium, design: .serif))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                    .disabled(!hasEnteredOnlineGame)
                    .onChange(of: playerTurnNotifEnabled) { _, newValue in
                        guard newValue else { return }
                        NotificationManager.requestAuthorization { granted in
                            if !granted {
                                playerTurnNotifEnabled = false
                            }
                        }
                    }
                if !hasEnteredOnlineGame {
                    Text("Available after your first online game")
                        .font(.system(size: 18, weight: .regular, design: .serif))
                        .foregroundColor(.secondary)
                }
                Button(action: { close() }) {
                    Text("Close")
                        .font(.system(size: 32, weight: .semibold, design: .serif))
                        .padding()
                        .frame(minWidth: 189, maxHeight: 47)
                        .background(Color.accentColor)
                        .foregroundColor(colorScheme == .dark ? Color.black : Color.white)
                        .clipShape(HexagonEdgeRectangleShape())
                }
                .crossPlatformHoverEffect()
                .padding(.top, 20)
            }
            .padding()
            .background(Color.platformSystemBackground)
            .cornerRadius(15)
            .shadow(radius: colorScheme == .dark ? 20 : 100)
            //.scaleEffect(1.2)
        }
        .onAppear {
            guard playerTurnNotifEnabled else { return }
            NotificationManager.authorizationStatus { status in
                if status == .denied {
                    playerTurnNotifEnabled = false
                }
            }
        }
    }
}
/*
struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        SettingsView()
    }
}*/

