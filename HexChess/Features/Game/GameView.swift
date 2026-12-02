//
//  GameView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 8/8/24.
//

import SwiftUI
import HexChessKit
import HexChessUI
import SpriteKit

struct GameView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var redStatusText: String = ""
    @State private var whiteStatusText: String = ""
    @State private var whiteStatusTextMini: String = ""
    @State private var whiteStatusTextMiniDisplay: String = ""
    @State private var waitingForOpponentTimer: Timer?
    @State var isVsCPU: Bool = false
    @State var isPassAndPlay: Bool = false
    @State var isOnlineMultiplayer: Bool = false
    @State private var moveHistory: [String] = []
    @State private var scene: SKScene?
    @State private var preferredFramesPerSecond: Int = 10
    @AppStorage(SettingsKey.hasEnteredOnlineGame.name) private var hasEnteredOnlineGame = false

    /// The audit's sixth finding: `body` read `MultiplayerManager.shared.opponentName` and friends
    /// directly, with nothing observing that singleton. Reading a `@Published` property without an
    /// `@ObservedObject` establishes no dependency, so the opponent's name, flag and photo
    /// redrew only as a side effect of some unrelated `@State` change happening to invalidate the
    /// view. Observing it means they appear when they arrive.
    @ObservedObject private var multiplayer = MultiplayerManager.shared
    var startNewGame: Bool = false
    var cpuColor: PieceColor? = nil //the CPU's side for a new single-player game; a resumed save keeps its own
    //@State var variant: String

    var body: some View {
        GeometryReader { geometry in

            ZStack { //background color
                Color(SKColor(hex: "#262626")).edgesIgnoringSafeArea(.all)
                
                if let scene = scene { //the actual board
                    AdaptiveSpriteView(scene: scene, preferredFramesPerSecond: preferredFramesPerSecond)
                        .ignoresSafeArea()
                        // Marks the board's presence for the UI tests. Individual hexagons are
                        // SKNodes and are not reachable from XCUITest, so tile-level interaction
                        // is covered by the unit tests against GameScene instead.
                        .accessibilityIdentifier(A11y.Game.board)
                }
            }
            .onAppear {
                if isOnlineMultiplayer && !hasEnteredOnlineGame {
                    hasEnteredOnlineGame = true
                }
                if scene == nil {
                    if isVsCPU && startNewGame == true {
                        deleteGameFile(filename: "currentSinglePlayer")
                    }
                    if isPassAndPlay && startNewGame == true {
                        deleteGameFile(filename: "currentPassAndPlay")
                    }
                    scene = createScene(size: geometry.size)
                }
            }
            .onChange(of: geometry.size) { _, newSize in
                scene?.size = newSize
                if geometry.size.height > geometry.size.width {
                    scene?.scaleMode = .aspectFill
                } else {
                    scene?.scaleMode = .resizeFill
                }
            }
            .onChange(of: whiteStatusTextMini) { _, newValue in
                updateWaitingForOpponentAnimation(for: newValue)
            }
            
            //move history in landscape, in the empty column to the right of the board
            if geometry.size.width >= geometry.size.height && !moveHistory.isEmpty {
                let columnWidth = geometry.size.width / 2 - 8.5 * 0.045 * geometry.size.height - 24 // mirrors GameScene's hexagonSize; the board is 17 hexagon radii wide
                if columnWidth >= 90 {
                    HStack {
                        Spacer(minLength: 0)
                        MoveHistoryStrip(moves: moveHistory, axis: .vertical)
                            .frame(width: min(columnWidth, 160), height: geometry.size.height * 0.8)
                            .padding(.trailing, 12)
                    }
                    .frame(maxHeight: .infinity, alignment: .center)
                }
            }

            //game text in portrait mode
            if geometry.size.height > geometry.size.width {
                
                //move history, in the gap between the status text and the top of the board
                if !moveHistory.isEmpty {
                    let boardHalfHeight = 11 * 3.0.squareRoot() * 0.045 * geometry.size.width / 2 // mirrors GameScene's hexagonSize
                    VStack {
                        Spacer(minLength: 0)
                        MoveHistoryStrip(moves: moveHistory)
                    }
                    .frame(height: max(0, geometry.size.height / 2 - boardHalfHeight - 8))
                    .frame(maxHeight: .infinity, alignment: .top)
                }

                if !isOnlineMultiplayer {
                    ZStack {
                        if !redStatusText.isEmpty {
                            Text(redStatusText)
                                .font(.system(.largeTitle, design: .serif).weight(.semibold))
                                .foregroundColor(.red)
                                .shadow(color: .red, radius: 5, x: 0, y: 0)
                        } else {
                            Text(whiteStatusText)
                                .font(.system(.title3, design: .serif).weight(.semibold))
                                .foregroundColor(.white)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .padding(.bottom, geometry.size.height * 0.95)
                    
                } else {
                    VStack(spacing: 10) {
                        
                        //opponent info
                        if multiplayer.opponentName != "" {
                            HStack(spacing: 10) {
                                Text("Opponent:")
                                    .font(.system(.title2, design: .serif))
                                    .foregroundColor(.white)
                                //.padding()
                                
                                // Opponent's Profile Image (falls back to their Game Center
                                // photo, if they have one, when they have no Google photo).
                                // Hidden for random-matchmaking opponents (strangers) for privacy,
                                // shown normally for opponents joined via a shared game code.
                                if multiplayer.opponentIsRandomMatch {
                                    Image(systemName: "person.crop.circle.fill")
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 40, height: 40)
                                        .clipShape(Circle())
                                        .foregroundColor(.gray)
                                } else if let url = multiplayer.opponentProfileImageURL {
                                    CachedAsyncImage(url: url) { image in
                                        image.resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: 40, height: 40)
                                            .clipShape(Circle())
                                    } placeholder: {
                                        Circle()
                                            .fill(Color.gray)
                                            .frame(width: 40, height: 40)
                                    }
                                } else if let gcImage = multiplayer.opponentGameCenterImage {
                                    Image(platformImage: gcImage)
                                        .resizable()
                                        .aspectRatio(contentMode: .fill)
                                        .frame(width: 40, height: 40)
                                        .clipShape(Circle())
                                }
                                
                                // Opponent's Name
                                Text(multiplayer.opponentCountry.isEmpty
                                     ? multiplayer.opponentName
                                     : "\(Country.flagEmoji(forCode: multiplayer.opponentCountry)) \(multiplayer.opponentName)")
                                    .font(.system(.title2, design: .serif).weight(.semibold))
                                    .foregroundColor(.white)
                            }
                        }
                        
                        if !redStatusText.isEmpty {
                            Text(redStatusText)
                                .font(.system(.title, design: .serif).weight(.semibold))
                                .foregroundColor(.red)
                                .shadow(color: .red, radius: 5, x: 0, y: 0)
                        } else {
                            //whose turn is it, anyway?
                            Text(whiteStatusTextMiniDisplay)
                                .font(.system(.title2, design: .serif))
                                .foregroundColor(.white)
                                //.shadow(color: .white, radius: 5, x: 0, y: 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .padding(.bottom, geometry.size.height)
                }
            }
        }
        .navigationBarBackButtonHidden(true) //this
        .toolbar { //and this is to disable the ability to swipe out of the view, only allowing (by recreating) the back button to exit view
            ToolbarItem(placement: .platformLeading) {
                Button(action: { dismiss() }) {
                    Image(systemName: "chevron.backward")
                        .foregroundColor(.white)
                }
                .crossPlatformHoverEffect()
                .accessibilityIdentifier(A11y.Game.back)
            }
        }
        .onDisappear {
            waitingForOpponentTimer?.invalidate()
            waitingForOpponentTimer = nil
            if isOnlineMultiplayer {
                MultiplayerManager.shared.deleteGameIfStillWaitingForOpponent()
            }
        }
    }

    private func updateWaitingForOpponentAnimation(for text: String) {
        let waitingBaseText = NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage")
        if text == waitingBaseText {
            startWaitingForOpponentAnimation(baseText: waitingBaseText)
        } else {
            waitingForOpponentTimer?.invalidate()
            waitingForOpponentTimer = nil
            whiteStatusTextMiniDisplay = text
        }
    }

    private func startWaitingForOpponentAnimation(baseText: String) {
        var dotCount = 0
        waitingForOpponentTimer?.invalidate() // stop any previous timer, just in case
        waitingForOpponentTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            whiteStatusTextMiniDisplay = baseText + String(repeating: ".", count: dotCount)
            dotCount = (dotCount + 1) % 4
        }
    }

    private func createScene(size: CGSize) -> SKScene {
        let newScene = GameScene(size: size, isVsCPU: isVsCPU, isPassAndPlay: isPassAndPlay, isOnlineMultiplayer: isOnlineMultiplayer, newGameCPUColor: cpuColor)
        newScene.scaleMode = .aspectFill
        //scene.variant = variant
        newScene.redStatusTextUpdater = { text in
            self.redStatusText = text // Update the red status text from the GameScene
        }
        newScene.whiteStatusTextUpdater = { text in
            self.whiteStatusText = text // Update the white status text from the GameScene
        }
        newScene.whiteStatusTextMiniUpdater = { text in
            self.whiteStatusTextMini = text // Update the mini white status text from the GameScene
        }
        newScene.moveHistoryUpdater = { moves in
            self.moveHistory = moves
        }
        newScene.animationActivityUpdater = { activeCount in
            self.preferredFramesPerSecond = activeCount > 0 ? 120 : 10
        }

        return newScene
    }
}
