//
//  GameLinkSheetView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 12/5/24.
//

import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct GameLinkSheet: View {
    @Binding var isPresented: Bool
    @Binding var navigateToGameView: Bool
    @Binding var gameLink: String
    @Environment(\.colorScheme) var colorScheme
    var screenHeight: CGFloat

    var body: some View {
        VStack {
            Text("Share this Game ID with your opponent:")
                .font(.title2)
                //.padding()

            if gameLink.isEmpty {
                // Show a loading indicator while gameLink is empty
                ProgressView()
                    .padding()
            } else {
                Text(gameLink)
                    .font(.system(size: 30, weight: .semibold, design: .monospaced))
                    .foregroundColor(colorScheme == .dark ? .white : .black)
                    .tracking(3) //spacing in btween letters for better visibility
                    .padding()

                Button(action: {
                    #if canImport(UIKit)
                    UIPasteboard.general.string = gameLink
                    #elseif os(macOS)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(gameLink, forType: .string)
                    #endif
                }) {
                    Text("Copy to Clipboard")
                        .font(.system(size: 18, weight: .medium, design: .serif))
                        .underline()
                }
                .underline(true)
                .crossPlatformHoverEffect()
                .padding(.bottom, 24)
            }

            Button(action: {
                isPresented = false
                navigateToGameView = true
            }) {
                Text("Start Game →")
                    .font(.system(size: 34, weight: .semibold, design: .serif))
                    .padding()
                    .frame(minWidth: 240, maxHeight: 60)
                    .background(Color.accentColor)
                    .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : .white)
                    .clipShape(HexagonEdgeRectangleShape())
            }
            .crossPlatformHoverEffect()
            .padding()
        }
        .padding()
        //.presentationDetents([.medium]) //i dont think this ALWAYS triggers, but it really should
        //.presentationDragIndicator(.visible)
    }
}
