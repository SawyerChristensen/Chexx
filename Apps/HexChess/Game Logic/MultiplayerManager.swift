//
//  MultiplayerManager.swift
//  HexChess
//
//  Created by Sawyer Christensen on 11/17/24.
//

import Foundation
import HexChessKit
import SwiftUI
#if canImport(UIKit)
import UIKit
public typealias PlatformImage = UIImage
#elseif os(macOS)
import AppKit
public typealias PlatformImage = NSImage
#endif
import Firebase
import FirebaseAuth
import FirebaseFirestore

extension Image {
    /// Wraps a `PlatformImage` (`UIImage` on iOS/Catalyst, `NSImage` on native macOS)
    /// so call sites don't need their own `#if canImport(UIKit)` branch.
    init(platformImage: PlatformImage) {
        #if canImport(UIKit)
        self.init(uiImage: platformImage)
        #elseif os(macOS)
        self.init(nsImage: platformImage)
        #endif
    }
}

extension PlatformImage {
    /// JPEG-encodes the image, mirroring `UIImage.jpegData(compressionQuality:)`
    /// on platforms (`NSImage` has no equivalent method of its own).
    func platformJPEGData(compressionQuality: CGFloat) -> Data? {
        #if canImport(UIKit)
        return jpegData(compressionQuality: compressionQuality)
        #elseif os(macOS)
        guard let tiffData = tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiffData) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: compressionQuality])
        #endif
    }
}

@MainActor
class MultiplayerManager: ObservableObject {
    static let shared = MultiplayerManager()

    // Lazy so that touching this singleton does not require Firebase to have been configured;
    // under UI test it never is, and no online code path runs.
    private lazy var db = Firestore.firestore()
    private var gameListener: ListenerRegistration?

    var gameId: String?
    var currentUserId: String
    var opponentId: String?
    var currentPlayerColor: PieceColor?

    @Published var opponentName: String = ""
    @Published var opponentProfileImageURL: URL?
    @Published var opponentCountry: String = ""
    // Fallback avatar shown in GameView when the opponent has no Google profile photo
    // (opponentProfileImageURL is nil), populated from their stored Game Center photo.
    @Published var opponentGameCenterImage: PlatformImage?
    // True when this game came from random matchmaking rather than a shared game code, so the
    // opponent is a stranger and GameView should hide their profile photo/icon for privacy.
    @Published var opponentIsRandomMatch: Bool = false
    
    private init() {
        // Firebase is not configured under UI test, so Auth.auth() would trap. A random id is
        // the same fallback the signed-out path already uses.
        if AppEnvironment.isUITesting {
            currentUserId = UUID().uuidString
            return
        }
        currentUserId = Auth.auth().currentUser?.uid ?? UUID().uuidString
    }
    
    func generateGameCode() -> String {
        let letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        return String((0..<6).compactMap { _ in letters.randomElement() })
    }
    
    func createGame(completion: @escaping (String?) -> Void) {
        //delete the previously saved game because we're creating a new one
        self.deleteGame { success in
            if success {
                self.gameId = nil
                self.opponentId = nil
            } else {
                print("Failed to delete the game doc.")
            }
        }
        
        fetchElo(forUserId: self.currentUserId) { elo in //put the player one's elo into the game document
            let playerOneElo = elo ?? 1000
            
            let maxAttempts = 5 // Maximum number of attempts to avoid infinite loops
            @MainActor
            func tryCreateGame(attemptsLeft: Int) {
                guard attemptsLeft > 0 else {
                    print("Failed to generate a unique game code after multiple attempts.")
                    completion(nil)
                    return
                }
                
                let gameId = self.generateGameCode()
                let gameRef = self.db.collection("games").document(gameId)
                
                self.currentPlayerColor = .black // Creator of the game is black
                self.opponentIsRandomMatch = false // shared-code games are always with a known contact

                let gameData: [String: Any] = [
                    "player1Id": self.currentUserId,
                    "player1Color": PieceColor.black.rawValue,
                    "player1Elo": playerOneElo,
                    "hexPgn": [], // Start with an empty HexPgn array
                    "status": "waiting",
                    "lastUpdated": FieldValue.serverTimestamp()
                ]
                
                // Check if a game with this ID already exists
                gameRef.getDocument { (document, error) in
                    if let error = error {
                        print("Error checking for existing game ID: \(error)")
                        completion(nil)
                    } else if let document = document, document.exists {
                        // Game ID already exists, try again
                        Task { @MainActor in
                            tryCreateGame(attemptsLeft: attemptsLeft - 1)
                        }
                    } else {
                        // Game ID is unique, create the game
                        gameRef.setData(gameData) { error in
                            Task { @MainActor in
                                if let error = error {
                                    print("Error creating game: \(error)")
                                    completion(nil)
                                } else {
                                    self.gameId = gameId //this stores the gameID in memory? might not need this?
                                    UserDefaults.standard.set(gameId, for: .mostRecentGameId) //this saves the most recent game code to hard drive
                                    self.listenForOpponentJoined()
                                    completion(gameId)
                                }
                            }
                        }
                    }
                }
            }
            
            tryCreateGame(attemptsLeft: maxAttempts) // with 308 million combinations possible with 6 letters, chances are extremely unlikely there will be any collisions anyway
        }
    }
    
