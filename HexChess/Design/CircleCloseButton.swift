//
//  CircleCloseButton.swift
//  HexChess
//

import SwiftUI

/// A round close button where no bar draws one: a pop-up's, or the Mac leaderboard's. The system's
/// own close button in its Liquid Glass style; before iOS 26 and macOS 26, which have neither, a
/// grey cross on a grey circle.
struct CircleCloseButton: View {
    let action: () -> Void

    var body: some View {
        if #available(iOS 26, macOS 26, *) {
            Button(role: .close, action: action)
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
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
