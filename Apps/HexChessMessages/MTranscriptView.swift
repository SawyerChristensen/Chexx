//
//  MTranscriptView.swift
//  HexChessMessages
//
//  The live-layout bubble shown in the Messages transcript. Unlike the template layout, it is
//  rendered by this extension, so the caption can be worded for whoever is looking at it.
//

import Combine
import HexChessKit
import SwiftUI
import UIKit

/// What a transcript bubble is showing, from the viewer's point of view.
enum MessagesTranscriptState: Equatable {
    case invite(isFromMe: Bool)
    case turn(nextColor: PieceColor, isMyTurn: Bool)
    case gameOver(winnerColor: PieceColor, iWon: Bool)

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

    var isWaiting: Bool {
        if case .turn(_, let isMyTurn) = self { return !isMyTurn }
        return false
    }

    var isGameOver: Bool {
        if case .gameOver = self { return true }
        return false
    }
}

struct MessagesTranscriptView: View {
    let state: MessagesTranscriptState
    var onHeightChange: ((CGFloat) -> Void)? = nil
    var onTap: (() -> Void)? = nil

    @State private var dotCount = 0
    @State private var gameOverRevealed = false
    private let dotTimer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 8) {
            Image(state.imageName)
                .resizable()
                .scaledToFit()
                .frame(maxHeight: 150)
                .scaleEffect(state.isGameOver && !gameOverRevealed ? 0.85 : 1)
            captionView
                .font(.system(.title3, design: .serif).weight(.semibold))
                .foregroundStyle(state.isGameOver ? Color(UIColor(hex: "#FFD54A")) : .white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 12)
                .scaleEffect(state.isGameOver && !gameOverRevealed ? 0.9 : 1)
                .opacity(state.isGameOver && !gameOverRevealed ? 0 : 1)
        }
        .onReceive(dotTimer) { _ in
            if state.isWaiting { dotCount = (dotCount + 1) % 4 }
        }
        .onAppear {
            guard state.isGameOver else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { gameOverRevealed = true }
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

    /// While waiting, the dots cycle in place: the unused ones are still laid out (but clear) so the
    /// centred text doesn't shift sideways as they appear, mirroring the in-game waiting badge.
    private var captionView: Text {
        guard state.isWaiting else { return Text(state.caption) }
        return Text(state.caption)
            + Text(String(repeating: ".", count: dotCount))
            + Text(String(repeating: ".", count: 3 - dotCount)).foregroundStyle(.clear)
    }
}
