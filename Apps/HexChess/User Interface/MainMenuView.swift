//
//  MainMenuView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 7/10/24.
//

import SwiftUI
import HexChessKit
#if canImport(UIKit)
import UIKit
#elseif os(macOS)
import AppKit
#endif

struct MainMenuView: View {
    @AppStorage(SettingsKey.backgroundMusicEnabled.name) private var backgroundMusicEnabled = true
    @AppStorage(SettingsKey.singlePlayerHumanColor.name) private var singlePlayerHumanColor = "white" //the side the player takes against the CPU
    //@AppStorage(SettingsKey.lowMotionEnabled.name) private var lowMotionEnabled = false
    //@AppStorage(SettingsKey.soundEffectsEnabled.name) private var soundEffectsEnabled = true
    @StateObject private var audioManager = AudioManager()
    // The one AuthViewModel, not a second instance. `@ObservedObject` rather than `@StateObject`
    // because this view does not own it — see AuthViewModel's own comment for what having two of
    // them cost.
    @ObservedObject var authViewModel = AuthViewModel.shared
    @ObservedObject private var quickActionManager = QuickActionManager.shared
    @Environment(\.colorScheme) var colorScheme //detecting the current color scheme
    /// Opens the macOS rules window. Declared unconditionally — the action exists on both
    /// platforms — and only used under `#if os(macOS)`, where iOS keeps its sheet.
    @Environment(\.openWindow) private var openWindow
    @State private var isKeyboardVisible = false //for logging in to profile view
    
    @State private var isSettingsPresented = false
    @State private var isProfilePresented = false
    @State private var isTutorialPresented = false
    @State private var isLeaderboardPresented = false
    //the submenus:
    @State private var onlineOptions = false
    @State private var singlePlayerOptions = false
    @State private var passAndPlayOptions = false
    
    //for online play:
    @State private var presentGameLink = false
    @State private var gameLink: String = ""
    @State private var isGameIDEntryPresented = false
    @State private var gameIDToJoin: String = ""
    @State private var isRandomMatchPresented = false
    @State private var navigateToGameView = false
    @State private var showErrorAlert = false
    @State private var errorMessage = "An error occurred."
    
    @State private var hasSavedOnlineGame: Bool = false
    @State private var hasSavedSinglePlayerGame: Bool = false
    @State private var hasSavedPassAndPlayGame: Bool = false

