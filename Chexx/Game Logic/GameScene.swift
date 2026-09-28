//
//  GameScene.swift
//  Chexx
//
//  Created by Sawyer Christensen on 6/24/24.
//

import SpriteKit
#if canImport(UIKit)
import UIKit //this and extension SKColor could maybe be put in another file later. All this is is changing the tile color to a SKColor instance to be compatible with the HexagonNode class
#elseif os(macOS)
import AppKit
#endif
import SwiftUI

// Thread-safe on/off switch used to tell a running GameCPU.ponder() loop to stop. Kept as its
// own object (rather than a plain Bool property on GameScene) so the background pondering
// closure can observe cancellation without capturing `self`, and so cancelling from deinit is safe.
private final class PonderCancellationToken {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() {
        lock.lock(); cancelled = true; lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock(); defer { lock.unlock() }
        return cancelled
    }
}

// Serializes GameCPU.ponder() and the real findMove/minimaxMove search so they never run
// concurrently on the shared gameCPU instance (both mutate its transposition table). Work items
// are chained explicitly (each new item awaits the previous one's Task before running) rather
// than relying on actor-call ordering alone, since Swift doesn't guarantee suspended callers of
// an actor are resumed in FIFO order — the explicit chain is what gives the same non-overlap +
// enqueue-order guarantee the old serial DispatchQueue provided.
private actor CPUSearchExecutor {
    private var tail: Task<Void, Never>?

    @discardableResult
    func enqueue(_ work: @escaping () -> Void) -> Task<Void, Never> {
        let previous = tail
        let task = Task {
            _ = await previous?.value
            work()
        }
        tail = task
        return task
    }
}

class GameScene: SKScene {
    @AppStorage("highlightEnabled") private var highlightEnabled = true
    @AppStorage("soundEffectsEnabled") private var soundEffectsEnabled = true
    @AppStorage("lowMotionEnabled") private var lowMotionEnabled = false

    let audioManager = AudioManager()
    var isVsCPU: Bool
    var isPassAndPlay: Bool
    var isOnlineMultiplayer: Bool
    var onRematch: (() -> Void)?
    //var variant: String = "Glinkski's"

    var gameState: GameState! { //not sure if we need this, but we need to define it anyway, might as well define an init gamestate
        didSet { publishMoveHistoryIfChanged() } // oldValue is deliberately unused: reading it would copy the whole state on every mutation
    }
    var moveHistoryUpdater: (([String]) -> Void)?
    private var publishedMoveHistoryPgnCount = -1
    var gameCPU: GameCPU!
    var hexPgn: [UInt8] = [0] //pretty sure this isn't needed if hexPgn is used via gameState.hexPgn...

    // Serial so a background ponder() pass and the real findMove/minimaxMove search can never run
    // concurrently on the shared gameCPU instance (both mutate its transposition table).
    private let cpuSearchExecutor = CPUSearchExecutor()
    private var ponderToken: PonderCancellationToken?

    // AppStore.requestReview(in:) is presented from a UIWindowScene on iOS/Catalyst but from an
    // NSViewController on native macOS — see ReviewRequestManager.ReviewPresentationContext.
    private var reviewPresentationContext: ReviewRequestManager.ReviewPresentationContext? {
        #if canImport(UIKit)
        return self.view?.window?.windowScene
        #elseif os(macOS)
        return self.view?.window?.contentViewController
        #endif
    }

    // Starts a background pondering pass on the current position, intended to be called as soon
    // as it becomes the human's turn in a vs-CPU game. Cancelled via stopPondering() as soon as
    // the human's move is made; the cancellation + serial cpuSearchExecutor together guarantee the
    // real search below never starts until pondering has actually stopped.
    //
    // `priorityFromSquare`, if set, is passed straight through to GameCPU.ponder so root moves
    // starting from the human's currently-selected piece are searched (and deepened) first.
    private func startPondering(priorityFromSquare: (col: Int, row: Int)? = nil) {
        guard isVsCPU, gameCPU != nil else { return }
        let token = PonderCancellationToken()
        ponderToken = token
        let stateSnapshot: GameState = gameState
        let cpu = gameCPU
        Task {
            await cpuSearchExecutor.enqueue {
                cpu?.ponder(gameState: stateSnapshot, shouldCancel: { token.isCancelled }, priorityFromSquare: priorityFromSquare)
            }
        }
    }

    private func stopPondering() {
        ponderToken?.cancel()
        ponderToken = nil
    }

    // Restarts pondering biased toward a newly-selected piece. Only called while it's genuinely
    // the human's turn (selectNewPiece is only reachable for the current player's own piece, and
    // touchDown only allows selecting a piece in a vs-CPU game when it's white/the human's turn),
    // so this never races the real CPU search.
    private func restartPonderingPrioritizing(col: Int, row: Int) {
        guard isVsCPU else { return }
        stopPondering()
        startPondering(priorityFromSquare: (col: col, row: row))
    }
    
    var hexagonSize: CGFloat = 50 //reset later when screen size is found
    // Colors for hexagon tiles (could be customized or adjusted based on settings)
    let light = SKColor(hex: "#ffce9e")
    let grey = SKColor(hex: "#e8ab6f")
    let dark = SKColor(hex: "#d18b47")

    var selectedPiece: SKSpriteNode?
    var originalPosition: CGPoint?
    var originalHexagonName: String?
    var validMoves: [String] = []
    var hexagonsByName: [String: HexagonNode] = [:] // populated once in generateHexTiles, avoids scanning the node graph on every lookup
    //var fiftyMoveRule = 0 // Still need to implement
    
    var redStatusTextUpdater: ((String) -> Void)?
    var whiteStatusTextUpdater: ((String) -> Void)?
    var whiteStatusTextMiniUpdater: ((String) -> Void)?

    // Pushes the SAN-style move list to GameView whenever a move lands or the game is replaced
    // (rematch, reloaded save, online catch-up). HexPgn only ever grows within a game, so its
    // length is enough to tell whether anything changed.
    private func publishMoveHistoryIfChanged() {
        guard let updater = moveHistoryUpdater, let state = gameState,
              state.HexPgn.count != publishedMoveHistoryPgnCount else { return }
        publishedMoveHistoryPgnCount = state.HexPgn.count
        updater(state.moveNotationHistory())
    }

    // Number of currently-running piece slides / wobble / highlight-pulse animations.
    // GameView observes this (via animationActivityUpdater) to raise SpriteView's frame rate
    // only while something is actually animating, and drop back down when idle.
    private(set) var animationActivityCount: Int = 0 {
        didSet { animationActivityUpdater?(animationActivityCount) }
    }
    var animationActivityUpdater: ((Int) -> Void)?
    private var areValidMoveHighlightsActive = false
    private var areCheckHighlightsActive = false

    private func beginAnimationActivity() {
        animationActivityCount += 1
    }

    private func endAnimationActivity() {
        animationActivityCount = max(0, animationActivityCount - 1)
    }

    private let newGameCPUColor: String? //applied only when there is no saved single-player game to resume

    init(size: CGSize, isVsCPU: Bool, isPassAndPlay: Bool, isOnlineMultiplayer: Bool, newGameCPUColor: String? = nil) {
        self.newGameCPUColor = newGameCPUColor
        self.isVsCPU = isVsCPU
        self.isPassAndPlay = isPassAndPlay
        self.isOnlineMultiplayer = isOnlineMultiplayer
        super.init(size: size)
    }

    // Required initializer for loading from a storyboard or nib
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func sceneDidLoad() {
        super.sceneDidLoad()
        
        anchorPoint = CGPoint(x: 0.5, y: 0.5) //centers the scene
        
        // Load the game state (if exists) or create a new one
        if isPassAndPlay {
            gameState = loadGameStateFromFile(from: "currentPassAndPlay") ?? GameState()
        } else if isVsCPU {
            if let savedGame = loadGameStateFromFile(from: "currentSinglePlayer") {
                gameState = savedGame
            } else {
                gameState = GameState()
                if let newGameCPUColor { gameState.cpuColor = newGameCPUColor }
            }
            gameCPU = GameCPU(difficulty: CPUDifficulty.extraHard)
        } else if isOnlineMultiplayer {
            gameState = GameState()
        } else {
            print("No game mode detected!")
        }
        
        hexagonSize = min(self.size.width, self.size.height) * 0.045 // 4.5% of minimum screen dimension
        
        generateHexTiles(radius: hexagonSize, scene: self)
        
        placePieces(scene: self, gameState: gameState)
        
        onRematch = { //if the rematch button was pressed...
            let cpuColor = self.gameState.cpuColor
            self.gameState = GameState() //reset the game state
            self.gameState.cpuColor = cpuColor //a rematch keeps the side the player chose against the CPU
            
            self.removeAllPieces(scene: self) //clear the board
            self.clearValidMoveHighlights()
            self.clearCheckHighlights()
            
            self.placePieces(scene: self, gameState: self.gameState) //place all pieces in original positions
            
            //Pass & Play returns to White at the bottom; against the CPU the human's side stays at the bottom
            self.setBoardRotatedImmediately(self.isVsCPU && self.humanColor == "black")
            
            self.startCPUTurnIfNeeded() //when the CPU plays White it opens the new game
        }
    }
    
    override func didMove(to view: SKView) {
        super.didMove(to: view)
        
        if (isPassAndPlay && gameState.currentPlayer == "black") || (isOnlineMultiplayer && MultiplayerManager.shared.currentPlayerColor == "black") || (isVsCPU && humanColor == "black") {
            setBoardRotatedImmediately(true)
        }
        
        if (isOnlineMultiplayer && gameState.currentPlayer == MultiplayerManager.shared.currentPlayerColor) {
            self.whiteStatusTextMiniUpdater?(NSLocalizedString("Your turn", comment: ""))
        } else {
            self.whiteStatusTextMiniUpdater?("")
        }
        
        if isOnlineMultiplayer {
            MultiplayerManager.shared.stopListening()
            
            MultiplayerManager.shared.startListeningForMoves { [weak self] hexPgn in
                //print("Recieved from server: \(hexPgn)")
                self?.applyHexPgn(hexPgn)
            }
        }
        
        //updateGameStatusUI(gameStatus: gameStatus) //this is also called in applyHexPgn
        
        startCPUTurnIfNeeded() //a new (or resumed) game where the CPU plays White starts on its move
    }
    
