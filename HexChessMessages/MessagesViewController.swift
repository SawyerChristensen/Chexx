//
//  MessagesViewController.swift
//  HexChessMessages
//
//  Created by Sawyer Christensen on 8/23/25.
//

import UIKit
import HexChessKit
import HexChessUI
import Messages
import SwiftUI
import SpriteKit

//notes: there should be two game-creating menus, compact, and expanded for ipad
//the device should be defaulting to these two menus if it is not continuing a game save (from opening a bubble)

//project-wide variables:
weak var currentGameScene: MessagesGameScene?

// Was a local `enum PlayerColor: String { case white, black }` — the same idea as the shared
// PieceColor, which Phase 2 made available to this target. One enum for one concept.
var localPlayerColor: PieceColor?
var blackPlayerID: String?

var isGameOver: Bool = false //not used yet

// Tracks whether the extension's view is mid activation/presentation-style transition, so a move
// update can be held back and animated only once the view has fully settled on screen — instead of
// animating while it's still scrolling/being presented. Counted (not a plain bool) since
// willBecomeActive/didBecomeActive and willTransition/didTransition pairs can overlap.
private var inFlightPresentationTransitions = 0
private var viewSettledContinuations: [CheckedContinuation<Void, Never>] = []

func markViewPresentationUnsettled() {
    inFlightPresentationTransitions += 1
}

func markViewPresentationSettled() {
    inFlightPresentationTransitions = max(0, inFlightPresentationTransitions - 1)
    guard inFlightPresentationTransitions == 0 else { return }
    let waiting = viewSettledContinuations
    viewSettledContinuations.removeAll()
    waiting.forEach { $0.resume() }
}

func waitUntilViewPresentationSettled() async {
    guard inFlightPresentationTransitions > 0 else { return }
    await withCheckedContinuation { continuation in
        viewSettledContinuations.append(continuation)
    }
}

var latestHexPGN: [UInt8]? {
    didSet {
        guard latestHexPGN != oldValue else { return } //oldValue is a value provided by Swift
        if let scene = currentGameScene, let hexPgn = latestHexPGN { //if scene already valid, animate the new move once the view is fully on screen
            Task {
                await waitUntilViewPresentationSettled()
                await scene.animateMove(hexPgn: hexPgn)
            }
        }
    }
}

class MessagesViewController: MSMessagesAppViewController {
    
    private var menuViewModel: MenuViewModel?
    private var activeGamePGN: [UInt8]?
    private var transcriptHeight: CGFloat = 200 //fallback until the transcript bubble measures itself

    override func viewDidLoad() {
        super.viewDidLoad()
    }

    override func contentSizeThatFits(_ size: CGSize) -> CGSize { //only asked within a transcript instance
        return CGSize(width: size.width, height: transcriptHeight)
    }
    
    // MARK: - Conversation Handling
    override func willBecomeActive(with conversation: MSConversation) {
        //print("willBecomeActive")
        // A transcript instance is built for every bubble and must never touch the game globals
        guard presentationStyle != .transcript else {
            super.willBecomeActive(with: conversation)
            if let message = conversation.selectedMessage,
               let state = transcriptState(for: message, in: conversation) {
                presentTranscriptView(state)
            }
            return
        }
        markViewPresentationUnsettled()
        super.willBecomeActive(with: conversation)

        if let selectedMessage = conversation.selectedMessage,
           let moves = decodeMoves(from: selectedMessage, in: conversation) {
            // A message bubble was tapped
            latestHexPGN = moves
        } else {
            // The app was opened from the app drawer
            latestHexPGN = nil
        }
    }

    override func didBecomeActive(with conversation: MSConversation) {
        //print("didBecomeActive")
        super.didBecomeActive(with: conversation)
        guard presentationStyle != .transcript else { return }
        markViewPresentationSettled()
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) { //note: we need to make sure that this does NOT fire when the message is sent, it could result in applyHexPGN being called after the most recent move, which shouldnt happen
        //this is for when you tap on a sent game bubble when the menu is open
        //print("didSelect")
        guard presentationStyle != .transcript else { return }
        guard let moves = decodeMoves(from: message, in: conversation) else { return }
        latestHexPGN = moves
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        //print("willTransition")
        guard presentationStyle != .transcript else { return super.willTransition(to: presentationStyle) }
        markViewPresentationUnsettled()
        super.willTransition(to: presentationStyle)
        #if DEBUG
        // The board trial stays up while the window resizes: that is what it is there to measure.
        if children.first is UIHostingController<BoardPlayground> { return }
        #endif
        guard let conversation = activeConversation else { return } //the paired didTransition still fires and settles this

        // The menu is compact (iPhone), we do not have a game loaded, so the user is expanding the menu
        if latestHexPGN == nil && children.first is UIHostingController<MessagesMainMenuView> {
            withAnimation(.easeInOut(duration: 0.3)) {
                menuViewModel?.presentationStyle = presentationStyle }
            return //exit early to skip presenting the menu view again later. we want a transition! didTransition still fires to mark settled.
        }

        if presentationStyle == .expanded && latestHexPGN != nil {
            presentGameController() //there is a game loaded, and we're switching to game view
        } else { //there is either no game loaded, or we are switching to the compact view
            presentMenuController(for: presentationStyle, with: conversation)
        }
    }