    // Called when GameView is dismissed for an online game. If the local player created this
    // game (is player1/"black") and nobody has joined yet (opponentId is still nil), the game
    // is still empty — no point leaving an abandoned "waiting" doc on the server, so delete it
    // immediately instead of only cleaning it up the next time this player creates a new game.
    func deleteGameIfStillWaitingForOpponent() {
        guard gameId != nil, currentPlayerColor == .black, opponentId == nil else { return }
        deleteGame { success in
            if success {
                self.gameId = nil
                if UserDefaults.standard.string(for: .mostRecentGameId) != nil {
                    UserDefaults.standard.removeObject(for: .mostRecentGameId)
                }
            } else {
                print("Failed to delete the abandoned empty game doc.")
            }
        }
    }

    // Deletes the current game from Firestore.
    func deleteGame(completion: @escaping (Bool) -> Void) {
        guard let gameId = gameId else {
            print("No gameId found; cannot delete game.")
            completion(false)
            return
        }
        
        let gameRef = db.collection("games").document(gameId)
        gameRef.delete { error in
            if let error = error {
                print("Error deleting game: \(error)")
                completion(false)
            } else {
                //print("Game \(gameId) deleted successfully.")
                completion(true)
            }
        }
    }
    
    //wait until both users are done accessing game information before deleting the game for good
    func finalizeGame() {
        guard let gameId = gameId else {
            print("No gameId found; cannot finalize game.")
            return
        }

        let gameRef = db.collection("games").document(gameId)
        
        gameRef.getDocument { docSnapshot, error in
            if let error = error {
                print("Error reading game doc: \(error.localizedDescription)")
                return
            }
            guard let doc = docSnapshot, doc.exists else {
                print("Game doc does not exist or was already deleted.")
                return
            }

            let data = doc.data() ?? [:]
            let readyToDelete = data["readyToDelete"] as? Bool ?? false
            
            if readyToDelete {
                // If `readyToDelete` is already true, this must be the second
                // finalize call, so actually delete the document
                Task { @MainActor in
                    self.deleteGame { success in
                        if success {
                            self.gameId = nil
                            self.opponentId = nil
                            //print("Successfully deleted the game doc on second finalize call.")
                        } else {
                            print("Failed to delete the game doc.")
                        }
                    }
                }
            } else {
                // If `readyToDelete` is false or missing, set it to true so that
                // next time `finalizeGame()` is called, we know to delete
                gameRef.updateData(["readyToDelete": true]) { error in
                    if let error = error {
                        print("Error setting readyToDelete: \(error.localizedDescription)")
                    } else {
                        print("Set readyToDelete to true. Waiting for second finalize call.")
                    }
                }
            }
        }
    }

    
    // Join an existing game
    func joinGame(gameId: String, completion: @escaping (Bool) -> Void) {
        guard !gameId.isEmpty else {
            completion(false)
            return
        }
        
        let gameRef = db.collection("games").document(gameId)
        
        fetchElo(forUserId: self.currentUserId) { elo in
            let playerTwoElo = elo ?? 1000
            
            gameRef.getDocument { snapshot, error in
                if let error = error {
                    print("Error joining game: \(error)")
                    completion(false)
                    return
                }
                guard let data = snapshot?.data() else {
                    print("Game not found")
                    completion(false)
                    return
                }
                
                Task { @MainActor in
                    self.currentPlayerColor = .white // Joiner of the game is white by default
                    self.opponentIsRandomMatch = false // joining via a shared game code is always with a known contact

                    do {
                        try await gameRef.updateData([
                            "player2Id": self.currentUserId,
                            "player2Color": PieceColor.white.rawValue,
                            "player2Elo":   playerTwoElo,
                            "status": "in-progress",
                            "lastUpdated": FieldValue.serverTimestamp()
                        ])
                        self.gameId = gameId //stores the gameID in memory, maybe not necessary
                        UserDefaults.standard.set(gameId, for: .mostRecentGameId) //saves to device so we can retrieve it later
                        if let player1Id = data["player1Id"] as? String { //fetch opponents info, player1 is the creator
                            self.opponentId = player1Id
                            self.fetchOpponentInfo(userId: player1Id)
                        }
                        completion(true)
                    } catch {
                        print("Error updating game: \(error)")
                        completion(false)
                    }
                }
            }
        }
    }
    