    enum Direction { //for use with calcualte new center
        case above
        case below
        case upperLeft
        case bottomLeft
        case upperRight
        case bottomRight
        case none
    }

    func calculateNewCenter(x: CGFloat, y: CGFloat, radius: CGFloat, direction: Direction) -> CGPoint { //helper function for manually creating the hexagon board (yuck)
        let angle = CGFloat.pi / 3 // 60 degrees
        switch direction {
        case .above:
            return CGPoint(x: x, y: y + 2 * radius * sin(angle))
        case .below:
            return CGPoint(x: x, y: y - 2 * radius * sin(angle))
        case .upperLeft:
            return CGPoint(x: x - radius * (1 + cos(angle)), y: y + radius * sin(angle))
        case .bottomLeft:
            return CGPoint(x: x - radius * (1 + cos(angle)), y: y - radius * sin(angle))
        case .upperRight:
            return CGPoint(x: x + radius * (1 + cos(angle)), y: y + radius * sin(angle))
        case .bottomRight:
            return CGPoint(x: x + radius * (1 + cos(angle)), y: y - radius * sin(angle))
        case .none:
            return CGPoint(x: x, y: y)
        }
    }

    func generateHexTiles(radius: CGFloat, scene: SKScene) {
        // Reuse the colors already parsed once at init instead of re-parsing the
        // same hex strings for every call to this function.
        let grey = self.grey
        let light = self.light
        let dark = self.dark

        // Every tile shares the same radius, so the hexagon path (6 trig calls)
        // only needs to be computed once instead of once per tile (91 tiles).
        let sharedPath = HexagonNode.createHexagonPath(size: radius)

        // Define a list of directions to generate hexagons around the center
        let directions: [(String, Direction, SKColor)] = [ //every hexagons name is SEPERATE from the gamestate data structure. every hexagons string address should remain a string
            ("f6", .none, grey),
            ("f7", .above, light),
            ("e6", .bottomLeft, dark),
            ("e5", .below, light),
            ("f5", .bottomRight, dark),
            ("g5", .upperRight, light),
            ("g6", .above, dark),
            ("g7", .above, grey),
            ("f8", .upperLeft, dark),
            ("e7", .bottomLeft, grey),
            ("d6", .bottomLeft, light),
            ("d5", .below, grey),
            ("d4", .below, dark),
            ("e4", .bottomRight, grey),
            ("f4", .bottomRight, light),
            ("g4", .upperRight, grey),
            ("h4", .upperRight, dark),
            ("h5", .above, grey),
            ("h6", .above, light),
            ("h7", .above, dark),
            ("g8", .upperLeft, light),
            ("f9", .upperLeft, grey),
            ("e8", .bottomLeft, light),
            ("d7", .bottomLeft, dark),
            ("c6", .bottomLeft, grey),
            ("c5", .below, dark),
            ("c4", .below, light),
            ("c3", .below, grey),
            ("d3", .bottomRight, light),
            ("e3", .bottomRight, dark),
            ("f3", .bottomRight, grey),
            ("g3", .upperRight, dark),
            ("h3", .upperRight, light),
            ("i3", .upperRight, grey),
            ("i4", .above, light),
            ("i5", .above, dark),
            ("i6", .above, grey),
            ("i7", .above, light),
            ("h8", .upperLeft, grey),
            ("g9", .upperLeft, dark),
            ("f10", .upperLeft, light),
            ("e9", .bottomLeft, dark),
            ("d8", .bottomLeft, grey),
            ("c7", .bottomLeft, light),
            ("b6", .bottomLeft, dark),
            ("b5", .below, light),
            ("b4", .below, grey),
            ("b3", .below, dark),
            ("b2", .below, light),
            ("c2", .bottomRight, dark),
            ("d2", .bottomRight, grey),
            ("e2", .bottomRight, light),
            ("f2", .bottomRight, dark),
            ("g2", .upperRight, light),
            ("h2", .upperRight, grey),
            ("i2", .upperRight, dark),
            ("k2", .upperRight, light),
            ("k3", .above, dark),
            ("k4", .above, grey),
            ("k5", .above, light),
            ("k6", .above, dark),
            ("k7", .above, grey),
            ("i8", .upperLeft, dark),
            ("h9", .upperLeft, light),
            ("g10", .upperLeft, grey),
            ("f11", .upperLeft, dark),
            ("e10", .bottomLeft, grey),
            ("d9", .bottomLeft, light),
            ("c8", .bottomLeft, dark),
            ("b7", .bottomLeft, grey),
            ("a6", .bottomLeft, light),
            ("a5", .below, grey),
            ("a4", .below, dark),
            ("a3", .below, light),
            ("a2", .below, grey),
            ("a1", .below, dark),
            ("b1", .bottomRight, grey),
            ("c1", .bottomRight, light),
            ("d1", .bottomRight, dark),
            ("e1", .bottomRight, grey),
            ("f1", .bottomRight, light),
            ("g1", .upperRight, grey),
            ("h1", .upperRight, dark),
            ("i1", .upperRight, light),
            ("k1", .upperRight, grey),
            ("l1", .upperRight, dark),
            ("l2", .above, grey),
            ("l3", .above, light),
            ("l4", .above, dark),
            ("l5", .above, grey),
            ("l6", .above, light)
        ]
        
        //initialize currentx & y position at the center of the screen
        var currentX = CGFloat(0)
        var currentY = CGFloat(0)
        
        // Hexagon array that will be added to the scene
        var hexagons: [HexagonNode] = []
        
        // Generate hexagons based on directions and colors
        for (key, direction, color) in directions {
            
            let newCenter = calculateNewCenter(x: currentX, y: currentY, radius: radius, direction: direction)
            currentX = newCenter.x
            currentY = newCenter.y
            
            let hexagon = HexagonNode(sharedPath: sharedPath, color: color)
            hexagon.position = CGPoint(x: currentX, y: currentY)
            hexagon.name = key
            hexagons.append(hexagon)
            scene.addChild(hexagon)
            hexagonsByName[key] = hexagon
        }
        
        // Add all hexagons to the scene
        //for hexagon in hexagons {
        //    scene.addChild(hexagon)
        //}
    }
    
    func placePieces(scene: SKScene, gameState: GameState? = nil) { // O(1) per tile: GameState's subscript is a flat array lookup, so this loop is O(tileCount)
        let columns = hexColumns
        let state = gameState ?? GameState()

        for colIndex in 0..<GameState.columnSizes.count {
            for rowIndex in 0..<GameState.columnSizes[colIndex] {
                if let piece = state[colIndex, rowIndex] {
                    let position = "\(columns[colIndex])\(rowIndex + 1)"
                    let identifier = "\(position)_\(piece.color)_\(piece.type)"
                    if let hexagon = hexagonsByName[position] {
                        let pieceImage = "\(piece.color)_\(piece.type)"
                        hexagon.addPieceImage(named: pieceImage, identifier: identifier, isBoardRotated: boardIsRotated)
                    }
                }
            }
        }
    }
    
    func removeAllPieces(scene: SKScene) {
        for node in scene.children {// Iterate over all hexagon nodes in the scene
            if let hexagon = node as? HexagonNode {
                // Remove all child nodes from the hexagon (these are the pieces)
                hexagon.removeAllChildren()
            }
        }
    }

    // Touch Down
    func touchDown(atPoint pos: CGPoint) {
        // Check if the tap is outside the board and deselect the piece if necessary
        guard findNearestHexagon(to: pos) != nil else {
            deselectCurrentPiece()
            return
        }

        let nodesAtPoint = nodes(at: pos)
        for node in nodesAtPoint {
            if let pieceNode = node as? SKSpriteNode,
               let pieceDetails = pieceNode.name?.split(separator: "_"),
               pieceDetails.count > 1, // Ensure there is a color component (is this needed???)
               let pieceColor = String(pieceDetails[1]) as String? {

                if (pieceColor == gameState.currentPlayer &&
                    (!isVsCPU || gameState.currentPlayer == humanColor) &&
                    (!isOnlineMultiplayer || pieceColor == MultiplayerManager.shared.currentPlayerColor)) {
                    if selectedPiece == pieceNode { // Tapped on the already selected piece, deselect it
                        deselectCurrentPiece()
                    } else { // Tapped on a different piece
                        deselectCurrentPiece()
                        selectNewPiece(pieceNode)
                    }
                    break
                } //else {
                    //print("It's \(gameState.currentPlayer)'s turn")
                //}
            }
        }
    }

    // Touch Up
    func touchUp(atPoint pos: CGPoint) {
        guard let selectedPiece = selectedPiece else { return }

        if let parent = selectedPiece.parent, let nearestHexagon = findNearestHexagon(to: pos) {
            if validMoves.contains(nearestHexagon.name ?? "") { // Valid tile destination!
                updateGameState(with: selectedPiece, at: nearestHexagon.name)
                selectedPiece.position = parent.convert(nearestHexagon.position, from: self)
                HapticManager.playImpact(style: .medium)

            } else if nearestHexagon.name == originalHexagonName { // Destination is original tile (the user tapped on the piece, do not deselect)
                selectedPiece.position = originalPosition ?? selectedPiece.position
                return

            } else { // Tile is not a valid destination...
                selectedPiece.position = originalPosition ?? selectedPiece.position
                HapticManager.playNotification(type: .error)
            }
        } else { // Off the board completely
            selectedPiece.position = originalPosition ?? selectedPiece.position
            HapticManager.playNotification(type: .error)
        }

        // Common actions for deselecting the piece
        deselectCurrentPiece()
    }
    
