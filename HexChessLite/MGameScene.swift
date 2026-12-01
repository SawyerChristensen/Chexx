//
//  MessagesGameScene.swift
//  Chexx
//
//  Created by Sawyer Christensen on 8/29/25.
//

import SpriteKit
import UIKit //this and extensionUIColor could maybe be put in another file later. All this is is changing the tile color to a UIColor instance to be compatible with the HexagonNode class
import SwiftUI

protocol GameSceneDelegate: AnyObject {
    func autoSend(_ scene: MessagesGameScene, updatedHexPGN hexPgn: [UInt8], currentTurn: PieceColor, moveSummary: String)
    func requestRematch()
}

class MessagesGameScene: SKScene {
    @AppStorage("highlightEnabled") private var highlightEnabled = true
    @AppStorage("soundEffectsEnabled") private var soundEffectsEnabled = true
    @AppStorage("lowMotionEnabled") private var lowMotionEnabled = false
    
    let audioManager = AudioManager()
    
    var gameState: GameState!
    weak var gameDelegate: GameSceneDelegate? //to send the new gamestate through imessage
    
    var hexagonSize: CGFloat = 50 //reset later when screen size is found
    // Colors for hexagon tiles (could be customized or adjusted based on settings)
    let light = UIColor(hex: "#ffce9e")
    let grey = UIColor(hex: "#e8ab6f")
    let dark = UIColor(hex: "#d18b47")

    var selectedPiece: SKSpriteNode?
    var originalPosition: CGPoint?
    var originalHexagonName: String?
    var validMoves: [Square] = []
    //var fiftyMoveRule = 0 // Still need to implement
    
    var redStatusTextUpdater: ((String) -> Void)?
    var turnStateUpdater: ((_ isLocalPlayersTurn: Bool) -> Void)? //what notifies GameView of the turn changing

    // Number of currently-running piece slides / wobble / highlight-pulse animations.
    // MessagesGameView observes this (via animationActivityUpdater) to raise the SKView's frame
    // rate only while something is actually animating, and drop back down when idle.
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

    override init(size: CGSize) {
        super.init(size: size)
    }

    // Required initializer for loading from a storyboard or nib
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func sceneDidLoad() {
        super.sceneDidLoad()
        
        //print(gameState?)
        
        gameState = GameState()
        
        anchorPoint = CGPoint(x: 0.5, y: 0.5) //centers the scene
        
        hexagonSize = min(self.size.width, self.size.height) * 0.055 // 5.5% of minimum screen dimension
        
        //print("GameScene game state: \(gameState.HexPgn)")
        
        generateHexTiles(radius: hexagonSize, scene: self)
        
        placePieces(scene: self, gameState: gameState)
    }
    
    override func didMove(to view: SKView) {
        super.didMove(to: view)
        currentGameScene = self //register this scene as active globally

        //if a global latest state already exists, apply it immediately
        if let latest = latestHexPGN {
            let needsAnimation = loadBoard(latest) //Sync the board state (Instant)
            
            if localPlayerColor == .black { //Rotate (Instant)
                rotateBoardImmediately()
                rotateAllPiecesImmediately()
            }
            
            if needsAnimation { //Schedule the animation, once the view has fully finished presenting/transitioning onto screen
                Task {
                    await waitUntilViewPresentationSettled()
                    await animateMove(hexPgn: latest)
                }
            }
        }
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
        let directions: [(String, Direction, UIColor)] = [ //every hexagons name is SEPERATE from the gamestate data structure. every hexagons string address should remain a string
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
        }
        
        // Add all hexagons to the scene
        //for hexagon in hexagons {
        //    scene.addChild(hexagon)
        //}
    }
    
    func placePieces(scene: SKScene, gameState: GameState? = nil) { // O(1) per tile: GameState's subscript is a flat array lookup, so this loop is O(tileCount)
        let columns = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "k", "l"]
        let state = gameState ?? GameState()