    override func didTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        //print("didTransition")
        super.didTransition(to: presentationStyle)
        guard self.presentationStyle != .transcript else { return }
        markViewPresentationSettled()
    }

    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        //print("didReceive")
        guard presentationStyle != .transcript else { return }
        guard let moves = decodeMoves(from: message, in: conversation) else { return }
        latestHexPGN = moves
    }
    
    // MARK: - Helper functions
    private func presentMenuController(for presentationStyle: MSMessagesAppPresentationStyle, with conversation: MSConversation) {
        let viewModel = MenuViewModel(presentationStyle: presentationStyle)
        self.menuViewModel = viewModel
        
        var menuView = MessagesMainMenuView(viewModel: viewModel) { [weak self] in
            self?.createGame(conversation: conversation)
        }
        #if DEBUG
        menuView.onBoardTrial = { [weak self] in self?.presentBoardTrial() }
        #endif

        presentView(UIHostingController(rootView: menuView))
    }

    #if DEBUG
    /// Debug builds only: the new SwiftUI board, which shows its own memory use, so it can be
    /// watched while the window resizes. Close the extension to get back to the menu.
    private func presentBoardTrial() {
        requestPresentationStyle(.expanded)
        presentView(UIHostingController(rootView: BoardPlayground()))
    }
    #endif
    
    private func presentGameController() {
        //print("presentGameController")
        //removeAllChildViewControllers()
        let gameView = MessagesGameView(delegate: self)
        let gameController = UIHostingController(rootView: gameView)
        
        presentView(gameController)
    }
    
    private func presentTranscriptView(_ state: MessagesTranscriptState) {
        let transcriptView = MessagesTranscriptView(
            state: state,
            onHeightChange: { [weak self] height in self?.transcriptHeight = height },
            onTap: { [weak self] in self?.requestPresentationStyle(.expanded) }
        )
        presentView(UIHostingController(rootView: transcriptView))
    }

    /// Reads a bubble's state from its URL alone, worded for the viewer. Deliberately does not go
    /// through `decodeMoves`, which assigns the game globals.
    private func transcriptState(for message: MSMessage, in conversation: MSConversation) -> MessagesTranscriptState? {
        guard let url = message.url,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let pgnString = items.first(where: { $0.name == "hexPgn" })?.value,
              let pgn = Data(base64Encoded: pgnString)
        else { return nil }

        let isFromMe = !conversation.remoteParticipantIdentifiers.contains(message.senderParticipantIdentifier)
        if pgn.isEmpty { return .invite(isFromMe: isFromMe) }

        let movesMade = max(0, (pgn.count - 1) / 2) //same layout as GameState.turnCount
        let nextColor: PieceColor = movesMade % 2 == 0 ? .white : .black
        if items.contains(where: { $0.name == "over" }) {
            return .gameOver(winnerColor: nextColor.opponent, iWon: isFromMe) //the sender made the game-ending move
        }
        return .turn(nextColor: nextColor, isMyTurn: !isFromMe)
    }

    private func presentView(_ viewController: UIViewController) {
        //dismiss any pop-up (like the promotion window) that might be open
        dismiss(animated: false) { [weak self] in
            guard let self = self else { return }
            
            //remove all existing child view controllers
            for child in self.children {
                child.willMove(toParent: nil)
                child.view.removeFromSuperview()
                child.removeFromParent()
            }
            
            //add the new view controller
            self.addChild(viewController)
            viewController.view.frame = self.view.bounds
            viewController.view.translatesAutoresizingMaskIntoConstraints = false
            self.view.addSubview(viewController.view)
            
            NSLayoutConstraint.activate([
                viewController.view.topAnchor.constraint(equalTo: self.view.topAnchor),
                viewController.view.bottomAnchor.constraint(equalTo: self.view.bottomAnchor),
                viewController.view.leadingAnchor.constraint(equalTo: self.view.leadingAnchor),
                viewController.view.trailingAnchor.constraint(equalTo: self.view.trailingAnchor)
            ])
            
            viewController.didMove(toParent: self)
        }
    }
    
    private func removeAllChildViewControllers() {
        //print("cleaning scene...")
        for child in children {
            child.willMove(toParent: nil)
            child.view.removeFromSuperview()
            child.removeFromParent()
        }
    }
    
    //when the user presses "start game" from main menu, create a game state and load it into the chat
    private func createGame(conversation: MSConversation) {
        //print("createGame")
        let session = MSSession()
        let message = MSMessage(session: session)
        let layout = MSMessageTemplateLayout()
    
        if let boardImage = UIImage(named: "iMessageGameInvite") {
            layout.image = boardImage
        }
        layout.caption = NSLocalizedString("Let's Play Hex Chess!", comment: "iMessage layout text")
        message.layout = MSMessageLiveLayout(alternateLayout: layout)
        message.summaryText = NSLocalizedString("Let's Play Hex Chess!", comment: "1st iMessage summary text")
        
        let hexPgn: [UInt8] = []
        let hexPgnData = Data(hexPgn)
        let hexPgnString = hexPgnData.base64EncodedString()
        
        let blackID = conversation.localParticipantIdentifier.uuidString

        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "hexPgn", value: hexPgnString),
            URLQueryItem(name: "blackPlayerID", value: blackID)
        ]
        message.url = components.url
       
        conversation.insert(message) { error in
            if let error = error {
                print("Error inserting message: \(error.localizedDescription)")
            }
        }
    }
    
    private func decodeMoves(from message: MSMessage, in conversation: MSConversation) -> [UInt8]? { //also assigns local player color!
        guard let url = message.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let hexPgnString = components.queryItems?.first(where: { $0.name == "hexPgn" })?.value,
              let data = Data(base64Encoded: hexPgnString)
        else {
            print("⚠️ Failed to decode HexPgn from message.")
            return nil
        }
        
        if blackPlayerID == nil {
            if let blackIDFromMessage = components.queryItems?.first(where: { $0.name == "blackPlayerID" })?.value {
                blackPlayerID = blackIDFromMessage
            }
        }
        
        let myID = conversation.localParticipantIdentifier.uuidString
        localPlayerColor = (myID == blackPlayerID) ? .black : .white

        let hexPgn = [UInt8](data) // convert Data to [UInt8]
        return hexPgn
    }
}

