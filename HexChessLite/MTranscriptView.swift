//
//  MTranscriptView.swift
//  HexChessLite
//
//  The live-layout bubble shown in the Messages transcript. Unlike the template layout, it is
//  rendered by this extension, so the caption can be worded for whoever is looking at it.
//

import SwiftUI
import UIKit

/// What a transcript bubble is showing, from the viewer's point of view.
enum MessagesTranscriptState: Equatable {
    case invite(isFromMe: Bool)
    case turn(nextColor: PlayerColor, isMyTurn: Bool)
    case gameOver(winnerColor: PlayerColor, iWon: Bool)

    /// The template-layout asset that best shows this state.
    var imageName: String {
        switch self {
        case .invite: return "iMessageGameInvite"
        case .turn(let nextColor, _): return nextColor == .white ? "whiteToMove" : "blackToMove"
        case .gameOver(let winnerColor, _): return winnerColor == .white ? "whiteWon" : "blackWon"
        }
    }

    var caption: String {
        switch self {
        case .invite:
            return NSLocalizedString("Let's Play Hex Chess!", comment: "iMessage layout text")
        case .turn(_, let isMyTurn):
            return isMyTurn
                ? NSLocalizedString("Your turn in Hex Chess!", comment: "iMessage transcript caption shown to the player whose move it is")
                : NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage")
        case .gameOver(_, let iWon):
            return iWon
                ? NSLocalizedString("I won in Hex Chess!", comment: "iMessage caption")
                : NSLocalizedString("You won in Hex Chess!", comment: "iMessage transcript caption shown to the player who lost")
        }
    }
}

struct MessagesTranscriptView: View {
    let state: MessagesTranscriptState
    var onHeightChange: ((CGFloat) -> Void)? = nil
    var onTap: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 8) {
            Image(state.imageName)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 150)
            Text(state.caption)
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 12)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(GeometryReader { geometry in
            Color.clear
                .onAppear { onHeightChange?(geometry.size.height) }
                .onChange(of: geometry.size.height) { _, newHeight in onHeightChange?(newHeight) }
        })
        .background(Color(UIColor(hex: "#262626")))
        .contentShape(Rectangle())
        .onTapGesture { onTap?() }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(Text(state.caption))
    }
}