    // Helper Methods
    private func selectNewPiece(_ pieceNode: SKSpriteNode) {
        // Store initial rotation before applying wobble effect
        pieceNode.userData = pieceNode.userData ?? NSMutableDictionary()
        pieceNode.userData?["initialRotation"] = pieceNode.zRotation
        
        pieceNode.setScale(1.25)
        selectedPiece = pieceNode
        originalPosition = pieceNode.position

        if let parentHexagon = pieceNode.parent as? HexagonNode {
            originalHexagonName = parentHexagon.name
        }

        // Extract piece details from the node's name
        if let pieceDetails = pieceNode.name?.split(separator: "_"), pieceDetails.count == 3 {
            let position = String(pieceDetails[0])
            let color = String(pieceDetails[1])
            let type = String(pieceDetails[2])

            validMoves = validMovesForPiece(at: position, color: color, type: type, in: &gameState)

            // The human just tapped this piece and is most likely about to move it — bias
            // background pondering toward branches starting from this square.
            if let columnLetter = position.first, let colIndex = hexColumnIndex(for: columnLetter),
               let rowNumber = Int(position.dropFirst()) {
                restartPonderingPrioritizing(col: colIndex, row: rowNumber - 1)
            }
        } else {
            validMoves = []
        }

        // Highlight the valid moves
        highlightValidMoves(validMoves)

        // Apply wobble effect
        applyWobbleEffect(to: pieceNode)
    }

    private func deselectCurrentPiece() {
        if let currentSelectedPiece = selectedPiece {
            resetPiece(currentSelectedPiece)
            selectedPiece = nil
            originalHexagonName = nil
            clearValidMoveHighlights()
            validMoves.removeAll()
        }
    }
    
    private func resetPiece(_ pieceNode: SKSpriteNode) {
        let initialRotation = pieceNode.userData?["initialRotation"] as? CGFloat ?? 0.0
        pieceNode.setScale(1.0)
        if pieceNode.action(forKey: "wobbleEffect") != nil {
            endAnimationActivity()
        }
        pieceNode.removeAction(forKey: "wobbleEffect")
        pieceNode.zRotation = initialRotation
    }

    private func applyWobbleEffect(to pieceNode: SKSpriteNode) {
        let wobbleLeft = SKAction.rotate(byAngle: .pi / 64, duration: 0.05)
        let wobbleRight = SKAction.rotate(byAngle: -.pi / 64, duration: 0.05)
        let wobble = SKAction.sequence([wobbleLeft, wobbleRight, wobbleRight, wobbleLeft])
        let wobbleRepeat = SKAction.repeatForever(wobble)
        pieceNode.run(wobbleRepeat, withKey: "wobbleEffect")
        beginAnimationActivity()
    }
    
    // Touch Moved
    func touchMoved(toPoint pos: CGPoint) {
        guard let selectedPiece = selectedPiece else { return }
        if let parent = selectedPiece.parent {
            let convertedPos = convert(pos, to: parent)
            selectedPiece.position = convertedPos
        }
    }
    