    func resumeGame(completion: @escaping (Bool) -> Void) {
        guard let savedGameId = UserDefaults.standard.string(for: .mostRecentGameId) else {
            print("No game ID found in UserDefaults.")
            completion(false)
            return
        }
        
        let gameRef = db.collection("games").document(savedGameId)
        gameRef.getDocument { snapshot, error in
            if let error = error {
                print("Error fetching game to resume: \(error)")
                completion(false)
                return
            }
            guard let data = snapshot?.data() else {
                print("Game not found or no data in Firestore.")
                completion(false)
                return
            }
            
            let player1Id = data["player1Id"] as? String
            let player2Id = data["player2Id"] as? String
            let player1Color = (data["player1Color"] as? String).flatMap(PieceColor.init(rawValue:)) ?? .black
            let player2Color = (data["player2Color"] as? String).flatMap(PieceColor.init(rawValue:)) ?? .white
            let isRandomMatch = data["isRandomMatch"] as? Bool ?? false

            Task { @MainActor in
                self.opponentIsRandomMatch = isRandomMatch
                // Determine if current user is player1 or player2
                if player1Id == self.currentUserId {
                    // Current user is player1
                    self.currentPlayerColor = player1Color
                    self.opponentId = player2Id
                    if let opponentId = player2Id {
                        self.fetchOpponentInfo(userId: opponentId)
                    }
                } else if player2Id == self.currentUserId {
                    // Current user is player2
                    self.currentPlayerColor = player2Color
                    self.opponentId = player1Id
                    if let opponentId = player1Id {
                        self.fetchOpponentInfo(userId: opponentId)
                    }
                } else {
                    print("Current user is not in the saved game.")
                    completion(false)
                    return
                }

                // Successfully resumed
                self.gameId = savedGameId
                print("Resumed game with ID: \(savedGameId). Current color: \(self.currentPlayerColor?.rawValue ?? "unassigned")")
                completion(true)
            }
        }
    }
    
    
    // Listen for opponent joining a game
    func listenForOpponentJoined() {
        guard let gameId = gameId else { return }
        let gameRef = db.collection("games").document(gameId)
        
        gameRef.addSnapshotListener { snapshot, error in
            if let error = error {
                print("Error listening for opponent: \(error)")
                return
            }
            guard let data = snapshot?.data() else { return }
            
            if let player2Id = data["player2Id"] as? String, self.opponentId != player2Id {
                self.opponentId = player2Id
                self.fetchOpponentInfo(userId: player2Id)

                AchievementManager.shared.unlockAchievement(withID: "friendly_hexchange")
                GameCenterManager.shared.reportAchievement(identifier: "FriendlyHexchange")
            }
        }
    }
    
    // Fetch opponent's information
    private func fetchOpponentInfo(userId: String) {
        AuthViewModel.shared.fetchUserDataByUserId(userId) { [weak self] name, profileURL, country, gameCenterPhotoBase64 in
            Task { @MainActor in
                guard let self = self else { return }
                self.opponentName = name ?? NSLocalizedString("Unknown Player", comment: "")
                if let profileURL = profileURL {
                    self.opponentProfileImageURL = URL(string: profileURL)
                } else {
                    self.opponentProfileImageURL = nil
                }
                self.opponentCountry = country ?? ""
                if let gameCenterPhotoBase64 = gameCenterPhotoBase64,
                   let imageData = Data(base64Encoded: gameCenterPhotoBase64) {
                    self.opponentGameCenterImage = PlatformImage(data: imageData)
                } else {
                    self.opponentGameCenterImage = nil
                }

                // Now that we know who the opponent is, (re)start the Live Activity
                // for this game so its content can be kept up to date as moves arrive.
                if let gameId = self.gameId {
                    LiveActivityManager.start(gameId: gameId, opponentName: self.opponentName)
                }
            }
        }
    }
    
