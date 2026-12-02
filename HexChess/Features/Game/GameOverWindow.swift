//
//  GameOverView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 1/16/25.
//

import SwiftUI
import HexChessUI
import enum HexChessKit.SettingsKey

struct GameOverWindow: View {
    var winner: String
    var method: String
    /// Draws have no winner; `winner` is ignored when this is true.
    var isDraw: Bool = false
    var isOnlineMultiplayer: Bool
    var eloText: String
    var completion: (String) -> Void //why do we need this?
    /// Closes the window. Nil when it is presented on its own, as the 1.x board presents it, and
    /// closes itself.
    var onClose: (() -> Void)? = nil
    
    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.presentationMode) var presentationMode
    
    private var resultText: String {
        Self.resultText(winner: winner, method: method, isDraw: isDraw)
    }

    /// For example "White wins by Checkmate!".
    ///
    /// A draw has no winner, so the usual "{colour} wins by {method}" line doesn't apply and a
    /// separate string is needed rather than passing an empty winner.
    static func resultText(winner: String, method: String, isDraw: Bool) -> String {
        if isDraw {
            return String(
                format: NSLocalizedString("Draw by %@!", comment: "Game over message: Draw by {Method}!"),
                NSLocalizedString(method, comment: "Drawing method (Fifty-Move Rule, Threefold Repetition)")
            )
        }
        return String(
            format: NSLocalizedString("%@ wins by %@!", comment: "Game over message: {Winner Color} wins by {Method}!"),
            NSLocalizedString(winner, comment: "Winner color (white/black)"), //white/black show up as "stale" due to not being directly refereneced, but conditionally referenced here. it is safe to ignore them being "stale" in the localizable file. same with Checkmate/Stalemate:
            NSLocalizedString(method, comment: "Winning method (Checkmate, etc.)")
        )
    }

    // WaveText animates per character and derives its amplitude and natural width from a concrete
    // point size, so it needs a number rather than a text style. It scales itself down to fit, so a
    // long translation is already handled. 34 matches .largeTitle, keeping it in step with the rest.
    private let gameOverTitleFontSize: CGFloat = 34

    // Both buttons previously took different hand-derived minimum widths (screenHeight / 3.66 and
    // / 4.5 — about 230 and 187 points on a typical phone), which made them mismatched for no
    // apparent reason. One shared width keeps the stack tidy at any text length.
    private let gameOverButtonMinWidth: CGFloat = 200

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
            Color.black.opacity(0.0001) //annoyingly cant get this to be completely clear
                .edgesIgnoringSafeArea(.all)
                .onTapGesture(perform: close)
                
            //the visible card
            VStack() {
                    
                WaveText(text: NSLocalizedString("Game Over!", comment: ""), fontSize: gameOverTitleFontSize)
                    .padding(.bottom, 5)
                    
                Text(resultText)
                    .font(.system(.title2, design: .serif).weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 5)
                    
                if isOnlineMultiplayer { //show elo adjustment
                    if !eloText.isEmpty { //this check probably isnt necessary
                        Text(eloText)
                            .font(.system(.title2, design: .serif).weight(.medium))
                            .multilineTextAlignment(.center)
                            .padding(5)
                    }
                }
                    
                Button(action: {
                    completion("viewBoard")
                    close()
                }) {
                    Text("View Board")
                        .font(.system(.title, design: .serif).weight(.semibold))
                        .padding()
                        .frame(minWidth: gameOverButtonMinWidth)
                        .background(Color.accentColor)
                        .foregroundColor(colorScheme == .dark ? Color.black : Color.white)
                        .clipShape(HexagonEdgeRectangleShape())
                }
                .crossPlatformHoverEffect()
                .padding(5)
                .accessibilityIdentifier(A11y.GameOver.viewBoard)

                if !isOnlineMultiplayer {
                    Button(action: {
                        completion("rematch")
                        close()
                    }) {
                        Text("Rematch")
                            .font(.system(.title, design: .serif).weight(.semibold))
                            .padding()
                            .frame(minWidth: gameOverButtonMinWidth)
                            .background(Color.accentColor)
                            .foregroundColor(colorScheme == .dark ? Color.black : Color.white)
                            .clipShape(HexagonEdgeRectangleShape())
                    }
                    .crossPlatformHoverEffect()
                    .padding(5)
                    .accessibilityIdentifier(A11y.GameOver.rematch)
                }
            }
            .padding()
            .background(Color.platformSystemBackground)
            .cornerRadius(15)
            .shadow(radius: 10)
            .padding(.horizontal, 40)
        }
    }

    private func close() {
        if let onClose { onClose() } else { presentationMode.wrappedValue.dismiss() }
    }
}