    #if canImport(UIKit)
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            self.touchDown(atPoint: t.location(in: self))
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            self.touchMoved(toPoint: t.location(in: self))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            self.touchUp(atPoint: t.location(in: self))
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let selectedPiece = selectedPiece {
            selectedPiece.position = originalPosition ?? selectedPiece.position
            selectedPiece.setScale(1.0)
            self.selectedPiece = nil
            originalHexagonName = nil
            clearValidMoveHighlights()
        }
    }
    #elseif os(macOS)
    // Mouse-driven equivalents of the touch handlers above, for native macOS —
    // a click-drag-release maps directly onto touchDown/touchMoved/touchUp.
    override func mouseDown(with event: NSEvent) {
        touchDown(atPoint: event.location(in: self))
    }

    override func mouseDragged(with event: NSEvent) {
        touchMoved(toPoint: event.location(in: self))
    }

    override func mouseUp(with event: NSEvent) {
        touchUp(atPoint: event.location(in: self))
    }
    #endif
    
    func highlightValidMoves(_ validMoves: [String]) {
        guard highlightEnabled else { return }

        if !validMoves.isEmpty && !areValidMoveHighlightsActive {
            areValidMoveHighlightsActive = true
            beginAnimationActivity()
        }

        for hexTiles in validMoves {
            if let hexagon = hexagonsByName[hexTiles] {
                let glowOverlay = SKShapeNode(path: hexagon.path!)
                glowOverlay.fillColor = SKColor.yellow.withAlphaComponent(0.3)
                glowOverlay.strokeColor = SKColor.yellow
                glowOverlay.lineWidth = 4
                glowOverlay.zPosition = 1
                glowOverlay.name = "validMovesOverlay"
                
                hexagon.addChild(glowOverlay)
                
                let fadeOut = SKAction.fadeAlpha(to: 0.2, duration: 0.8)
                let fadeIn = SKAction.fadeAlpha(to: 0.8, duration: 0.8)
                let pulse = SKAction.sequence([fadeOut, fadeIn])
                let repeatPulse = SKAction.repeatForever(pulse)
                glowOverlay.run(repeatPulse)
            }
        }
    }
    
    func highlightCheckStatus(for positions: [String]) {
        for position in positions {
            highlightCheckingPiece(at: position)
        }

        if !positions.isEmpty && !areCheckHighlightsActive {
            areCheckHighlightsActive = true
            beginAnimationActivity()
        }
    }
    
    func highlightCheckingPiece(at position: String) { //sdfsf
        if let hexagon = hexagonsByName[position] {
            let glowOverlay = SKShapeNode(path: hexagon.path!)
            glowOverlay.fillColor = SKColor.red.withAlphaComponent(0.3)
            glowOverlay.strokeColor = SKColor.red
            glowOverlay.lineWidth = 4
            glowOverlay.zPosition = 1
            glowOverlay.name = "checkOverlay" //same as yellow highlights! might cause bugs!
            
            hexagon.addChild(glowOverlay)
            
            let fadeOut = SKAction.fadeAlpha(to: 0.2, duration: 0.8)
            let fadeIn = SKAction.fadeAlpha(to: 0.8, duration: 0.8)
            let pulse = SKAction.sequence([fadeOut, fadeIn])
            let repeatPulse = SKAction.repeatForever(pulse)
            glowOverlay.run(repeatPulse)
            
            redStatusTextUpdater?(NSLocalizedString("Check!", comment: ""))
        }
    }

    func clearValidMoveHighlights() {
        for node in children {
            if let hexagon = node as? HexagonNode {
                hexagon.childNode(withName: "validMovesOverlay")?.removeFromParent()
            }
        }
        if areValidMoveHighlightsActive {
            areValidMoveHighlightsActive = false
            endAnimationActivity()
        }
    }

    func clearCheckHighlights() {
        for node in children {
            if let hexagon = node as? HexagonNode {
                hexagon.childNode(withName: "checkOverlay")?.removeFromParent()
            }
        }
        if areCheckHighlightsActive {
            areCheckHighlightsActive = false
            endAnimationActivity()
        }
        redStatusTextUpdater?("")
    }

    func findNearestHexagon(to position: CGPoint) -> HexagonNode? {
        var closestHexagon: HexagonNode?
        var minDistance = CGFloat.greatestFiniteMagnitude
        for hexagon in hexagonsByName.values {
            let distance = hypot(hexagon.position.x - position.x, hexagon.position.y - position.y)
            if distance < minDistance {
                minDistance = distance
                closestHexagon = hexagon
            }
        }
        // Check if the closest hexagon is within the size of a hexagon
        if minDistance <= hexagonSize {
            return closestHexagon
        } else {
            return nil
        }
    }
    
    func updateGameState(with pieceNode: SKSpriteNode, at hexagonName: String?, promotionPiece: Piece? = nil) { //still need to implement game status such as "ongoing" or "ended"
        
        clearCheckHighlights() //this should also clear any status messages
        
        guard let hexagonName = hexagonName else {
            print("Hexagon name is nil")
            return
        }
        
        let columnLetter = hexagonName.prefix(1)
        let rowIndexString = hexagonName.dropFirst()

        guard let colIndex = hexColumnIndex(for: columnLetter),
              var rowIndex = Int(rowIndexString) else { return }
        rowIndex = rowIndex - 1 //rowIndex is originally not 0 indexed, have to - 1

        // Check if pieceNode.name is not nil and split it to find original position
        guard let pieceDetails = pieceNode.name?.split(separator: "_"),
            pieceDetails.count == 3 else {
            print("Invalid piece identifier")
            return
        }

        let originalPosition = String(pieceDetails[0])
        guard let originalFirstChar = originalPosition.first,
              let originalColIndex = hexColumnIndex(for: originalFirstChar),
              var originalRowIndex = Int(String(originalPosition.dropFirst())) else {
            print("Invalid original position")
            return
        }
        
        /*print(originalPosition)
        print(gameState.positionStringToInt(position: originalPosition))
        print(hexagonName)
        print(gameState.positionStringToInt(position: hexagonName))*/
        
        originalRowIndex = originalRowIndex - 1 //originalRowIndex is originally not 0 indexed, have to - 1)
        
        // Get piece details from identifier
        let color = String(pieceDetails[1])
        var type = String(pieceDetails[2]) // would be let, but is var just in case of pawn promotion. that is the *only* time type should change
        
        
        // Ensure the move is made by the current player (touchDown should catch this first!)
        guard color == gameState.currentPlayer else {
            //print("It's not \(color)'s turn")
            return
        }
        
        //print("Moving \(color) \(type) from \(originalPosition) to \(hexagonName)")
/*
        if type == "pawn" {
            fiftyMoveRule = 0
        }
*/
        //********** CAPTURING ********** //
        if gameState[colIndex, rowIndex] != nil {//of type Piece (can get rid of this outer if statement/varaible declaration if were not printing the below statement
            //print("Captured piece at \(hexagonName): \(capturedPiece.color) \(capturedPiece.type)")
            
            //remove the piecenode at the designation hexagon, note this is different than updating the board state, but we take care of that later
            if let capturedPieceNode = findPieceNode(at: hexagonName) { //of type SKSpriteNode
                capturedPieceNode.removeFromParent()
            }
            //fiftyMoveRule = 0
        }
        //Capturing logic for En Passant
        if color == "white" && type == "pawn" && rowIndex > 0 && gameState[colIndex, rowIndex - 1]?.isEnPassantTarget == true {
            if let capturedPieceNode = findPieceNode(at: "\(columnLetter)\(rowIndex)") { //un-zero index it for addressing hexagons
                capturedPieceNode.removeFromParent()
                gameState[colIndex, rowIndex - 1] = nil
                //fiftyMoveRule = 0
            }
        }
        if color == "black" && type == "pawn" && rowIndex + 1 < gameState.rowCount(forCol: colIndex) && gameState[colIndex, rowIndex + 1]?.isEnPassantTarget == true {
            if let capturedPieceNode = findPieceNode(at: "\(columnLetter)\(rowIndex + 2)") { //un-zero index it for addressing hexagons
                capturedPieceNode.removeFromParent()
                gameState[colIndex, rowIndex + 1] = nil
                //fiftyMoveRule = 0
            }
        }
        
        // ********** PROMOTION LOGIC **********
        // If promotionPiece was passed in (i.e., from applyHexPgn), skip user/CPU selection:
        if let promo = promotionPiece {
            type = promo.type
            
            // Figure out offset for hexPgn
            let promotionOffsetInt: UInt8 = {
                switch type {
                case "queen":  return 91
                case "rook":   return 92
                case "bishop": return 93
                case "knight": return 94
                default:       return 0
                }
            }()
            
            // Finalize the move directly
            finalizeMove(pieceNode, color, type, originalPosition, hexagonName,
                         originalColIndex, originalRowIndex, colIndex, rowIndex,
                         promotionOffsetInt: promotionOffsetInt)
            return
        }
        else {
            // ********** EXISTING PROMOTION LOGIC (HUMAN/CPU) **********
            if (color == "white" && type == "pawn" && rowIndex == gameState.rowCount(forCol: colIndex) - 1)
                || (color == "black" && type == "pawn" && rowIndex == 0) {
                // CPU auto-queen
                if isCPUControlled(color) {
                    type = "queen"
                    finalizeMove(pieceNode, color, type, originalPosition, hexagonName,
                                 originalColIndex, originalRowIndex, colIndex, rowIndex,
                                 promotionOffsetInt: 91)
                }
                else {
                    // Show user promotion options
                    presentPromotionOptions { newType in
                        var promotionOffsetInt: UInt8 = 0
                        switch newType {
                        case "queen":  promotionOffsetInt = 91
                        case "rook":   promotionOffsetInt = 92
                        case "bishop": promotionOffsetInt = 93
                        case "knight": promotionOffsetInt = 94
                        default:       break
                        }
                        AchievementManager.shared.unlockAchievement(withID: "hextra_power")
                        GameCenterManager.shared.reportAchievement(identifier: "HextraPower")
                        if newType == "knight" {
                            AchievementManager.shared.unlockAchievement(withID: "hexcalibur")
                            GameCenterManager.shared.reportAchievement(identifier: "Hexcalibur")
                        }
                        // Then finalize move with user’s chosen promotion
                        //why does this need self specifically?
                        self.finalizeMove(pieceNode, color, newType, originalPosition, hexagonName,
                                     originalColIndex, originalRowIndex, colIndex, rowIndex,
                                     promotionOffsetInt: promotionOffsetInt)
                    }
                }
                return
            }
        }
        
        // ********** NORMAL (NON-PROMOTION) CASE **********
        finalizeMove(pieceNode, color, type, originalPosition, hexagonName,
                     originalColIndex, originalRowIndex, colIndex, rowIndex,
                     promotionOffsetInt: 0)
    }

    //the only reason this function exists is because the user picking pawn promotion has to happen before the rest of this function executes. making the rest of updateGameState it's own function does this. you there is a way to freeze updateGameState from executing that could be another way of doing this
    /// The colour the CPU plays in a single-player game.
    ///
    /// Lives on `GameState` so it is persisted with the single-player save; the scene reads it
    /// through here rather than spelling out `"black"` at each site that needs it — the CPU turn
    /// trigger, auto-queen promotion, achievement gating.
    var cpuColor: String { gameState.cpuColor }

    /// The colour the human plays in a single-player game.
    var humanColor: String { cpuColor == "white" ? "black" : "white" }

    /// True when `color` is played by the CPU rather than a person.
    func isCPUControlled(_ color: String) -> Bool {
        return isVsCPU && color == cpuColor
    }

    /// Whether `color` is the side the local human is playing. Achievements are only awarded to
    /// them, never to the CPU or a remote opponent. Online: our assigned colour. vs CPU: the human
    /// is always White (see "Option to play as Black against the CPU" in TO DO.md — revisit when
    /// that ships). Pass-and-play: the human plays both sides, so either colour is theirs.
    func isLocalUser(_ color: String) -> Bool {
        if isOnlineMultiplayer {
            return color == MultiplayerManager.shared.currentPlayerColor
        } else if isVsCPU {
            return color == humanColor
        } else {
            return true
        }
    }

    func finalizeMove(_ pieceNode: SKSpriteNode, _ color: String, _ type: String, _ originalPosition: String, _ hexagonName: String, _ originalColIndex: Int, _ originalRowIndex: Int, _ colIndex: Int, _ rowIndex: Int, promotionOffsetInt: UInt8) {
        
        let columns = hexColumns
        
        //MARK: - Move the piece
        // Read first: the capture is implicit in the assignment below, so once the destination is
        // overwritten there is no way to tell whether anything was taken. (En passant leaves the
        // destination empty, but it's a pawn move, which resets the clock regardless.)
        let wasCapture = gameState[colIndex, rowIndex] != nil

        //maybe use gamestate.movepiece function? rn this works
        gameState[originalColIndex, originalRowIndex] = nil
        gameState[colIndex, rowIndex] = Piece(color: gameState.currentPlayer, type: type, hasMoved: true)
        
        // Captured before addMoveToHexPgn appends this move: HexPgn is a variant byte plus two
        // bytes per move, so White is making its first move at count 1 and Black at count 3.
        let isMoversFirstMove = (color == "white" && gameState.HexPgn.count == 1)
            || (color == "black" && gameState.HexPgn.count == 3)

        gameState.addMoveToHexPgn(from: originalPosition, to: hexagonName, promotionOffset: promotionOffsetInt)

        gameState.visitedTileIndices.insert(GameState.boardIndex(col: colIndex, row: rowIndex))

        if promotionOffsetInt >= 91 {
            gameState.recordPromotion(for: color)
        }

        if isLocalUser(color) {
            // MARK: Hexpect the Unexpected Achievement (secret)
            if isMoversFirstMove && type == "king" {
                AchievementManager.shared.unlockAchievement(withID: "hexpect_the_unexpected")
                GameCenterManager.shared.reportAchievement(identifier: "HexpectTheUnexpected")
            }

            // MARK: Hexceptional Morale Achievement
            if gameState.promotionCount(for: color) >= 3 {
                AchievementManager.shared.unlockAchievement(withID: "hexceptional_morale")
                GameCenterManager.shared.reportAchievement(identifier: "HexceptionalMorale")
            }

            // MARK: Hexplorer Achievement
            // Every tile landed on at least once this game, by either player.
            if gameState.visitedTileIndices.count == GameState.tileCount {
                AchievementManager.shared.unlockAchievement(withID: "hexplorer")
                GameCenterManager.shared.reportAchievement(identifier: "Hexplorer")
            }

            // MARK: Hexhausted Achievement (secret)
            // "Turns" counted as each player's move, so 100 is 50 apiece.
            if gameState.turnCount > 100 {
                AchievementManager.shared.unlockAchievement(withID: "hexhausted")
                GameCenterManager.shared.reportAchievement(identifier: "Hexhausted")
            }
        }
        
        if isOnlineMultiplayer { //send move to cloud if online multiplayer and is our turn/move to send
            MultiplayerManager.shared.sendMove(hexPgn: gameState.HexPgn, currentTurn: gameState.currentPlayer)
        }
        
        if type == "king" {
            //print("updating king position from", from, "to", to)
            if color == "white" {
                gameState.whiteKingPosition = "\(columns[colIndex])\(rowIndex + 1)"
                if gameState.whiteKingPosition == "g10" && !isCPUControlled(color) { //achievement unlocked! (unlocks for both players, could maybe be more robust)
                    AchievementManager.shared.unlockAchievement(withID: "hexpedition")
                    GameCenterManager.shared.reportAchievement(identifier: "Hexpedition")
                }
            } else if color == "black" {
                gameState.blackKingPosition = "\(columns[colIndex])\(rowIndex + 1)"
                if gameState.blackKingPosition == "g1" && !isCPUControlled(color) { //at least this makes sure the cpu cant unlock it...
                    AchievementManager.shared.unlockAchievement(withID: "hexpedition")
                    GameCenterManager.shared.reportAchievement(identifier: "Hexpedition")
                }
            }
        }
        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "piece_move", fileType: "caf")}
        
        if type == "pawn" && (abs(rowIndex - originalRowIndex) == 2) {
            gameState[colIndex, rowIndex] = Piece(color: gameState.currentPlayer, type: type, hasMoved: true, isEnPassantTarget: true)
            gameState.enPassantCol = colIndex
            gameState.enPassantRow = rowIndex
        }
        
        pieceNode.name = "\(hexagonName)_\(gameState.currentPlayer)_\(type)"//do we really need this??
        pieceNode.removeFromParent()
        
        let newHexagonParent = hexagonsByName[hexagonName]
        newHexagonParent?.addPieceImage(named: "\(gameState.currentPlayer)_\(type)", identifier: pieceNode.name!, isBoardRotated: boardIsRotated)
        
        // The move above was written straight through the board subscript, which maintains none of
        // the state derived from the board. Resync before anything reads it — isGameOver's check
        // detection consults the slider counts, and the CPU evaluates on the material totals.
        gameState.refreshDerivedState()

        let opponentColor = gameState.currentPlayer == "white" ? "black" : "white"
        
        gameState.currentPlayer = opponentColor
        resetEnPassant(for: gameState.currentPlayer)

        // After the side to move has flipped, so the recorded key describes whose turn it now is.
        // Requires the refreshed zobristHash above.
        gameState.recordPositionAfterMove(wasCapture: wasCapture, wasPawnMove: type == "pawn")
        
        if isPassAndPlay {
            if lowMotionEnabled {
                rotateBoardImmediately()
                rotateAllPiecesImmediately()
            } else {
                rotateBoard()
                rotateAllPieces()
            }
            saveGameStateToFile(hexPgn: gameState.HexPgn, to: "currentPassAndPlay")
        }
        
        // MARK: - Is the game over now?
        let (isGameOver, gameStatus) = gameState.isGameOver()

        // currentPlayer was flipped to the opponent above, so a non-terminal "check by ..." status
        // means *they* were just put in check. Tallied per colour for The Great Hexcape.
        if !isGameOver && gameStatus.starts(with: "check") {
            gameState.recordPutInCheck(gameState.currentPlayer)
        }
        
        if isGameOver {

            // currentPlayer was already flipped to the loser's color above, before isGameOver() was evaluated
            let loserColor  = gameState.currentPlayer
            let winnerColor = (loserColor == "white") ? "black" : "white"

            let localUserWon = isLocalUser(winnerColor)

            switch gameStatus {

            case "checkmate":

                // If online, do Elo updates + sound effects
                if isOnlineMultiplayer {
                    let localUserId    = MultiplayerManager.shared.currentUserId
                    let opponentUserId = MultiplayerManager.shared.opponentId ?? ""
                    let localUserIsWinner = (winnerColor == MultiplayerManager.shared.currentPlayerColor)
                    
                    if localUserIsWinner {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_win", fileType: "mp3")}
                        HapticManager.playNotification(type: .success)
                        AchievementManager.shared.unlockAchievement(withID: "hexceptional_win")
                        GameCenterManager.shared.reportAchievement(identifier: "HexceptionalWin")
                        ReviewRequestManager.shared.requestReviewIfAppropriate(in: reviewPresentationContext)
                    } else {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_loss", fileType: "mp3")}
                    }

                    LiveActivityManager.end()

                    MultiplayerManager.shared.adjustElo(localUserId: localUserId, localUserScore: localUserIsWinner ? 1.0 : 0.0, opponentUserId: opponentUserId) { oldLocalElo, newLocalElo in

                        let eloText: String
                        if let oldLocalElo, let newLocalElo {
                            let diff = newLocalElo - oldLocalElo
                            let sign = diff >= 0 ? "+\(diff)" : "\(diff)" //need to add a plus sign if theres an increase

                            eloText = String(
                                format: NSLocalizedString(
                                    "Your ELO rating changed from %d to %d (%@)",
                                    comment: "Your ELO rating changed from {oldElo} to {newElo} ({+/- difference})."
                                ),
                                oldLocalElo,
                                newLocalElo,
                                sign
                            )

                            // Keep the cached local Elo in sync with the value we just wrote to
                            // Firestore, so ProfileView can trust it without a redundant server fetch.
                            AuthViewModel.shared.eloScore = newLocalElo
                            AuthViewModel.shared.saveUserDataToDevice()
                        } else {
                            // Guest (anonymous) accounts have no persisted Elo to update.
                            eloText = NSLocalizedString(
                                "Sign in to track your ELO rating",
                                comment: "Shown instead of an ELO change when the local player is signed in anonymously (guest)."
                            )
                        }

                        // Now present the game-over window with the eloText
                        self.presentGameOverOptions(winner: winnerColor, method: "Checkmate", eloText: eloText
                        ) { action in
                            switch action {
                            case "viewBoard":
                                print("user decided to view the board") //need SOMETHING to execute after case
                            case "rematch":
                                self.onRematch?()
                            default:
                                break
                            }
                        }
                        MultiplayerManager.shared.finalizeGame()
                    }
                    
                    UserDefaults.standard.removeObject(forKey: "mostRecentGameId") //removes the "resume" button for online because the game has ended
                    
                } else { // its a single player game, so there is no elo adjustment
                    
                    if isPassAndPlay {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_win", fileType: "mp3")}
                        HapticManager.playNotification(type: .success)
                        AchievementManager.shared.unlockAchievement(withID: "hexceptional_win")
                        GameCenterManager.shared.reportAchievement(identifier: "HexceptionalWin")
                        deleteGameFile(filename: "currentPassAndPlay")
                    }
                    
                    self.presentGameOverOptions(winner: winnerColor, method: "Checkmate", eloText: ""
                    ) { action in
                        switch action {
                        case "viewBoard":
                            print("user decided to view the board")
                        case "rematch":
                            self.onRematch?()
                        default:
                            break
                        }
                    }
                }
                
                // MARK: Hexecutioner Achievement
                let loserPieces = gameState.getPieces(for: loserColor)
                let nonKingPieces = loserPieces.filter { $0.type != "king" }
                if nonKingPieces.isEmpty && loserPieces.count == 1 { //the loser only has their king left!
                    AchievementManager.shared.unlockAchievement(withID: "hexecutioner")
                    GameCenterManager.shared.reportAchievement(identifier: "Hexecutioner")
                }
                
                // MARK: Hextreme Measures Achievement
                let winningKingPosition = (loserColor == "white") ? gameState.blackKingPosition : gameState.whiteKingPosition
                let losingKingPosition = (loserColor == "white") ? gameState.whiteKingPosition : gameState.blackKingPosition
                
                let loserKingWouldBeValidMoves = validMovesForPiece(at: losingKingPosition, color: loserColor, type: "king", in: &gameState, skipKingCheck: true)
                let winnerKingWouldBeValidMoves = validMovesForPiece(at: winningKingPosition, color: winnerColor, type: "king", in: &gameState, skipKingCheck: true)
                let loserKingMovesSet = Set(loserKingWouldBeValidMoves)
                let winnerKingMovesSet = Set(winnerKingWouldBeValidMoves)
                let overlappingMoves = loserKingMovesSet.intersection(winnerKingMovesSet)

                if !overlappingMoves.isEmpty {
                    //print("Overlapping pseudo-legal moves: \(overlappingMoves)")
                    AchievementManager.shared.unlockAchievement(withID: "hextreme_measures")
                    GameCenterManager.shared.reportAchievement(identifier: "HextremeMeasures")
                }

                // MARK: Cross-game progress (Hexathon, Hexperimenter)
                // Recorded once per won game, here rather than at the several hexceptional_win
                // call sites, so a win can't be double-counted.
                if localUserWon {
                    AchievementManager.shared.recordWin(openingKey: gameState.openingKey(for: winnerColor))
                }

                // MARK: The Great Hexcape Achievement
                // Won despite having been put in check at least three times along the way. The
                // mating check isn't counted — the winner isn't in check at checkmate.
                if localUserWon, gameState.timesPutInCheck(winnerColor) >= 3 {
                    AchievementManager.shared.unlockAchievement(withID: "great_hexcape")
                    GameCenterManager.shared.reportAchievement(identifier: "TheGreatHexcape")
                }

                // MARK: Tactical Hexcellence Achievement
                // Checkmate without losing a single piece: the winner still has everything it
                // started with.
                if localUserWon,
                   gameState.getPieces(for: winnerColor).count == GameState.startingPieceCountPerSide {
                    AchievementManager.shared.unlockAchievement(withID: "tactical_hexcellence")
                    GameCenterManager.shared.reportAchievement(identifier: "TacticalHexcellence")
                }

                // MARK: Hexclusion Zone Achievement
                // Smothered mate: the mated king has no pseudo-legal destination at all, and the
                // piece giving check is a knight. validMovesForKing already drops squares held by
                // the king's own colour, so an empty list here means every neighbouring tile is
                // occupied by a friendly piece — i.e. the king is smothered rather than merely
                // hemmed in by attacked squares (loserKingWouldBeValidMoves is computed with
                // skipKingCheck: true above, so attacked-but-empty squares would still appear).
                if localUserWon,
                   loserKingWouldBeValidMoves.isEmpty,
                   checkingPiece(against: loserColor, in: gameState)?.type == "knight" {
                    AchievementManager.shared.unlockAchievement(withID: "hexclusion_zone")
                    GameCenterManager.shared.reportAchievement(identifier: "HexclusionZone")
                }
        
                // MARK: Hex Machina Achievement
                if isVsCPU {
                    if winnerColor == humanColor {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_win", fileType: "mp3")}
                        HapticManager.playNotification(type: .success)
                        AchievementManager.shared.unlockAchievement(withID: "hexceptional_win")
                        AchievementManager.shared.unlockAchievement(withID: "hex_machina")
                        GameCenterManager.shared.reportAchievement(identifier: "HexceptionalWin")
                        GameCenterManager.shared.reportAchievement(identifier: "HexMachina")
                        ReviewRequestManager.shared.requestReviewAfterCPUWinIfAppropriate(in: reviewPresentationContext)
                    } else {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_loss", fileType: "mp3")}
                    }
                    deleteGameFile(filename: "currentSinglePlayer")
                }
                
                // MARK: Multiplayer Achievements
                if MultiplayerManager.shared.currentPlayerColor == winnerColor {
                    if winnerColor == "white" {
                        AchievementManager.shared.unlockAchievement(withID: "hexceeded_hexpectations")
                        GameCenterManager.shared.reportAchievement(identifier: "HexceededHexpectations")
                        //print("user joined the game")
                    } else { //the user is black, and created the game
                        AchievementManager.shared.unlockAchievement(withID: "friendly_hexchange")
                        GameCenterManager.shared.reportAchievement(identifier: "FriendlyHexchange")
                        //print("user created the game")
                    }
                }
                
                whiteStatusTextUpdater?("")
                //redStatusTextUpdater?("Checkmate!")
                gameState.gameStatus = "ended"
                return
                
            case "stalemate":
                // If online, do Elo updates
                if isOnlineMultiplayer {
                    let localUserId    = MultiplayerManager.shared.currentUserId
                    let opponentUserId = MultiplayerManager.shared.opponentId ?? ""
                    let localUserIsWinner = (winnerColor == MultiplayerManager.shared.currentPlayerColor)
                    
                    if localUserIsWinner {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_win", fileType: "mp3")}
                        HapticManager.playNotification(type: .success)
                        AchievementManager.shared.unlockAchievement(withID: "hexceptional_win")
                        GameCenterManager.shared.reportAchievement(identifier: "HexceptionalWin")
                        ReviewRequestManager.shared.requestReviewIfAppropriate(in: reviewPresentationContext)
                    } else {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_loss", fileType: "mp3")}
                    }

                    LiveActivityManager.end()

                    // Stalemate is not a draw: the player delivering stalemate scores 0.75, the stalemated player scores 0.25
                    MultiplayerManager.shared.adjustElo(localUserId: localUserId, localUserScore: localUserIsWinner ? 0.75 : 0.25, opponentUserId: opponentUserId) { oldLocalElo, newLocalElo in

                        let eloText: String
                        if let oldLocalElo, let newLocalElo {
                            let diff = newLocalElo - oldLocalElo
                            let sign = diff >= 0 ? "+\(diff)" : "\(diff)" //need to add a plus sign if theres an increase

                            eloText = String(
                                format: NSLocalizedString(
                                    "Your ELO rating changed from %d to %d (%@)",
                                    comment: "Your ELO rating changed from {oldElo} to {newElo} ({+/- difference})."
                                ),
                                oldLocalElo,
                                newLocalElo,
                                sign
                            )

                            // Keep the cached local Elo in sync with the value we just wrote to
                            // Firestore, so ProfileView can trust it without a redundant server fetch.
                            AuthViewModel.shared.eloScore = newLocalElo
                            AuthViewModel.shared.saveUserDataToDevice()
                        } else {
                            // Guest (anonymous) accounts have no persisted Elo to update.
                            eloText = NSLocalizedString(
                                "Sign in to track your ELO rating",
                                comment: "Shown instead of an ELO change when the local player is signed in anonymously (guest)."
                            )
                        }

                        // Now present the game-over window with the eloText
                        self.presentGameOverOptions(winner: winnerColor, method: "Stalemate", eloText: eloText
                        ) { action in
                            switch action {
                            case "viewBoard":
                                print("user decided to view the board")
                            case "rematch":
                                self.onRematch?()
                            default:
                                break
                            }
                        }
                        MultiplayerManager.shared.finalizeGame()
                    }
                    
                    UserDefaults.standard.removeObject(forKey: "mostRecentGameId")
                    
                } else { //its a single player game
                    if isVsCPU {
                        if winnerColor == humanColor {
                            if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_win", fileType: "mp3")}
                            HapticManager.playNotification(type: .success)
                            AchievementManager.shared.unlockAchievement(withID: "hexceptional_win")
                            GameCenterManager.shared.reportAchievement(identifier: "HexceptionalWin")
                            ReviewRequestManager.shared.requestReviewAfterCPUWinIfAppropriate(in: reviewPresentationContext)
                        } else {
                            if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_loss", fileType: "mp3")}
                        }
                        deleteGameFile(filename: "currentSinglePlayer")
                    }
                    
                    if isPassAndPlay {
                        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_win", fileType: "mp3")}
                        HapticManager.playNotification(type: .success)
                        AchievementManager.shared.unlockAchievement(withID: "hexceptional_win")
                        GameCenterManager.shared.reportAchievement(identifier: "HexceptionalWin")
                        deleteGameFile(filename: "currentPassAndPlay")
                    }
                    
                    self.presentGameOverOptions(winner: winnerColor, method: "Stalemate", eloText: ""
                    ) { action in
                        switch action {
                        case "viewBoard":
                            print("user decided to view the board")
                        case "rematch":
                            self.onRematch?()
                        default:
                            break
                        }
                    }
                }
                
                // MARK: Un-Hexciting Finish Achievement + cross-game progress
                // Stalemate is a win in this game (0.75/0.25), so "deliver a stalemate" means
                // being the winner of a stalemate-ended game, and it counts toward Hexathon too.
                if localUserWon {
                    AchievementManager.shared.unlockAchievement(withID: "un_hexciting_finish")
                    GameCenterManager.shared.reportAchievement(identifier: "UnHexcitingFinish")
                    AchievementManager.shared.recordWin(openingKey: gameState.openingKey(for: winnerColor))
                }

                whiteStatusTextUpdater?("")
                //redStatusTextUpdater?("Stalemate!")
                gameState.gameStatus = "ended"
                return

            case "fiftyMoveRule", "threefoldRepetition":

                // A real draw, unlike stalemate — which this game scores 0.75/0.25 as a win for the
                // player delivering it. Nobody won here, so both sides score 0.5 and no achievement
                // or win is recorded.
                let drawMethod = gameStatus == "fiftyMoveRule" ? "Fifty-Move Rule" : "Threefold Repetition"

                if isOnlineMultiplayer {
                    let localUserId    = MultiplayerManager.shared.currentUserId
                    let opponentUserId = MultiplayerManager.shared.opponentId ?? ""

                    if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_loss", fileType: "mp3")}
                    LiveActivityManager.end()

                    MultiplayerManager.shared.adjustElo(localUserId: localUserId, localUserScore: 0.5, opponentUserId: opponentUserId) { oldLocalElo, newLocalElo in

                        let eloText: String
                        if let oldLocalElo, let newLocalElo {
                            let diff = newLocalElo - oldLocalElo
                            let sign = diff >= 0 ? "+\(diff)" : "\(diff)"

                            eloText = String(
                                format: NSLocalizedString(
                                    "Your ELO rating changed from %d to %d (%@)",
                                    comment: "Your ELO rating changed from {oldElo} to {newElo} ({+/- difference})."
                                ),
                                oldLocalElo,
                                newLocalElo,
                                sign
                            )

                            AuthViewModel.shared.eloScore = newLocalElo
                            AuthViewModel.shared.saveUserDataToDevice()
                        } else {
                            eloText = NSLocalizedString(
                                "Sign in to track your ELO rating",
                                comment: "Shown instead of an ELO change when the local player is signed in anonymously (guest)."
                            )
                        }

                        self.presentGameOverOptions(winner: "", method: drawMethod, eloText: eloText, isDraw: true
                        ) { action in
                            switch action {
                            case "viewBoard":
                                print("user decided to view the board")
                            case "rematch":
                                self.onRematch?()
                            default:
                                break
                            }
                        }

                        MultiplayerManager.shared.finalizeGame()
                    }

                    UserDefaults.standard.removeObject(forKey: "mostRecentGameId")

                } else {
                    if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "game_loss", fileType: "mp3")}
                    if isVsCPU { deleteGameFile(filename: "currentSinglePlayer") }
                    if isPassAndPlay { deleteGameFile(filename: "currentPassAndPlay") }

                    self.presentGameOverOptions(winner: "", method: drawMethod, eloText: "", isDraw: true
                    ) { action in
                        switch action {
                        case "viewBoard":
                            print("user decided to view the board")
                        case "rematch":
                            self.onRematch?()
                        default:
                            break
                        }
                    }
                }

                whiteStatusTextUpdater?("")
                gameState.gameStatus = "ended"
                return

            default:
                break
            }
        }
        
        updateGameStatusUI(gameStatus: gameStatus)
        
        if isVsCPU && gameState.currentPlayer == cpuColor {
            startCPUTurnIfNeeded()
        } else if isVsCPU && gameState.currentPlayer == humanColor {
            // It's now the human's turn: warm the transposition table in the background while
            // they think, so the CPU's real search above can reuse overlapping subtrees.
            startPondering()
        }

        if isVsCPU {
            saveGameStateToFile(hexPgn: gameState.HexPgn, cpuColor: gameState.cpuColor, to: "currentSinglePlayer")
        }

    }
    
    // Starts the CPU's search if it is the CPU's turn. Called after every move, and when a game
    // begins (or resumes) with the CPU to move, i.e. when it plays White.
    func startCPUTurnIfNeeded() {
        guard isVsCPU, gameState.currentPlayer == cpuColor else { return }
        // The CPU's turn is starting and the real search is about to run: stop any
        // background pondering first. cpuSearchExecutor's explicit chain is serial, so
        // enqueueing the real search below guarantees it won't actually run until the ponder
        // loop above has observed the cancellation and returned, even though we don't block
        // waiting for it here.
        stopPondering()

        // Only bother with the "Thinking…" status text if the search is actually expected to
        // take long enough for the player to notice — no point animating dots for a sub-100ms lookup.
        let legalMoveCount = gameCPU.legalMoveCount(for: &gameState)
        let estimatedDuration = gameCPU.estimatedThinkingDuration(legalMoveCount: legalMoveCount, gameState: &gameState)
        let shouldShowThinkingIndicator = estimatedDuration > 0.3

        var dotCount = 0
        var thinkingTimer: Timer?
        if shouldShowThinkingIndicator {
            thinkingTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { _ in
                let base = NSLocalizedString("Thinking", comment: "CPU thinking text")
                let animatedThinkingText = base + String(repeating: ".", count: dotCount)
                self.whiteStatusTextUpdater?(animatedThinkingText)
                dotCount = (dotCount + 1) % 4
            }
        }

        let delay: TimeInterval = gameCPU.difficulty == .extraHard ? 0.01 : 0.1 //delay isnt really needed
        // Snapshot the live gameState on the main thread. The CPU search runs on this
        // value-type copy so the background thread never mutates the scene's gameState.board
        // concurrently with the main thread — that data race corrupted the array buffer and
        // trapped in unmakeMove (_ArrayBuffer._checkValidSubscriptMutating).
        let cpuSearchState: GameState = gameState
        Task {
            try? await Task.sleep(for: .seconds(delay))
            let searchTask = await cpuSearchExecutor.enqueue {
                self.cpuMakeMove(searchState: cpuSearchState)
            }
            await searchTask.value

            // Once the CPU move is complete, stop the thinking timer and reset the status text on the main thread
            await MainActor.run {
                thinkingTimer?.invalidate() // Stop the timer, if it was started
                self.whiteStatusTextUpdater?("") // Clear the status text
            }
        }
    }

    func cpuMakeMove(searchState: GameState) { //for single player, also moves the piece
        // Search on a private mutable copy so the minimax makeMove/unmakeMove churn stays off
        // the scene's live gameState (which the main thread may read concurrently). The real
        // gameState is only mutated on the main thread via updateGameState below.
        var searchState = searchState
        let move = gameCPU.findMove(gameState: &searchState)

        // Node manipulation and gameState mutation must run on the main thread (SpriteKit is
        // not thread-safe). findMove ran on the background thread above; hop back to main here.
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            guard let move = move else {
                // Handle no valid moves (e.g., checkmate or stalemate)
                print("CPU has no valid moves. Game over.") //change this!!!!!!!!!!!!!!!!! (checkmate detection before this might make it to that this never executes) (test)
                //redStatusTextUpdater?("CPU has no valid moves. Game over.")
                self.gameState.gameStatus = "ended"
                return
            }
            if let cpuPieceNode = self.findPieceNode(at: move.start) {
                if let destinationHexagon = self.hexagonsByName[move.destination] {
                    if let parent = cpuPieceNode.parent {
                        let destinationPosition = parent.convert(destinationHexagon.position, from: self)
                        let slideAction = SKAction.move(to: destinationPosition, duration: 0.33)
                        //slideAction.timingMode = .linear
                        self.beginAnimationActivity()
                        // Drive the follow-up off the action's real completion instead of a fixed
                        // wall-clock delay: a hardcoded asyncAfter can fire before or after the
                        // slide has actually finished rendering if a frame drops elsewhere, which
                        // showed up as an occasional hitch right at the end of the CPU's move.
                        await cpuPieceNode.run(slideAction)
                        self.endAnimationActivity()
                        // endAnimationActivity() above triggers a SwiftUI @State change that
                        // ramps preferredFramesPerSecond back down. Deferring the heavier
                        // updateGameState (which runs a full isGameOver() legal-move scan) to
                        // the next runloop turn keeps it from compounding with that ramp-down
                        // in the same frame.
                        Task { @MainActor [weak self] in
                            guard let self = self else { return }
                            let promotionPiece = move.promotion.map { Piece(color: "black", type: $0) }
                            self.updateGameState(with: cpuPieceNode, at: move.destination, promotionPiece: promotionPiece)
                        }
                    }
                } else {
                    print("Error: Destination hexagon not found for \(move.destination)")
                }
            } else {
                print("Error: CPU's piece node not found at \(move.start)")
            }
        }
    }
    
    func applyHexPgn(_ hexPgn: [UInt8]) {
        // Exit early if hexPgn is unchanged or empty
        guard hexPgn != gameState.HexPgn, !hexPgn.isEmpty else {
            //print("same as stored, returning...")
            return
        }

        // If we need to reconstruct the entire game for reentry
        if gameState.HexPgn.count == 1, hexPgn.count >= 2 {
            var shortened_hexPgn = hexPgn
            shortened_hexPgn.removeLast(2)
            gameState = gameState.HexPgnToGameState(pgn: shortened_hexPgn)
            removeAllPieces(scene: self)
            placePieces(scene: self, gameState: gameState)
        }

        // Extract the last move's start and destination
        let startIndex = hexPgn[hexPgn.count - 2]
        let destinationIndex = hexPgn[hexPgn.count - 1]

        // -- PROMOTION LOGIC SAME AS HexPgnToGameState --
        var adjustedIndex: UInt8 = 0
        var promotionPiece: Piece? = nil

        // If the destinationIndex is >= 91, we know it's a promotion
        if destinationIndex >= 91 {
            let totalMoves = (hexPgn.count - 1) / 2
            let isWhiteTurn = !(totalMoves % 2 == 0)

            if isWhiteTurn {
                promotionPiece = gameState.getPromotionPiece(for: destinationIndex + 1)
            } else {
                promotionPiece = gameState.getPromotionPiece(for: destinationIndex)
            }

            switch promotionPiece?.type {
            case "queen":
                adjustedIndex = 91
            case "rook":
                adjustedIndex = 92
            case "bishop":
                adjustedIndex = 93
            case "knight":
                adjustedIndex = 94
            default:
                adjustedIndex = 0
            }
            
        }

        let startPosition = gameState.positionIntToString(index: startIndex)
        let destinationPosition = gameState.positionIntToString(index: destinationIndex - adjustedIndex)

        // gameState.currentPlayer still reflects whoever's turn it was to make this
        // incoming move (updateGameState hasn't flipped it yet), so comparing it to
        // our own color tells us whether this update is the opponent's move or just
        // Firestore echoing back a move we sent ourselves.
        if isOnlineMultiplayer, gameState.currentPlayer != MultiplayerManager.shared.currentPlayerColor {
            updateLiveActivity(destinationPosition: destinationPosition)
        }

        // Animate the move
        if let pieceNode = findPieceNode(at: startPosition) {
            if let destinationHexagon = self.hexagonsByName[destinationPosition] {
                if let parent = pieceNode.parent {
                    let destinationPoint = parent.convert(destinationHexagon.position, from: self)
                    let slideAction = SKAction.move(to: destinationPoint, duration: 0.25)
                    beginAnimationActivity()
                    // See cpuMakeMove for why this uses the action's real completion instead of a
                    // fixed wall-clock delay, and why updateGameState is deferred one more turn.
                    pieceNode.run(slideAction) { [weak self] in
                        guard let self = self else { return }
                        self.endAnimationActivity()
                        Task { @MainActor [weak self] in
                            guard let self = self else { return }
                            self.updateGameState(with: pieceNode, at: destinationPosition, promotionPiece: promotionPiece)
                        }
                    }
                }
            } else {
                print("Error: Destination hexagon not found for \(destinationPosition)")
            }
        } else {
            print("Error: Piece node not found at \(startPosition)")
        }
        
        let (_, gameStatus) = gameState.isGameOver() //replace _ with isGameOver

        updateGameStatusUI(gameStatus: gameStatus)
    }

    // Builds the "[opponent] moved to/captured [tile/piece at tile]" text for the
    // Live Activity, using board state as it was just before this move is applied.
    private func updateLiveActivity(destinationPosition: String) {
        let destColumnLetter = destinationPosition.prefix(1)
        let destRowIndexString = destinationPosition.dropFirst()

        var capturedPieceType: String? = nil
        if let destColIndex = hexColumnIndex(for: destColumnLetter),
           let destRowIndex = Int(destRowIndexString) {
            capturedPieceType = gameState[destColIndex, destRowIndex - 1]?.type
        }

        let opponentName = MultiplayerManager.shared.opponentName
        let moveDescription: String
        if let capturedPieceType {
            moveDescription = String(
                format: NSLocalizedString("%@ captured %@ at %@", comment: "Live Activity move text: {opponent} captured {piece} at {tile}"),
                opponentName, PieceNames.localized(capturedPieceType), destinationPosition
            )
        } else {
            moveDescription = String(
                format: NSLocalizedString("%@ moved to %@", comment: "Live Activity move text: {opponent} moved to {tile}"),
                opponentName, destinationPosition
            )
        }

        LiveActivityManager.update(moveDescription: moveDescription)
    }


    func updateGameStatusUI(gameStatus: String) { //should maybe seperate update game status with end of game achievement status
        
        //MARK: display whose turn it is
        if isOnlineMultiplayer { //can maybe be refactored out to a different function
            if gameState.currentPlayer == MultiplayerManager.shared.currentPlayerColor {
                whiteStatusTextMiniUpdater?(NSLocalizedString("Your turn", comment: ""))
                
            } else {
                whiteStatusTextMiniUpdater?(NSLocalizedString("Waiting for opponent", comment: "Waiting text in iMessage"))
            }
        }
        
        //MARK: highlight any pieces in check
        if gameStatus.starts(with: "check") {
            if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "check", fileType: "caf")}
            HapticManager.playNotification(type: .warning)
            // Extract positions after "check by " and highlight checking pieces
            let checkPositionsString = gameStatus.replacingOccurrences(of: "check by ", with: "")
            let checkPositions = checkPositionsString.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            
            highlightCheckStatus(for: checkPositions)
        } else {
            clearCheckHighlights()
        }
    }
    
    var boardIsRotated: Bool = false // This will track if the board is rotated by 180 degrees
    
    func rotateBoard() {
        guard let view = self.view else {
            print("View is nil, can't rotate board")
            return
        }

        boardIsRotated.toggle()
        #if canImport(UIKit)
        UIView.animate(withDuration: 0.5) {
            view.transform = view.transform.rotated(by: .pi)
        }
        #elseif os(macOS)
        // NSView has no UIView-style `.transform`; rotate its backing CALayer instead, animating
        // the visible presentation with an explicit CABasicAnimation since layer-backed NSViews
        // don't implicitly animate direct layer property changes the way UIView.animate does.
        view.wantsLayer = true
        guard let layer = view.layer else { return }
        let fromTransform = layer.affineTransform()
        let toTransform = fromTransform.rotated(by: .pi)
        let animation = CABasicAnimation(keyPath: "transform")
        animation.fromValue = CATransform3DMakeAffineTransform(fromTransform)
        animation.toValue = CATransform3DMakeAffineTransform(toTransform)
        animation.duration = 0.5
        layer.add(animation, forKey: "rotateBoard")
        layer.setAffineTransform(toTransform)
        #endif
    }

    func rotateBoardImmediately() {
        guard let view = self.view else {
            print("View is nil, can't rotate board")
            return
        }

        boardIsRotated.toggle()
        // Set the transform directly without animation
        #if canImport(UIKit)
        view.transform = view.transform.rotated(by: .pi)
        #elseif os(macOS)
        view.wantsLayer = true
        view.layer?.setAffineTransform(view.layer!.affineTransform().rotated(by: .pi))
        #endif
    }
    
    /// Brings the board (and the pieces already placed on it) to the requested orientation without animating.
    /// Pieces placed while `boardIsRotated` is true are created upside down, so rotating the board and every
    /// piece together keeps them upright on screen.
    func setBoardRotatedImmediately(_ rotated: Bool) {
        guard boardIsRotated != rotated else { return }
        rotateBoardImmediately() //toggles boardIsRotated
        rotateAllPiecesImmediately()
    }
    
    func rotateAllPieces() {
        let rotateAction = SKAction.rotate(byAngle: .pi, duration: 0.5) // Rotate 180 degrees

        for node in children {
            if let hexagon = node as? HexagonNode {
                for pieceNode in hexagon.children {
                    if let pieceNode = pieceNode as? SKSpriteNode {
                        pieceNode.run(rotateAction)
                    }
                }
            }
        }
    }
    
    func rotateAllPiecesImmediately() {
        for node in children {
            if let hexagon = node as? HexagonNode {
                for pieceNode in hexagon.children {
                    if let pieceNode = pieceNode as? SKSpriteNode {
                        pieceNode.zRotation += .pi
                    }
                }
            }
        }
    }
    
    func presentPromotionOptions(completion: @escaping (String) -> Void) {
        #if canImport(UIKit)
        if let viewController = self.view?.window?.rootViewController {
            let promotionViewController = UIHostingController(rootView: PromotionWindow(completion: completion))
            promotionViewController.modalPresentationStyle = .overCurrentContext
            promotionViewController.view.backgroundColor = .clear
            viewController.present(promotionViewController, animated: true, completion: nil)
        }
        #elseif os(macOS)
        // No UIViewController.present(animated:completion:) equivalent on macOS; a sheet is the
        // idiomatic native-Mac modal presentation, and NSHostingController wires SwiftUI's
        // presentationMode.dismiss() (used in PromotionWindow) up to it automatically.
        if let hostViewController = self.view?.window?.contentViewController {
            let promotionViewController = NSHostingController(rootView: PromotionWindow(completion: completion))
            hostViewController.presentAsSheet(promotionViewController)
        }
        #endif
    }

    func presentGameOverOptions(winner: String, method: String, eloText: String, isDraw: Bool = false, completion: @escaping (String) -> Void) {
        #if canImport(UIKit)
        if let viewController = self.view?.window?.rootViewController {
            let presentBlock = {
                let gameOverViewController = UIHostingController(
                    rootView: GameOverWindow(winner: winner, method: method, isDraw: isDraw, isOnlineMultiplayer: self.isOnlineMultiplayer, eloText: eloText, completion: completion)
                )
                gameOverViewController.modalPresentationStyle = .overCurrentContext
                gameOverViewController.view.backgroundColor = .clear
                viewController.present(gameOverViewController, animated: true, completion: nil)
            }

            if viewController.presentedViewController != nil {
                viewController.dismiss(animated: true, completion: presentBlock)
            } else {
                presentBlock()
            }
        }
        #elseif os(macOS)
        if let hostViewController = self.view?.window?.contentViewController {
            let presentBlock = {
                let gameOverViewController = NSHostingController(
                    rootView: GameOverWindow(winner: winner, method: method, isDraw: isDraw, isOnlineMultiplayer: self.isOnlineMultiplayer, eloText: eloText, completion: completion)
                )
                hostViewController.presentAsSheet(gameOverViewController)
            }

            if let presented = hostViewController.presentedViewControllers, !presented.isEmpty {
                presented.forEach { hostViewController.dismiss($0) }
                presentBlock()
            } else {
                presentBlock()
            }
        }
        #endif
    }

    
    func findPieceNode(at hexagonName: String) -> SKSpriteNode? { //helper function for removing captured pieces in updateGameState
        if let hexagon = hexagonsByName[hexagonName],
           let pieceNode = hexagon.children.first as? SKSpriteNode {
            return pieceNode
        }
        return nil
    }
    
    func updatePieceNode(_ pieceNode: SKSpriteNode, from start: String, to destination: String) {
        // Remove the piece from its current parent
        pieceNode.removeFromParent()
        
        // Update the pieceNode's name to reflect its new position
        if let nameComponents = pieceNode.name?.split(separator: "_"), nameComponents.count == 3 {
            let color = String(nameComponents[1])
            let type = String(nameComponents[2])
            pieceNode.name = "\(destination)_\(color)_\(type)"
        }
        
        // Add the piece to the new hexagon
        if let destinationHexagon = hexagonsByName[destination] {
            destinationHexagon.addChild(pieceNode)
            pieceNode.position = CGPoint.zero // Reset position relative to the parent hexagon
        }
    }

    func resetEnPassant(for color: String) {
        guard let col = gameState.enPassantCol, let row = gameState.enPassantRow,
              gameState[col, row]?.color == color else { return }
        gameState[col, row]?.isEnPassantTarget = false
        gameState.enPassantCol = nil
        gameState.enPassantRow = nil
    }
  
    func printGameState() { //just for debugging
        print("********** CURRENT GAME STATE: **********")
        let columns = hexColumns
        
        for colIndex in 0..<GameState.columnSizes.count {
            for rowIndex in 0..<GameState.columnSizes[colIndex] {
                if let piece = gameState[colIndex, rowIndex] {
                    print("Piece at \(columns[colIndex])\(rowIndex + 1): \(piece.color) \(piece.type)")
                } else {
                    print("No piece at \(columns[colIndex])\(rowIndex + 1)")
                }
            }
        }
    }
    
    deinit { //(upon memory deninitialization of the GameScene (i actually have no idea when this triggers)
        stopPondering() // let any in-flight background ponder loop stop rather than run forever
        if isOnlineMultiplayer {
            Task { @MainActor in
                MultiplayerManager.shared.stopListening()
                LiveActivityManager.end()
            }
        }
    }
    
}