extension MessagesViewController: GameSceneDelegate {
    func autoSend(_ scene: MessagesGameScene, updatedHexPGN hexPgn: [UInt8],currentTurn: PieceColor, moveSummary: String) {
        //print("autoSend move")
        let message = encodeMoves(hexPgn: hexPgn, currentTurn: currentTurn, moveSummary: moveSummary)

        activeConversation?.send(message, completionHandler: { error in
            if let error = error {
                print("Failed to send move: \(error)")
            }
        })
    }
    
    private func encodeMoves(hexPgn: [UInt8], currentTurn: PieceColor, moveSummary: String) -> MSMessage {//we could also make it so that currentTurn does not have to be passed in, and we instead read who the current player is by their IDs, but this works as well
        let session = activeConversation?.selectedMessage?.session ?? MSSession()
        let message = MSMessage(session: session)
        let layout = MSMessageTemplateLayout()
        
        if !isGameOver { //game is not over. it is somebody's turn
            if currentTurn == .white {
                layout.image = UIImage(named: "whiteToMove")
                layout.caption = NSLocalizedString("Hex Chess – white's turn!", comment: "iMessage caption")
            } else { //black to move
                layout.image = UIImage(named: "blackToMove")
                layout.caption = NSLocalizedString("Hex Chess – black's turn!", comment: "iMessage caption")
            }
        } else { //game over! somebody won!
            if currentTurn == .white { //because black won last turn
                layout.image = UIImage(named: "blackWon")
            } else {
                layout.image = UIImage(named: "whiteWon")
            }
            layout.caption = NSLocalizedString("I won in Hex Chess!", comment: "iMessage caption")
        }
        
        message.layout = MSMessageLiveLayout(alternateLayout: layout)
        message.summaryText = moveSummary
        
        //encoding HexPGN...
        let hexPgnData = Data(hexPgn)
        let hexPgnString = hexPgnData.base64EncodedString()

        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "hexPgn", value: hexPgnString),
            URLQueryItem(name: "blackPlayerID", value: blackPlayerID)
        ]
        if isGameOver { //lets the transcript bubble word the ending for each viewer
            components.queryItems?.append(URLQueryItem(name: "over", value: "1"))
        }
        message.url = components.url

        return message
    }
    
    func requestRematch() {
        guard let conversation = activeConversation else { return }
        createGame(conversation: conversation)
        self.dismiss()
        removeAllChildViewControllers()
        self.requestPresentationStyle(.compact)
    }
}
