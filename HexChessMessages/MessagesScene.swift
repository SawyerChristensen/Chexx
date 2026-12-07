import HexChessCore
import HexChessFormats
import HexChessUI
import SwiftUI

/// The iMessage app's window: one board, and round it either the menu or a game's two players.
///
/// In the keyboard's place the board is large and tilted, running off the bottom left corner, and
/// the menu is beside it. It is the real board: the pieces set up until there is a game, then
/// that game as it stands. At the window's full height with a game, the same board glides to the
/// middle and turns upright while the menu fades and the players' bars fade in (`MessagesLayout`),
/// so opening a game is the board coming forward, not another screen. The name and the gear stay
/// at the top, where they are in the keyboard's place. Round a game it is laid out as the app's
/// games are: the moves in a bar (`MoveHistoryStrip`) under the name, and under the player's bar
/// the flag and the step buttons (`MessagesControls`).
struct MessagesScene: View {
    let scene: MessagesSceneModel

    @AppStorage(.highlightEnabled) private var showsLegalMoves: Bool
    @AppStorage(.coordinatesEnabled) private var showsCoordinates: Bool
    @AppStorage(.lowMotionEnabled) private var lowMotion: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Nothing glides until the window has been laid out once.
    @State private var glides = false

    private let variant = MessageGame.variant

    private var arrangement: MessagesLayout.Arrangement {
        guard scene.isExpanded else { return .menuCompact }
        return scene.table == nil ? .menuExpanded : .table
    }

    var body: some View {
        GeometryReader { space in
            let layout = MessagesLayout(
                arrangement, size: space.size, bottomInset: space.safeAreaInsets.bottom, board: variant.board,
                showsCoordinates: showsCoordinates)
            ZStack {
                board(layout)
                around(layout)
            }
            .frame(width: space.size.width, height: space.size.height)
            .animation(glide, value: layout)
        }
        .background(MessagesPage.color(colorScheme).ignoresSafeArea())
        .overlay { result }
        .overlay { settings }
        .task { glides = true }
        .task(id: RevealKey(table: scene.table.map(ObjectIdentifier.init), isExpanded: scene.isExpanded)) {
            await scene.revealLastMove()
        }
    }