extension SKColor {
    convenience init(hex: String) {
        let hexString: String = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        let scanner = Scanner(string: hexString)
        
        if hexString.hasPrefix("#") {
            scanner.currentIndex = hexString.index(after: hexString.startIndex)
        }
        
        var color: UInt64 = 0
        scanner.scanHexInt64(&color)
        
        let mask = 0x000000FF
        let r = Int(color >> 16) & mask
        let g = Int(color >> 8) & mask
        let b = Int(color) & mask
        
        let red   = CGFloat(r) / 255.0
        let green = CGFloat(g) / 255.0
        let blue  = CGFloat(b) / 255.0
        
        self.init(red: red, green: green, blue: blue, alpha: 1.0)
    }
}


class HexagonNode: SKShapeNode {
    
    static func createHexagonPath(size: CGFloat) -> CGPath {
        let path = CGMutablePath()
        let angle: CGFloat = .pi / 3
        for i in 0..<6 {
            let x = size * cos(angle * CGFloat(i))
            let y = size * sin(angle * CGFloat(i))
            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }
        path.closeSubpath()
        return path
    }

    init(size: CGFloat, color: SKColor) {
        super.init()
        self.path = HexagonNode.createHexagonPath(size: size)
        self.fillColor = color
        self.strokeColor = color
        self.lineWidth = 0
    }

    // Reuses a path computed once by the caller instead of recomputing the same
    // hexagon geometry (cos/sin per vertex) for every tile on the board.
    init(sharedPath: CGPath, color: SKColor) {
        super.init()
        self.path = sharedPath
        self.fillColor = color
        self.strokeColor = color
        self.lineWidth = 0
    }
    
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    func addPieceImage(named imageName: String, identifier: String, isBoardRotated: Bool) {
        let texture = SKTexture(imageNamed: imageName)
        let pieceNode = SKSpriteNode(texture: texture)
        pieceNode.name = identifier
        
        let hexWidth = self.frame.size.width * 0.85// - lineWidth //need to subtract linewidth if you change the linewidth of the PARENT hexagon, fixed with glowOverlay
        pieceNode.size = CGSize(width: hexWidth, height: hexWidth)
        //print(pieceNode.size)
        pieceNode.position = CGPoint(x: 0, y: 0)
        pieceNode.zPosition = 2
        
        if isBoardRotated {
            pieceNode.zRotation = .pi
        }
        self.addChild(pieceNode)
    }
}