    // Listen for HexPgn updates
    func startListeningForMoves(hexPgnUpdated: @escaping ([UInt8]) -> Void) {
        guard let gameId = gameId else { return }
        let gameRef = db.collection("games").document(gameId)
        
        gameListener = gameRef.addSnapshotListener { snapshot, error in
            if let error = error {
                print("Error listening for moves: \(error)")
                return
            }
            guard let data = snapshot?.data() else { return }
            
            if let hexPgnData = data["hexPgn"] as? [Int] {
                // Convert [Int] to [UInt8]
                let hexPgn = hexPgnData.map { UInt8($0) }
                hexPgnUpdated(hexPgn)
            }
        }
    }
    
    // Send move by updating HexPgn
    func sendMove(hexPgn: [UInt8], currentTurn: PieceColor, completion: ((Error?) -> Void)? = nil) {
        // Only send if it's actually our move to send
        if currentTurn != currentPlayerColor {
            //print("Not your turn; ignoring sendMove.") //this usually happens when RECIEVING a move this used to rebound the move back up to the server
            completion?(nil)
            return
        }
        
        // Otherwise proceed to update Firestore
        //print("sendMove: ", hexPgn)
        guard let gameId = gameId else { return }
        let gameRef = db.collection("games").document(gameId)
        
        // Convert [UInt8] to [Int] because Firestore doesn't support UInt8 directly
        let hexPgnData = hexPgn.map { Int($0) }
        gameRef.updateData([
            "hexPgn": hexPgnData,
            "lastUpdated": FieldValue.serverTimestamp()
        ]) { error in
            if let error = error {
                print("Error sending move: \(error)")
            }
            completion?(error)
        }
    }
    
    // Remove listener when done
    func stopListening() {
        gameListener?.remove()
        gameListener = nil //do i really need to set this to nil?
    }

    // MARK: - Random Matchmaking
    private var matchmakingListener: ListenerRegistration?

    // Adds (or refreshes) the current user's entry in the `matchmakingQueue` collection so a pairing
    // process can match them with another waiting player, then listens on that same entry for a
    // `matchedGameId` field to appear once a pairing process assigns them a game.
    func joinMatchmakingQueue(matched: @escaping (String) -> Void, completion: @escaping (Bool) -> Void) {
        fetchElo(forUserId: currentUserId) { elo in
            let queueRef = self.db.collection("matchmakingQueue").document(self.currentUserId)
            let queueData: [String: Any] = [
                "uid": self.currentUserId,
                "elo": elo ?? 1000,
                "timestamp": FieldValue.serverTimestamp()
            ]

            queueRef.setData(queueData) { error in
                Task { @MainActor in
                    if let error = error {
                        print("Error joining matchmaking queue: \(error)")
                        completion(false)
                        return
                    }

                    self.matchmakingListener?.remove()
                    self.matchmakingListener = queueRef.addSnapshotListener { snapshot, error in
                        if let error = error {
                            print("Error listening for matchmaking result: \(error)")
                            return
                        }
                        guard let data = snapshot?.data(),
                              let matchedGameId = data["matchedGameId"] as? String else { return }
                        matched(matchedGameId)
                    }
                    completion(true)
                }
            }
        }
    }

    // Removes the current user's entry from the matchmaking queue and stops listening for a match,
    // e.g. when they cancel/dismiss the "searching for opponent" screen.
    func leaveMatchmakingQueue(completion: ((Bool) -> Void)? = nil) {
        matchmakingListener?.remove()
        matchmakingListener = nil

        db.collection("matchmakingQueue").document(currentUserId).delete { error in
            if let error = error {
                print("Error leaving matchmaking queue: \(error)")
                completion?(false)
            } else {
                completion?(true)
            }
        }
    }

