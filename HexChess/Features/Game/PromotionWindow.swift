//
//  PromotionView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 8/8/24.
//

import SwiftUI
import HexChessKit
import HexChessUI

struct PromotionWindow: View {
    var completion: (PieceType) -> Void
    @Environment(\.presentationMode) var presentationMode // to dismiss the view
    let promotionOptions = PieceType.promotionChoices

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
        VStack {
            
            WaveText(text: NSLocalizedString("Pawn Promotion!", comment: ""), fontSize: 40)
                .padding(8)
            
            Text("Choose a piece to promote to:")
                .font(.system(size: 18, weight: .light, design: .serif))
                //.padding()
            
            VStack {
                ForEach(promotionOptions, id: \.self) { option in
                    Button(action: {
                        self.completion(option)
                        self.presentationMode.wrappedValue.dismiss()
                    }) {
                        Text(PieceNames.localized(option))
                            .font(.system(size: 27, weight: .semibold, design: .serif))
                            .padding()
                            .frame(minWidth: 160, maxHeight: 40)
                            .background(Color(red: 232/255, green: 171/255, blue: 111/255)) //the accent color in rgb because imessage doesnt want to recognize the accent color in assets (only here though?)
                            .foregroundColor(Color.primary)
                            .clipShape(HexagonEdgeRectangleShape())
                    }
                    .crossPlatformHoverEffect()
                    .padding(5)
                }
            }
        }
        .padding()
        .background(Color.platformSystemBackground)
        .cornerRadius(15)
        .shadow(radius: 10)
    }
}