    var body: some View {
        // NavigationStack, not NavigationView. NavigationView's default style on native macOS is a
        // two-column split: the menu becomes a sidebar and the detail column sits empty beside it,
        // with a draggable divider. StackNavigationViewStyle would have collapsed that to one
        // column, but it doesn't exist on macOS — hence the #if that used to sit at the bottom of
        // this view, which left macOS on the split default. NavigationStack is single-column on
        // every platform, and is the non-deprecated replacement besides.
        NavigationStack {
            GeometryReader { geometry in
                let screenHeight = geometry.size.height
                let screenWidth = geometry.size.width
                let maxScreenDimension = max(screenHeight, screenWidth)
                
                // MARK: - Main Menu Stack
                ZStack {
                    
                    //BackgroundView() //maybe implement on a later date
                    
                    VStack {
                        
                        if screenWidth > screenHeight { //landscape orientation!
                            
                            Image("king_stencil")
                                .resizable()
                                .scaledToFit()
                                .frame(height: 136)
                                .padding(.top, 31)
                                .colorInvertIfDarkMode(colorScheme: colorScheme)

                        } else { //portrait orientation!

                            Image("king_stencil")
                                .resizable()
                                .scaledToFit()
                                .frame(height: 136)
                                .padding(.top, 136)
                                .colorInvertIfDarkMode(colorScheme: colorScheme)
                                //.shadow(color: .white, radius: 5, x: 0, y: 0)
                                //.overlay(colorScheme == .dark ? Color.accentColor .blendMode(.darken) : Color.white .blendMode(.darken)) //try to do nothing if light mode
                        }
                        
                        //WaveText(text: "Hex Chess", fontSize: maxScreenDimension * 0.07)
                        PulsingTitleText(
                            fontSize: 40,
                            color: colorScheme == .dark ? Color.white : Color.black
                        )
                        
                        Spacer()
                        
                        if onlineOptions {
                            VStack {
                                // --------------------------------
                                // Create Game Button
                                // --------------------------------
                                Button(action: {
                                    presentGameLink = true
                                    createOnlineGame()
                                }) {
                                    Text("Create Game")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                                .sheet(isPresented: $presentGameLink, onDismiss: {
                                    if !navigateToGameView {
                                        MultiplayerManager.shared.deleteGame { success in
                                            if success {
                                                //print("Game auto-deleted after dismissing the Create Game sheet.")
                                            }
                                        }
                                    }
                                }) {
                                    GameLinkSheet(
                                        isPresented: $presentGameLink,
                                        navigateToGameView: $navigateToGameView,
                                        gameLink: $gameLink,
                                        screenHeight: maxScreenDimension
                                    )
                                    .presentationDetents([.medium])
                                    .presentationDragIndicator(.visible)
                                }

                                // --------------------------------
                                // Join Game Button
                                // --------------------------------
                                Button(action: {
                                    isGameIDEntryPresented = true
                                }) {
                                    Text("Join Game")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                                .sheet(isPresented: $isGameIDEntryPresented) {
                                    VStack {
                                        Text("Enter Game ID:")
                                            .font(.title2)
                                        TextField("Game ID", text: Binding(
                                            get: {
                                                self.gameIDToJoin
                                            },
                                            set: { newValue in
                                                let sanitized = newValue
                                                    .replacingOccurrences(of: "/", with: "")
                                                    .replacingOccurrences(of: "\\", with: "")
                                                
                                                self.gameIDToJoin = sanitized.uppercased()
                                            }
                                        ))
                                            .textFieldStyle(RoundedBorderTextFieldStyle())
                                            .autocorrectionDisabled()
                                            //.textInputAutocapitalization()
                                            .crossPlatformASCIICapableKeyboard()
                                            .padding()
                                            .onSubmit {
                                                joinOnlineGame(gameId: gameIDToJoin)
                                            }
                                        Button(action: {
                                            joinOnlineGame(gameId: gameIDToJoin)
                                        }) {
                                            Text("Join Game →")
                                                .font(.system(size: 34, weight: .semibold, design: .serif)) //join is HARDCODED, UNLIKE CREATE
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
                                    .presentationDetents([.medium])
                                    .presentationDragIndicator(.visible)
                                }

                                // --------------------------------
                                // Random Match Button
                                // --------------------------------
                                Button(action: {
                                    startRandomMatch()
                                }) {
                                    Text("Random Match")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                                .sheet(isPresented: $isRandomMatchPresented, onDismiss: {
                                    if !navigateToGameView {
                                        MultiplayerManager.shared.leaveMatchmakingQueue()
                                    }
                                }) {
                                    RandomMatchSheet(isPresented: $isRandomMatchPresented)
                                        .presentationDetents([.medium])
                                        .presentationDragIndicator(.visible)
                                }

                                // --------------------------------
                                // Resume Game Button
                                // --------------------------------
                                if hasSavedOnlineGame {
                                    Button(action: {
                                        resumeOnlineGame()
                                    }) {
                                        Text("Resume")
                                            .font(.system(size: 26, weight: .semibold, design: .serif))
                                            .padding()
                                            .frame(minWidth: 273, maxHeight: 71)
                                            .background(Color.accentColor)
                                            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                            .clipShape(HexagonEdgeRectangleShape())
                                    }
                                    .crossPlatformHoverEffect()
                                    .padding(8)
                                }
                            }
                            .alert(isPresented: $showErrorAlert) {
                                Alert(title: Text("Error"), message: Text(errorMessage), dismissButton: .default(Text("OK")))
                            }
                            .navigationDestination(isPresented: $navigateToGameView) {
                                GameView(isOnlineMultiplayer: true)
                                    .onAppear {
                                        audioManager.stopBackgroundMusic()
                                    }
                            }
                        }

                        else if singlePlayerOptions { //can also implement variants here
                            VStack {
                                VStack(spacing: 6) {
                                    Text("Play as")
                                        .font(.system(size: 20, weight: .medium, design: .serif))
                                        .foregroundColor(colorScheme == .dark ? .white : .black)
                                    Picker("Play as", selection: $singlePlayerHumanColor) {
                                        Text("white").tag("white")
                                        Text("black").tag("black")
                                    }
                                    .pickerStyle(.segmented)
                                    .labelsHidden()
                                    .frame(width: 273)
                                    .accessibilityIdentifier(A11y.Menu.playAsPicker)
                                }
                                .padding(8)

                                NavigationLink(destination: GameView(isVsCPU: true, startNewGame: true, cpuColor: (PieceColor(rawValue: singlePlayerHumanColor) ?? .white).opponent).onAppear {
                                    audioManager.stopBackgroundMusic()
                                }) {
                                    Text("New Game")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                                .accessibilityIdentifier(A11y.Menu.newGame)

                                if hasSavedSinglePlayerGame {
                                    NavigationLink(destination: GameView(isVsCPU: true).onAppear {
                                        audioManager.stopBackgroundMusic()
                                    }) {
                                        Text("Resume")
                                            .font(.system(size: 26, weight: .semibold, design: .serif))
                                            .padding()
                                            .frame(minWidth: 273, maxHeight: 71)
                                            .background(Color.accentColor)
                                            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                            .clipShape(HexagonEdgeRectangleShape())
                                    }
                                    .crossPlatformHoverEffect()
                                    .padding(8)
                                    .accessibilityIdentifier(A11y.Menu.resumeGame)
                                }
                            }
                        }

                        else if passAndPlayOptions {
                            VStack {
                                
                                /*Toggle("Low Motion", isOn: $lowMotionEnabled)
                                    .frame(maxWidth: min(maxScreenDimension / 2.4, 500))
                                    .font(.system(size: min(maxScreenDimension / 36, 28), weight: .medium, design: .serif))
                                    .foregroundColor(colorScheme == .dark ? .white : .black)
                                    .padding(.top, -5)
                                    .padding(.bottom, 20)
                                    .scaleEffect(0.9)*/
                                
                                NavigationLink(destination: GameView(isPassAndPlay: true, startNewGame: true).onAppear {
                                    audioManager.stopBackgroundMusic()
                                }) {
                                    Text("New Game")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                                
                                NavigationLink(destination: GameView(isPassAndPlay: true).onAppear {
                                    audioManager.stopBackgroundMusic()
                                }) {
                                    Text("Resume")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                            }
                            
                        }
                        
                        else { //no sub menus enabled, go to top level main menu
                            VStack {
                                
                                Button(action: { //the submenu holds the side picker, so it opens even without a saved game
                                    singlePlayerOptions = true
                                    //if soundEffectsEnabled { audioManager.playSoundEffect(fileName: "piece_move", fileType: "mp3") }
                                }) {
                                    Text("Single Player")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                                .accessibilityIdentifier(A11y.Menu.singlePlayer)


                                if hasSavedPassAndPlayGame {
                                    Button(action: {
                                        passAndPlayOptions = true
                                    }) {
                                        Text("Pass & Play")
                                            .font(.system(size: 26, weight: .semibold, design: .serif))
                                            .padding()
                                            .frame(minWidth: 273, maxHeight: 71)
                                            .background(Color.accentColor)
                                            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                            .clipShape(HexagonEdgeRectangleShape())
                                    }
                                    .crossPlatformHoverEffect()
                                    .padding(8)
                                    .accessibilityIdentifier(A11y.Menu.passAndPlay)

                                } else {
                                    NavigationLink(destination: GameView(isPassAndPlay: true).onAppear {
                                        audioManager.stopBackgroundMusic()
                                    }) {
                                        Text("Pass & Play")
                                            .font(.system(size: 26, weight: .semibold, design: .serif))
                                            .padding()
                                            .frame(minWidth: 273, maxHeight: 71)
                                            .background(Color.accentColor)
                                            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                            .clipShape(HexagonEdgeRectangleShape())
                                    }
                                    .crossPlatformHoverEffect()
                                    .padding(8)
                                    .accessibilityIdentifier(A11y.Menu.passAndPlay)
                                }


                                Button(action: {
                                    onlineOptions = true
                                    //if soundEffectsEnabled { audioManager.playSoundEffect(fileName: "piece_move", fileType: "mp3") }
                                }) {
                                    Text("Online")
                                        .font(.system(size: 26, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 273, maxHeight: 71)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                                .padding(8)
                                .accessibilityIdentifier(A11y.Menu.online)
                            }
                            
                        }
                        
                        Spacer()
                        
                        if onlineOptions || singlePlayerOptions || passAndPlayOptions { // the "<" button that goes back to the parent menu
                            Button(action: {
                                withAnimation {
                                    onlineOptions = false
                                    singlePlayerOptions = false
                                    passAndPlayOptions = false
                                }
                            }) {
                                HStack {
                                    Image(systemName: "arrow.backward")
                                        .font(.system(size: 43, weight: .semibold, design: .serif))
                                }
                            }
                            .crossPlatformHoverEffect()
                            .padding(.bottom, 17)
                            .padding(.top, -17)
                        }
                        
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .onAppear { // determine if resume game buttons are applicable
                    checkForSavedOnlineGame()
                    checkForSavedSinglePlayerGame()
                    checkForSavedPassAndPlayGame()
                }
                
                // MARK: - Top Screen Icons
                HStack(alignment: .top) {
                    
                    // Profile & Leaderboard
                    VStack {
                        // Profile icon
                        Button(action: {
                            isProfilePresented = true
                        }) {
                            menuIcon("person.crop.circle", side: .leading)
                        }
                        .crossPlatformHoverEffect()
                        .accessibilityIdentifier(A11y.Menu.profile)
                        .crossPlatformFullScreenCover(isPresented: $isProfilePresented) {
                            VStack {
                                
                                Spacer()
                                
                                ProfileView()
                                    .environmentObject(authViewModel)
                                
                                Spacer()
                                
                                if !isKeyboardVisible { //is keyboard is visible, hide the close button
                                    // Dismiss button at the bottom
                                    Button(action: {
                                        isProfilePresented = false
                                    }) {
                                        Text("Close")
                                            .font(.system(size: 24, weight: .semibold, design: .serif))
                                            .padding()
                                            .frame(minWidth: 189, maxHeight: 47)
                                            .background(Color.accentColor)
                                            .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                            .clipShape(HexagonEdgeRectangleShape())
                                    }
                                    .crossPlatformHoverEffect()
                                }
                            }
                            .padding()
                            .background(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                            .onAppear {
                                #if canImport(UIKit)
                                NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { _ in
                                    isKeyboardVisible = true
                                }
                                NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { _ in
                                    isKeyboardVisible = false
                                }
                                #endif
                            }
                            .onDisappear {
                                #if canImport(UIKit)
                                NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
                                NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
                                #endif
                            }
                        }
                        
                        // Leaderboard Icon
                        Button(action: {
                            isLeaderboardPresented = true
                        }) {
                            menuIcon("trophy", side: .leading)
                        }
                        .crossPlatformHoverEffect()
                        .accessibilityIdentifier(A11y.Menu.leaderboard)
                        .crossPlatformFullScreenCover(isPresented: $isLeaderboardPresented) {
                            VStack {
                                Spacer()

                                LeaderboardView()

                                Spacer()

                                Button(action: {
                                    isLeaderboardPresented = false
                                }) {
                                    Text("Close")
                                        .font(.system(size: 24, weight: .semibold, design: .serif))
                                        .padding()
                                        .frame(minWidth: 189, maxHeight: 47)
                                        .background(Color.accentColor)
                                        .foregroundColor(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                                        .clipShape(HexagonEdgeRectangleShape())
                                }
                                .crossPlatformHoverEffect()
                            }
                            .padding()
                            .background(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)
                        }
                    }
                    
                    Spacer()
                    
                    // Settings & Tutorial
                    VStack {
                        // Settings icon
                        Button(action: {
                            #if canImport(UIKit)
                            if let rootViewController = UIApplication.shared.activeRootViewController {
                                let settingsViewController = UIHostingController(rootView: SettingsWindow())
                                settingsViewController.modalPresentationStyle = .overCurrentContext
                                settingsViewController.view.backgroundColor = .clear // Transparent background
                                rootViewController.present(settingsViewController, animated: true, completion: nil)
                            }
                            #elseif os(macOS)
                            if let hostViewController = NSApplication.shared.activeWindow?.contentViewController {
                                // Built empty, then given a root view that can dismiss it: the
                                // closure needs the controller, which does not exist yet on the
                                // first line. Without this, SettingsWindow's Close button has no
                                // way to dismiss an AppKit-presented sheet — `presentationMode`
                                // does not cross the NSHostingController boundary.
                                let settingsViewController = NSHostingController(rootView: SettingsWindow())
                                settingsViewController.rootView = SettingsWindow(
                                    dismissAction: { [weak settingsViewController] in
                                        settingsViewController?.dismiss(nil)
                                    }
                                )
                                hostViewController.presentAsSheet(settingsViewController)
                            }
                            #endif
                        }) {
                            menuIcon("gearshape.fill", side: .trailing)
                        }
                        .crossPlatformHoverEffect()
                        .accessibilityIdentifier(A11y.Menu.settings)

                        // Tutorial Icon
                        Button(action: {
                            #if os(macOS)
                            // Its own window, not a sheet — see RulesWindow. The `.sheet`
                            // below stays attached unconditionally rather than behind a
                            // `#if`, because a conditional modifier changes the view's type;
                            // it simply never fires here, since this never sets the flag.
                            openWindow(id: RulesWindow.id)
                            #else
                            isTutorialPresented = true
                            #endif
                        }) {
                            menuIcon("text.book.closed", side: .trailing)
                        }
                        .crossPlatformHoverEffect()
                        .accessibilityIdentifier(A11y.Menu.tutorial)
                        .sheet(isPresented: $isTutorialPresented) {
                            TutorialSheet()
                                .presentationDragIndicator(.visible)
                        }
                        
                    }
                }
                
                Spacer() //pushing all icons to the top of the screen
                
            }
            .onAppear { // (of geometry view)
                authenticateGameCenter()
                if backgroundMusicEnabled {
                    audioManager.playBackgroundMusic(fileName: "carmen-habanera", fileType: "mp3")
                }
                handlePendingQuickAction() // covers a cold launch from a Home Screen quick action
            }
            .onChange(of: backgroundMusicEnabled) {
                if backgroundMusicEnabled {
                    audioManager.playBackgroundMusic(fileName: "carmen-habanera", fileType: "mp3")
                } else {
                    audioManager.stopBackgroundMusic()
                }
            }
            .onChange(of: quickActionManager.pendingAction) {
                handlePendingQuickAction() // covers a quick action tapped while already running
            }
            .background(Color(colorScheme == .dark ? Color.platformSystemGray6 : Color.white)) //change this to change main menu background color
        }
    }
    
    // Jumps to the submenu matching a Home Screen quick action tap, then clears it.
    func handlePendingQuickAction() {
        guard let action = quickActionManager.pendingAction else { return }
        quickActionManager.pendingAction = nil
        withAnimation {
            onlineOptions = (action == .online)
            singlePlayerOptions = (action == .vsCPU)
            passAndPlayOptions = (action == .passAndPlay)
        }
    }

    func authenticateGameCenter() {
        #if canImport(UIKit)
        if let root = UIApplication.shared.activeRootViewController {
            GameCenterManager.shared.authenticateLocalPlayer(presentingViewController: root)
        }
        #elseif os(macOS)
        if let root = NSApplication.shared.activeWindow?.contentViewController {
            GameCenterManager.shared.authenticateLocalPlayer(presentingViewController: root)
        }
        #endif
    }
    
    // MARK: - Main Menu Helper functions
    func createOnlineGame() {
        MultiplayerManager.shared.createGame { gameId in
            Task { @MainActor in
                if let gameId = gameId {
                    self.gameLink = gameId
                } else {
                    self.errorMessage = "Failed to create a game."
                    self.showErrorAlert = true
                    self.presentGameLink = false  // Dismiss the sheet
                }
            }
        }
    }

    func joinOnlineGame(gameId: String) {
        MultiplayerManager.shared.joinGame(gameId: gameId) { success in
            if success {
                self.isGameIDEntryPresented = false
                self.navigateToGameView = true
            } else {
                self.errorMessage = "Failed to join the game."
                self.showErrorAlert = true
            }
        }
    }

    func startRandomMatch() {
        isRandomMatchPresented = true
        MultiplayerManager.shared.joinMatchmakingQueue(matched: { matchedGameId in
            Task { @MainActor in
                // Load the game the Cloud Function paired us into, the same way
                // Resume Game loads a previously saved game.
                UserDefaults.standard.set(matchedGameId, for: .mostRecentGameId)
                MultiplayerManager.shared.leaveMatchmakingQueue()
                MultiplayerManager.shared.resumeGame { success in
                    self.isRandomMatchPresented = false
                    if success {
                        self.navigateToGameView = true
                    } else {
                        self.errorMessage = "Failed to join the matched game."
                        self.showErrorAlert = true
                    }
                }
            }
        }, completion: { success in
            if !success {
                self.isRandomMatchPresented = false
                self.errorMessage = "Failed to join matchmaking queue."
                self.showErrorAlert = true
            }
        })
    }
    
    /// One of the four icons across the top of the menu.
    ///
    /// Extracted because four inline chains of six modifiers each pushed `body` past the Swift
    /// type-checker's limit ("unable to type-check this expression in reasonable time"). A
    /// function with an explicit `some View` return is checked on its own, which keeps `body`
    /// tractable.
    ///
    /// The tint is explicit because `customLabelButtonStyle()` applies `.buttonStyle(.plain)` on
    /// macOS, and `.plain` draws its label with no tint at all — so these took the primary label
    /// colour there rather than the beige accent they have on iOS.
    private func menuIcon(_ systemName: String, side: Edge.Set) -> some View {
        Image(systemName: systemName)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .foregroundColor(.accentColor)
            .frame(width: 56, height: 56)
            .contentShape(Rectangle())
            .padding(.top, 28)
            .padding(side, 28)
    }

    func checkForSavedOnlineGame() {
        if let savedGameId = UserDefaults.standard.string(for: .mostRecentGameId), !savedGameId.isEmpty {
            hasSavedOnlineGame = true
        } else {
            hasSavedOnlineGame = false
        }
    }
    
    func resumeOnlineGame() {
        MultiplayerManager.shared.resumeGame { success in
            if success {
                self.navigateToGameView = true
            } else {
                self.errorMessage = "No game to resume."
                UserDefaults.standard.removeObject(for: .mostRecentGameId)
                //self.showErrorAlert = true
            }
        }
    }
    
    func checkForSavedSinglePlayerGame() {
        let url = getDocumentsDirectory().appendingPathComponent("currentSinglePlayer")
        hasSavedSinglePlayerGame = FileManager.default.fileExists(atPath: url.path)
    }

    func checkForSavedPassAndPlayGame() {
        let url = getDocumentsDirectory().appendingPathComponent("currentPassAndPlay")
        hasSavedPassAndPlayGame = FileManager.default.fileExists(atPath: url.path)
    }
    
}


// Isolated in its own view so the repeatForever scale animation's implicit
// transaction only ever re-renders this Text, not all of MainMenuView's body.
private struct PulsingTitleText: View {
    let fontSize: CGFloat
    let color: Color

    @State private var scale: CGFloat = 0.98

    var body: some View {
        Text("Hex Chess")
            .font(.system(size: fontSize, weight: .semibold, design: .serif))
            .foregroundColor(color)
            .padding(.top, -5)
            .multilineTextAlignment(.center)
            .scaleEffect(scale)
            .accessibilityIdentifier(A11y.Menu.title)
            .onAppear {
                withAnimation(.easeInOut(duration: 2).repeatForever(autoreverses: true)) {
                    scale = 1.02
                }
            }
    }
}

struct HexagonEdgeRectangleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let width = rect.size.width
        let height = rect.size.height
        let hexagonHeight = height / 2

        var path = Path()
        
        path.move(to: CGPoint(x: 0, y: hexagonHeight))
        path.addLine(to: CGPoint(x: hexagonHeight / 2, y: 0))
        path.addLine(to: CGPoint(x: width - hexagonHeight / 2, y: 0))
        path.addLine(to: CGPoint(x: width, y: hexagonHeight))
        path.addLine(to: CGPoint(x: width - hexagonHeight / 2, y: height))
        path.addLine(to: CGPoint(x: hexagonHeight / 2, y: height))
        path.closeSubpath()

        return path
    }
}

extension View {
    func colorInvertIfDarkMode(colorScheme: ColorScheme) -> some View {
        self.modifier(ColorInvertIfDarkModeModifier(colorScheme: colorScheme))
    }
}

struct ColorInvertIfDarkModeModifier: ViewModifier {
    let colorScheme: ColorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        if colorScheme == .dark {
            content.colorInvert()
        } else {
            content
        }
    }
}


struct MainMenuView_Previews: PreviewProvider {
    static var previews: some View {
        MainMenuView()
    }
}