    // MARK: - ELO Functions
    // Fetch a single user's Elo from Firestore.
    func fetchElo(forUserId userId: String, completion: @escaping (Int?) -> Void) {
        let userRef = db.collection("users").document(userId)
        userRef.getDocument { docSnapshot, error in
            if let doc = docSnapshot, doc.exists, let data = doc.data(), let elo = data["eloScore"] as? Int {
                completion(elo)
            } else {
                completion(nil)
            }
        }
    }
    
    // Update the Elo for one user.
    private func updateElo(forUserId userId: String, newElo: Int, completion: @escaping () -> Void) {
        db.collection("users").document(userId).updateData(["eloScore": newElo]) { err in
            if let err = err {
                print("Error updating ELO for user \(userId): \(err)")
            }
            completion()
        }
    }
    
    /// Elo formula: returns (newRatingA, newRatingB).
    ///    ratingA is 'A's current rating, ratingB is 'B's current rating,
    ///    actualScoreForPlayerOne is A's game score: 1.0 for a win, 0.5 for a draw,
    ///    0.75/0.25 for delivering/receiving stalemate, or 0.0 for a loss.
    private func calculateEloChange(playerOneELO: Int, playerTwoELO: Int, actualScoreForPlayerOne: Double) -> (Int, Int) {
        let kFactor = 32.0

        let rA = Double(playerOneELO)
        let rB = Double(playerTwoELO)

        // Expected scores
        let expectedA = 1.0 / (1.0 + pow(10.0, (rB - rA) / 400.0))
        let expectedB = 1.0 / (1.0 + pow(10.0, (rA - rB) / 400.0))

        // Actual results
        let actualA = actualScoreForPlayerOne
        let actualB = 1.0 - actualScoreForPlayerOne

        // New ratings
        let newRatingA = rA + kFactor * (actualA - expectedA)
        let newRatingB = rB + kFactor * (actualB - expectedB)

        return (Int(newRatingA.rounded()), Int(newRatingB.rounded()))
    }

    /**
     End-of-game Elo updater:
     - `localUserScore`: the local user's game score (1.0 win, 0.75/0.25 stalemate delivered/received, 0.0 loss)
     - This fetches both ELOs, calculates new ELO, and updates them in Firestore
     - Anonymous (guest) accounts have no Firestore `users` document, so there's nothing to read/update —
       `completion` is called with `nil` for both values to signal "not tracked" rather than a fake 0/0 change.
     */
    func adjustElo(localUserId: String, localUserScore: Double, opponentUserId: String, completion: @escaping (Int?, Int?) -> Void
    ) {
        guard Auth.auth().currentUser?.isAnonymous != true else {
            completion(nil, nil)
            return
        }

        guard let gameId = self.gameId else {
            print("No gameId found in MultiplayerManager.")
            completion(0, 0)
            return
        }
        
        // fetch the game doc
        let gameRef = db.collection("games").document(gameId)
        gameRef.getDocument { snapshot, error in
            guard let data = snapshot?.data(), error == nil else {
                print("Could not fetch game data or error: \(error?.localizedDescription ?? "")")
                completion(0, 0)
                return
            }
            
            // extract fields from the game doc
            let p1Id         = data["player1Id"] as? String ?? ""
            let p1StartElo   = data["player1Elo"] as? Int ?? 1000
            let p2StartElo   = data["player2Elo"] as? Int ?? 1000
            
            var localStartElo: Int
            var oppStartElo: Int
            
            if localUserId == p1Id {
                localStartElo = p1StartElo
                oppStartElo   = p2StartElo
            } else {
                localStartElo = p2StartElo
                oppStartElo   = p1StartElo
            }
            
            Task { @MainActor in
                // calculate new rating using the start-of-game Elo values
                let (localNewElo, _) = self.calculateEloChange( //opponent's elo new elo should be _, but the local user doenst have permission to update the opponents user document, only the opponent does where they are the local user
                    playerOneELO: localStartElo,
                    playerTwoELO: oppStartElo,
                    actualScoreForPlayerOne: localUserScore
                )

                let newLocalElo = localNewElo

                // update local users elo in firebase
                self.updateElo(forUserId: localUserId, newElo: newLocalElo) {
                    completion(localStartElo, newLocalElo)
                }
            }
        }
    }
}