    /// The board going from one place to another, and the window growing or shrinking under it.
    private var glide: Animation? {
        guard glides else { return nil }
        return lowMotion || reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.45)
    }

    // MARK: - The board

    private func board(_ layout: MessagesLayout) -> some View {
        let isTable = layout.arrangement == .table
        let movable: Set<Side> = isTable && scene.table?.canMove == true ? [scene.boardSide] : []
        return BoardView(
            game: scene.boardGame, orientation: scene.boardSide, movable: movable,
            showsLegalMoves: showsLegalMoves, showsCoordinates: showsCoordinates && isTable,
            lowMotion: lowMotion, onMove: { scene.table?.play($0) }
        )
        .frame(width: layout.boardSize.width, height: layout.boardSize.height)
        .rotationEffect(layout.boardAngle)
        .position(layout.boardCenter)
        // In the menus it is a picture of the game, and the way to it.
        .allowsHitTesting(isTable)
        .accessibilityHidden(!isTable)
    }

    // MARK: - Round it

    @ViewBuilder
    private func around(_ layout: MessagesLayout) -> some View {
        // One name for the menus and a game, so that it stays where it is when a game opens.
        let isLarge = layout.arrangement == .menuExpanded
        MessagesTitle(isLarge: isLarge)
            .padding(.top, layout.titleTop)
            .padding(.leading, isLarge ? 0 : 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isLarge ? .top : .topLeading)
        if layout.arrangement == .table, let table = scene.table {
            moves(of: table, layout)
            bars(of: table, layout)
            MessagesControls(table: table, rematch: scene.startGame)
                .frame(width: layout.controls.width, height: layout.controls.height)
                .position(x: layout.controls.midX, y: layout.controls.midY)
                .transition(Self.afterTheBoard)
        } else {
            menu(layout)
        }
        MessagesSettingsButton(action: scene.openSettings)
            .padding(.top, MessagesLayout.rowMiddle - MessagesSettingsButton.side / 2)
            .padding(.trailing, MessagesSettingsButton.margin)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
    }

    @ViewBuilder
    private func menu(_ layout: MessagesLayout) -> some View {
        let isLarge = layout.arrangement == .menuExpanded
        if !isLarge {
            // The board in the keyboard's place is the way to it at full height.
            Color.clear
                .contentShape(.rect)
                .frame(width: max(0, layout.menu.minX - 8), height: max(0, layout.size.height - MessagesLayout.topBar))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                .onTapGesture(perform: scene.openBoard)
                .accessibilityHidden(true)
        }
        MessagesMenuPanel(
            menu: scene.menu, wins: scene.wins.count, lastMove: scene.lastMove, isLarge: isLarge,
            start: scene.startGame, open: scene.openBoard
        )
        .frame(width: layout.menu.width, height: layout.menu.height)
        .position(x: layout.menu.midX, y: layout.menu.midY)
        .transition(.opacity)
        if !isLarge, scene.menu == .waiting {
            MessagesWaitingLine()
                .frame(width: max(0, layout.size.width - 32))
                .position(layout.waitingLine)
                // The board under it is the way to the game.
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    /// Round a game, after the board has set off for the middle.
    private static let afterTheBoard = AnyTransition.opacity.animation(.easeInOut(duration: 0.25).delay(0.15))

    /// The game's moves, under the name: a tap on one shows the board as it stood after it.
    private func moves(of table: MessagesGameModel, _ layout: MessagesLayout) -> some View {
        MoveHistoryStrip(
            // Every iMessage game is Gliński's. The key misspells Gliński, as the app's does; its
            // English translation does not.
            title: Text("Glińkski's Variant"), moves: table.shown.records.map(\.notation),
            shownPly: table.shownPly, track: MessagesPage.track(colorScheme, theme),
            wordsOnAccent: MessagesPage.wordsOnAccent(colorScheme), isPanel: true, show: table.show(ply:)
        )
        .frame(width: layout.strip.width)
        .position(x: layout.strip.midX, y: layout.strip.midY)
        .transition(Self.afterTheBoard)
    }

    /// The opponent's bar over the board and the player's under it.
    @ViewBuilder
    private func bars(of table: MessagesGameModel, _ layout: MessagesLayout) -> some View {
        // What was taken as of the move on the board, so that stepping back gives the pieces back.
        let material = GameMaterial(table.onBoard)
        ForEach([table.side.opponent, table.side], id: \.self) { seat in
            MessagesSeatBar(
                side: seat, isPlayer: seat == table.side, variant: variant,
                taken: material.taken(by: seat), lead: material.lead(of: seat), note: note(for: seat, at: table)
            )
            .frame(width: layout.barWidth)
            .position(
                x: layout.size.width / 2,
                y: seat == table.side ? layout.playerBarY : layout.opponentBarY)
            .transition(Self.afterTheBoard)
        }
    }

    /// What the game says of a side, as it stands: lit for the side to move, and the score once
    /// it is over, with "Resigned" beside the score of whoever gave it up.
    private func note(for seat: Side, at table: MessagesGameModel) -> MessagesSeatNote {
        let game = table.shown
        if let outcome = game.outcome {
            guard let winner = game.variant.winner(of: outcome) else { return .score("½", won: false) }
            if case .resignation = outcome, winner != seat { return .score("0", won: false, resigned: true) }
            return .score(winner == seat ? "1" : "0", won: winner == seat)
        }
        guard game.sideToMove == seat else { return .none }
        if game.position.isInCheck { return .check }
        return seat == table.side ? .yourTurn : .waiting
    }

    // MARK: - Over it

    @ViewBuilder
    private var result: some View {
        let table = scene.isExpanded ? scene.table : nil
        ZStack {
            if let table, table.showsResult, let outcome = table.shown.outcome {
                MessagesGameOverCard(
                    result: outcome.resultText(in: variant), variant: variant,
                    winner: variant.winner(of: outcome), side: table.side,
                    rematch: scene.startGame, close: { table.showsResult = false }
                )
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: table?.showsResult)
    }

    private var settings: some View {
        let isShown = scene.showsSettings && scene.isExpanded
        return ZStack {
            if isShown {
                MessagesSettingsCard(close: scene.closeSettings)
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.25), value: isShown)
    }
}

/// When to play the last move of the bubble that was opened: the game changed, or the window grew.
private struct RevealKey: Equatable {
    let table: ObjectIdentifier?
    let isExpanded: Bool
}