        for colIndex in 0..<GameState.columnSizes.count {
            for rowIndex in 0..<GameState.columnSizes[colIndex] {
                if let piece = state[colIndex, rowIndex] {
                    let position = "\(columns[colIndex])\(rowIndex + 1)"
                    let identifier = "\(position)_\(piece.color)_\(piece.type)"
                    if let hexagon = scene.childNode(withName: position) as? HexagonNode {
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
               pieceDetails.count > 1, // Ensure there is a color component
               let pieceColor = PieceColor(rawValue: String(pieceDetails[1])) {

                if (pieceColor == gameState.currentPlayer) && pieceColor == localPlayerColor && !isGameOver {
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
            if let destination = nearestHexagon.name.flatMap(Square.init(algebraic:)), validMoves.contains(destination) { // Valid destination
                updateGameState(with: selectedPiece, at: nearestHexagon.name)
                selectedPiece.position = parent.convert(nearestHexagon.position, from: self)
                HapticManager.playImpact(style: .medium)
                
            } else if nearestHexagon.name == originalHexagonName { // Destination is original tile (the user tapped on the piece, do not deselect)
                selectedPiece.position = originalPosition!
                return
                
            } else { // Tile is not a valid destination...
                selectedPiece.position = originalPosition!
                HapticManager.playNotification(type: .error)
            }
        } else { // Off the board
            selectedPiece.position = originalPosition!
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
            guard let square = Square(algebraic: String(pieceDetails[0])),
                  let color = PieceColor(rawValue: String(pieceDetails[1])),
                  let type = PieceType(rawValue: String(pieceDetails[2])) else { return }

            validMoves = MoveGenerator.validMoves(for: color, type: type, at: square, in: &gameState)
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
            selectedPiece.position = originalPosition!
            selectedPiece.setScale(1.0)
            self.selectedPiece = nil
            originalHexagonName = nil
            clearValidMoveHighlights()
        }
    }
    
    func highlightValidMoves(_ validMoves: [Square]) {
        guard highlightEnabled else { return }

        if !validMoves.isEmpty && !areValidMoveHighlightsActive {
            areValidMoveHighlightsActive = true
            beginAnimationActivity()
        }

        for square in validMoves {
            if let hexagon = childNode(withName: square.algebraic) as? HexagonNode {
                let glowOverlay = SKShapeNode(path: hexagon.path!)
                glowOverlay.fillColor = UIColor.yellow.withAlphaComponent(0.3)
                glowOverlay.strokeColor = UIColor.yellow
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
        if !positions.isEmpty && !areCheckHighlightsActive {
            areCheckHighlightsActive = true
            beginAnimationActivity()
        }

        for position in positions {
            highlightCheckingPiece(at: position)
        }
    }
    
    func highlightCheckingPiece(at position: String) {
        if let hexagon = childNode(withName: position) as? HexagonNode {
            let glowOverlay = SKShapeNode(path: hexagon.path!)
            glowOverlay.fillColor = UIColor.red.withAlphaComponent(0.3)
            glowOverlay.strokeColor = UIColor.red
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
        redStatusTextUpdater?("")
        if areCheckHighlightsActive {
            areCheckHighlightsActive = false
            endAnimationActivity()
        }
    }

    func findNearestHexagon(to position: CGPoint) -> HexagonNode? { //o(n) time, calcualtes distance between EVERY hexagon on the board EVERY tap. can probably use a hash map to speed this up
        var closestHexagon: HexagonNode?
        var minDistance = CGFloat.greatestFiniteMagnitude
        for node in children {
            if let hexagon = node as? HexagonNode {
                let distance = hypot(hexagon.position.x - position.x, hexagon.position.y - position.y)
                if distance < minDistance {
                    minDistance = distance
                    closestHexagon = hexagon
                }
            }
        }
        // Check if the closest hexagon is within the size of a hexagon
        if minDistance <= hexagonSize {
            return closestHexagon
        } else {
            return nil
        }
    }
    
    func updateGameState(with pieceNode: SKSpriteNode, at hexagonName: String?, promotionPiece: Piece? = nil, applyingUpdate: Bool = false) { //still need to implement game status such as "ongoing" or "ended"
        
        clearCheckHighlights() //this should also clear any status messages
        
        guard let hexagonName = hexagonName else {
            print("Hexagon name is nil")
            return
        }
        
        let columns = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "k", "l"]
        let columnLetter = hexagonName.prefix(1)
        let rowIndexString = hexagonName.dropFirst()
        
        guard let colIndex = columns.firstIndex(of: String(columnLetter)),
              var rowIndex = Int(rowIndexString) else { return }
        rowIndex = rowIndex - 1 //rowIndex is originally not 0 indexed, have to - 1
        
        // Check if pieceNode.name is not nil and split it to find original position
        guard let pieceDetails = pieceNode.name?.split(separator: "_"),
            pieceDetails.count == 3 else {
            print("Invalid piece identifier")
            return
        }
        
        let originalPosition = String(pieceDetails[0])
        guard let originalColIndex = columns.firstIndex(of: String(originalPosition.first!)),
              var originalRowIndex = Int(String(originalPosition.dropFirst())) else {
            print("Invalid original position")
            return
        }
        
        originalRowIndex = originalRowIndex - 1 //originalRowIndex is originally not 0 indexed, have to - 1)
        
        // Get piece details from identifier
        guard let color = PieceColor(rawValue: String(pieceDetails[1])),
              var type = PieceType(rawValue: String(pieceDetails[2])) else {
            print("Invalid piece identifier")
            return
        } // type would be let, but is var just in case of pawn promotion. that is the *only* time type should change
        
        
        // Ensure the move is made by the current player (touchDown should catch this first!)
        guard color == gameState.currentPlayer else {
            print("It's not \(color)'s turn")
            return
        }
        
        //print("Moving \(color) \(type) from \(originalPosition) to \(hexagonName)")
/*
        if type == .pawn {
            fiftyMoveRule = 0
        }
*/
        //********** CAPTURING ********** //
        if gameState[colIndex, rowIndex] != nil {
            
            //remove the piecenode at the designation hexagon, note this is different than updating the board state, but we take care of that later
            if let capturedPieceNode = findPieceNode(at: hexagonName) { //of type SKSpriteNode
                capturedPieceNode.removeFromParent()
            }
            //fiftyMoveRule = 0
        }
            //Capturing logic for En Passant
            if color == .white && type == .pawn && gameState[colIndex, rowIndex - 1]?.isEnPassantTarget == true {
                if let capturedPieceNode = findPieceNode(at: "\(columnLetter)\(rowIndex)") { //un-zero index it for addressing hexagons
                    capturedPieceNode.removeFromParent()
                    gameState[colIndex, rowIndex - 1] = nil
                    //fiftyMoveRule = 0
                }
            }
            if color == .black && type == .pawn && gameState[colIndex, rowIndex + 1]?.isEnPassantTarget == true {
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
                case .queen:  return 91
                case .rook:   return 92
                case .bishop: return 93
                case .knight: return 94
                default:       return 0
                }
            }()
            
            // Finalize the move directly
            finalizeMove(pieceNode, color, type, originalPosition, hexagonName,
                         originalColIndex, originalRowIndex, colIndex, rowIndex,
                         promotionOffsetInt: promotionOffsetInt, applyingUpdate: applyingUpdate)
            return
        }
        else {
            // ********** EXISTING PROMOTION LOGIC (HUMAN/CPU) **********
            if (color == .white && type == .pawn && rowIndex == gameState.rowCount(forCol: colIndex) - 1)
                || (color == .black && type == .pawn && rowIndex == 0) {
                // Show user promotion options
                presentPromotionOptions { newType in
                    var promotionOffsetInt: UInt8 = 0
                    switch newType {
                    case .queen:  promotionOffsetInt = 91
                    case .rook:   promotionOffsetInt = 92
                    case .bishop: promotionOffsetInt = 93
                    case .knight: promotionOffsetInt = 94
                    default:       break
                    }
                    // Then finalize move with user’s chosen promotion
                    //why does this need self specifically?
                    self.finalizeMove(pieceNode, color, newType, originalPosition, hexagonName,
                                 originalColIndex, originalRowIndex, colIndex, rowIndex,
                                 promotionOffsetInt: promotionOffsetInt, applyingUpdate: applyingUpdate)
                }
            return
            }
        }
        
        // ********** NORMAL (NON-PROMOTION) CASE **********
        finalizeMove(pieceNode, color, type, originalPosition, hexagonName,
                     originalColIndex, originalRowIndex, colIndex, rowIndex,
                     promotionOffsetInt: 0, applyingUpdate: applyingUpdate)
    }

    func finalizeMove(_ pieceNode: SKSpriteNode, _ color: PieceColor, _ type: PieceType, _ originalPosition: String, _ hexagonName: String, _ originalColIndex: Int, _ originalRowIndex: Int, _ colIndex: Int, _ rowIndex: Int, promotionOffsetInt: UInt8, applyingUpdate: Bool) {
        
        let columns = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "k", "l"] //jesus christ columns is defined in like every single function
        
        //MARK: - Move the piece
        //maybe use gamestate.movepiece function? rn this works
        gameState[originalColIndex, originalRowIndex] = nil
        gameState[colIndex, rowIndex] = Piece(color: gameState.currentPlayer, type: type, hasMoved: true)
        
        gameState.addMoveToHexPgn(from: Square(col: originalColIndex, row: originalRowIndex),
                                  to: Square(col: colIndex, row: rowIndex),
                                  promotionOffset: promotionOffsetInt)
        //print("updated hexpgn:", gameState.HexPgn)
        
        if type == .king {
            //print("updating king position from", from, "to", to)
            if color == .white {
                gameState.whiteKingPosition = Square(col: colIndex, row: rowIndex)
            } else if color == .black {
                gameState.blackKingPosition = Square(col: colIndex, row: rowIndex)
            }
        }
        if soundEffectsEnabled {audioManager.playSoundEffect(fileName: "piece_move", fileType: "caf")}
        
        if type == .pawn && (abs(rowIndex - originalRowIndex) == 2) {
            gameState[colIndex, rowIndex] = Piece(color: gameState.currentPlayer, type: type, hasMoved: true, isEnPassantTarget: true)
            gameState.enPassantSquare = Square(col: colIndex, row: rowIndex)
        }
        
        pieceNode.name = "\(hexagonName)_\(gameState.currentPlayer.rawValue)_\(type.rawValue)"//do we really need this??
        pieceNode.removeFromParent()
        
        let newHexagonParent = childNode(withName: hexagonName) as? HexagonNode
        newHexagonParent?.addPieceImage(named: "\(gameState.currentPlayer.rawValue)_\(type.rawValue)", identifier: pieceNode.name!, isBoardRotated: boardIsRotated)
        
        let opponentColor = gameState.currentPlayer.opponent
        
        //fiftyMoveRule += 1 //still need to implement. should probably be apart of gamestate
        
        gameState.currentPlayer = opponentColor
        resetEnPassant(for: gameState.currentPlayer)
        
        // MARK: - Is the game over now?
        let (theGameIsOver, gameStatus) = gameState.isGameOver()
        
        if theGameIsOver {
            // A draw is not a win. (Note this still counts a *loss* as a win — pre-existing, and
            // left alone here rather than changed as a side effect of adding draw rules.)
            let endedInADraw = gameStatus == "fiftyMoveRule" || gameStatus == "threefoldRepetition"
            if !applyingUpdate && !endedInADraw { //you just won the game! (could also check this by comparing winnerColor & localPlayerColor)
                WinTracker.shared.incrementWins()
                HapticManager.playNotification(type: .success)
            }
            
            let winnerColor = gameState.currentPlayer.opponent //opposite of current
            
            switch gameStatus {
                
                case "checkmate":
                
                    self.presentGameOverOptions(winner: winnerColor, method: "Checkmate") { action in
                        switch action {
                        case "viewBoard":
                            print("user decided to view the board")
                        case "rematch":
                            self.gameDelegate?.requestRematch()
                        default:
                            break
                        }
                    }
                    //redStatusTextUpdater?("Checkmate!")
                
                case "stalemate":
                    self.presentGameOverOptions(winner: winnerColor, method: "Stalemate") { action in
                        switch action {
                        case "viewBoard":
                            print("user decided to view the board")
                        case "rematch":
                            self.gameDelegate?.requestRematch()
                        default:
                            break
                        }
                    }
                    //redStatusTextUpdater?("Stalemate!")
                
                case "fiftyMoveRule", "threefoldRepetition":
                    self.presentGameOverOptions(
                        winner: nil,
                        method: gameStatus == "fiftyMoveRule" ? "Fifty-Move Rule" : "Threefold Repetition",
                        isDraw: true
                    ) { action in
                        switch action {
                        case "viewBoard":
                            print("user decided to view the board")
                        case "rematch":
                            self.gameDelegate?.requestRematch()
                        default:
                            break
                        }
                    }

                default:
                    break //probably not needed
                }
            
            isGameOver = true
        }
        
        if !applyingUpdate { //game not over, and you dont want to bounce the update back!
            //print("Sending game state hexpgn:", gameState.HexPgn)
            let pieceName = PieceNames.localized(type)
            let summary = String(format: NSLocalizedString("%@ to %@", comment: "Move summary: {Piece name} to {board position}"), pieceName, hexagonName)
            gameDelegate?.autoSend(self, updatedHexPGN: gameState.HexPgn, currentTurn: gameState.currentPlayer, moveSummary: summary)
        }
        
        updateGameStatusUI(gameStatus: gameStatus)
    }
    
    func loadBoard(_ hexPgn: [UInt8]) -> Bool {
        // Exit early if hexPgn is unchanged or empty
        guard hexPgn != gameState.HexPgn, !hexPgn.isEmpty else {
            //print("Same hexPgn as stored, returning...")
            let (_, gameStatus) = gameState.isGameOver() //can replace _ with isGameOver
            updateGameStatusUI(gameStatus: gameStatus)
            return false
        }

        // Reconstruct the game when reentering
        if gameState.HexPgn.count == 1, hexPgn.count >= 2 {
            var shortened_hexPgn = hexPgn
            shortened_hexPgn.removeLast(2)
            gameState = gameState.HexPgnToGameState(pgn: shortened_hexPgn)
            removeAllPieces(scene: self)
            placePieces(scene: self, gameState: gameState)
            return true
        }
        
        return false
    }
    
    func animateMove(hexPgn: [UInt8]) async {
        guard hexPgn.count >= 2 else { return }

        // Extract the last move's start and destination
        let startIndex = hexPgn[hexPgn.count - 2]
        let destinationIndex = hexPgn[hexPgn.count - 1]

        // Resolve Promotion Logic
        var adjustedIndex: UInt8 = 0
        var promotionPiece: Piece? = nil

        if destinationIndex >= 91 {
            let totalMoves = (hexPgn.count - 1) / 2
            let isWhiteTurn = !(totalMoves % 2 == 0)
            
            promotionPiece = gameState.getPromotionPiece(for: isWhiteTurn ? (destinationIndex + 1) : destinationIndex)
            
            adjustedIndex = promotionPiece?.type.hexPgnPromotionOffset ?? 0
        }

        let startPosition = gameState.positionIntToString(index: startIndex)
        let destinationPosition = gameState.positionIntToString(index: destinationIndex - adjustedIndex)

        await withCheckedContinuation { continuation in
            guard let pieceNode = findPieceNode(at: startPosition),
                  let destinationHexagon = self.childNode(withName: destinationPosition) else {
                continuation.resume()
                return
            }

            let destinationPoint = pieceNode.parent!.convert(destinationHexagon.position, from: self)
            
            let slideAction = SKAction.move(to: destinationPoint, duration: 0.3)
            slideAction.timingMode = .easeInEaseOut // Makes the opponent move look more natural

            beginAnimationActivity()
            pieceNode.run(slideAction) { [weak self] in
                self?.updateGameState(with: pieceNode, at: destinationPosition, promotionPiece: promotionPiece, applyingUpdate: true)
                self?.endAnimationActivity()
                continuation.resume()
            }
        }
    }

    
    func updateGameStatusUI(gameStatus: String) {
        //print("updating game status")
        //update the iMessage UI depending on if its the local players color to move
        let isUsersTurn = (gameState.currentPlayer == localPlayerColor)
        turnStateUpdater?(isUsersTurn)
        
        if gameStatus.starts(with: "check") { //highlight any pieces in check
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
    
    var boardIsRotated: Bool = false

    func rotateBoardImmediately() {
        guard let view = self.view else {
            print("View is nil, can't rotate board")
            return
        }

        boardIsRotated.toggle()
        // Set the transform directly without animation
        view.transform = view.transform.rotated(by: .pi)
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
    
    func presentPromotionOptions(completion: @escaping (PieceType) -> Void) {
        if let viewController = self.view?.window?.rootViewController {
            let promotionViewController = UIHostingController(rootView: PromotionWindow(completion: completion))
            promotionViewController.modalPresentationStyle = .overCurrentContext
            promotionViewController.view.backgroundColor = .clear
            viewController.present(promotionViewController, animated: true, completion: nil)
        }
    }
    
    func presentGameOverOptions(winner: PieceColor?, method: String, isDraw: Bool = false, completion: @escaping (String) -> Void) {
        if let viewController = self.view?.window?.rootViewController {
            let presentBlock = {
                let gameOverViewController = UIHostingController(
                    rootView: MessagesGameOverWindow(winner: winner?.rawValue ?? "", method: method, isDraw: isDraw, completion: completion))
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
    }

    
    func findPieceNode(at hexagonName: String) -> SKSpriteNode? { //helper function for removing captured pieces in updateGameState
        if let hexagon = childNode(withName: hexagonName) as? HexagonNode,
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
        if let destinationHexagon = childNode(withName: destination) as? HexagonNode {
            destinationHexagon.addChild(pieceNode)
            pieceNode.position = CGPoint.zero // Reset position relative to the parent hexagon
        }
    }

    func resetEnPassant(for color: PieceColor) {
        guard let square = gameState.enPassantSquare,
              gameState[square]?.color == color else { return }
        gameState[square]?.isEnPassantTarget = false
        gameState.enPassantSquare = nil
    }
  
    /*func printGameState() { //just for debugging
        print("********** CURRENT GAME STATE: **********")
        let columns = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "k", "l"]
        
        for (colIndex, column) in gameState.board.enumerated() {
            for (rowIndex, piece) in column.enumerated() {
                if let piece = piece {
                    print("Piece at \(columns[colIndex])\(rowIndex + 1): \(piece.color) \(piece.type)")
                } else {
                    print("No piece at \(columns[colIndex])\(rowIndex + 1)")
                }
            }
        }
    }*/
    
    deinit {
        if currentGameScene === self {
            currentGameScene = nil
        }
    }
}

extension UIColor {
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
        let path = UIBezierPath()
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
        path.close()
        return path.cgPath
    }
    
    init(size: CGFloat, color: UIColor) {
        super.init()
        self.path = HexagonNode.createHexagonPath(size: size)
        self.fillColor = color
        self.strokeColor = color
        self.lineWidth = 0
    }

    // Reuses a path computed once by the caller instead of recomputing the same
    // hexagon geometry (cos/sin per vertex) for every tile on the board.
    init(sharedPath: CGPath, color: UIColor) {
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
