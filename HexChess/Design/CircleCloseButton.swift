//
//  CircleCloseButton.swift
//  HexChess
//

import HexChessUI
import SwiftUI

/// A round close button where no bar draws one: a pop-up's, or the Mac leaderboard's. The system's
/// own close button in its Liquid Glass style; on the Mac the cross drawn in the accent on clear
/// glass, as an iPhone's bar draws it, since the Mac's glass style filled the circle with the
/// tint, the theme's accent, under a white cross, in dark mode too (Sawyer, December 2026).
/// Before iOS 26 and macOS 26, which have no glass, a grey cross on a grey circle.
struct CircleCloseButton: View {
    let action: () -> Void

    @Environment(\.appTheme) private var theme

    var body: some View {
        if #available(iOS 26, macOS 26, *) {
            #if os(macOS)
            Button(action: action) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.accent)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            #else
            Button(role: .close, action: action)
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
            #endif
        } else {
            Button(action: action) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    // Named as a colour: `.secondary` alone would be a faded shade of the accent
                    // where the button is opened from the top bar.
                    .foregroundStyle(Color.secondary)
                    .frame(width: 30, height: 30)
                    .background(Color(.tertiarySystemFill), in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }
}
