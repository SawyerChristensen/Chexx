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
    /// The layout the board has come to rest in; nil until the window has first been laid out. The
    /// letters and numbers round it are drawn only then, beside it: drawn while it glided, they
    /// stood where it was going and it came to them (Sawyer, December 2026).
    @State private var settled: MessagesLayout?
    /// The size the board is laid out at: its size where it last came to rest. Gliding to another
    /// place it is only scaled, turned and moved, as one picture, and laid out at its new size once
    /// there, where that changes nothing that is seen. Laid out at each size as it went, on a phone
    /// what is drawn as a shape, the last move's tint, stood a few points off the tiles until the
    /// board was at rest (Sawyer, December 2026). No simulator showed it.
    @State private var boardFrame: CGSize?

    private let variant = MessageGame.variant

    private var arrangement: MessagesLayout.Arrangement {
        guard scene.isExpanded else { return .menuCompact }
        return scene.table == nil ? .menuExpanded : .table
    }

    var body: some View {
        GeometryReader { space in
            let layout = self.layout(in: space)
            // The layout for a size Messages has given, which the window can come to rest in.
            let given = space.size.width > 0 && space.size.height > 0 ? layout : nil
            ZStack {
                if let layout {
                    ZStack {
                        board(layout)
                        around(layout)
                    }
                    .frame(width: layout.size.width, height: layout.size.height)
                }
            }
            .animation(layout.flatMap(glide(to:)), value: layout)
            .task(id: given) { if let given { await settle(in: given) } }
            .task(id: space.size) { await fit(space.size) }
        }
        .background(MessagesPage.color(colorScheme).ignoresSafeArea())
        .overlay { result }
        .overlay { settings }
        .task(id: revealKey) { await scene.revealLastMove() }
    }

    private var revealKey: RevealKey {
        RevealKey(
            table: scene.table.map(ObjectIdentifier.init), isExpanded: scene.isExpanded, isLaidOut: settled != nil)
    }

    /// Where everything goes in the window as it is now.
    ///
    /// Messages makes the window of a tapped bubble with no size, and gives it its own as it comes
    /// up the screen; put away, it is made smaller all the way down and has none at the end. Laid
    /// out at each, everything came in from the left edge and went back to it, and the board, which
    /// had no size either, was not there until the rest had stopped (Sawyer, December 2026). With
    /// nothing drawn until there was a size, the window came up the screen empty the first time,
    /// and the game appeared in it half a second later: the first drawing of a board is slow. So a
    /// window with no size yet is laid out at the size it is about to have, and the game is there
    /// when the window is first seen; one on its way down only covers what is in it.
    private func layout(in space: GeometryProxy) -> MessagesLayout? {
        let size = space.size, insets = space.safeAreaInsets
        guard size.width > 0, size.height > 0 else { return settled ?? expected }
        if let settled, settled.arrangement == arrangement,
           settled.isCutShort(by: insets.top + size.height + insets.bottom, width: size.width) {
            return settled
        }
        return layout(size: size, topInset: insets.top, bottomInset: insets.bottom)
    }

    /// The layout the window is about to have, at its full height on this screen. Where that is not
    /// quite its size (an iPad's window is no wider than a page), all is put right, with no glide,
    /// when Messages gives it one.
    private var expected: MessagesLayout? {
        guard scene.isExpanded, let window = MessagesLayout.fullHeightWindow(on: scene.screen) else { return nil }
        return layout(size: window.size, topInset: window.top, bottomInset: window.bottom)
    }

    private func layout(size: CGSize, topInset: CGFloat, bottomInset: CGFloat) -> MessagesLayout {
        MessagesLayout(
            arrangement, size: size, topInset: topInset, bottomInset: bottomInset, board: variant.board,
            showsCoordinates: showsCoordinates, whiteAtFoot: scene.table?.side == .white)
    }

    /// The board going from one place to another, and the window growing or shrinking under it. Nil
    /// as the window opens, and at full height when its size alone changes: Messages is moving it
    /// then, and what is in it goes along.
    private func glide(to layout: MessagesLayout) -> Animation? {
        guard let settled else { return nil }
        if layout.arrangement != .menuCompact, layout.arrangement == settled.arrangement, layout.size != settled.size {
            return nil
        }
        return lowMotion || reduceMotion ? .easeInOut(duration: glideTime) : .smooth(duration: glideTime)
    }

    private var glideTime: Double { lowMotion || reduceMotion ? 0.2 : 0.45 }

    /// Marks the board at rest in `layout` once it has glided there, and lays it out at its size
    /// there (`boardFrame`). A layout that changes again first cancels the wait, so a window that
    /// grows in steps settles once, after the last.
    private func settle(in layout: MessagesLayout) async {
        if glide(to: layout) != nil {
            do { try await Task.sleep(for: .seconds(glideTime)) } catch { return }
        }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { boardFrame = layout.boardSize }
        withAnimation(.easeOut(duration: 0.15)) { settled = layout }
    }

    /// Lays everything out again in a window that has stayed shorter, as one on an iPad may be made:
    /// one on its way down the screen does not stop there (`layout(in:)`).
    private func fit(_ size: CGSize) async {
        guard let settled, settled.arrangement != .menuCompact, size.height > 0, size != settled.size else { return }
        do { try await Task.sleep(for: .seconds(2)) } catch { return }
        guard settled == self.settled else { return }
        boardFrame = nil
        self.settled = nil
    }

    // MARK: - The board

    private func board(_ layout: MessagesLayout) -> some View {
        let isTable = layout.arrangement == .table
        let movable: Set<Side> = isTable && scene.table?.canMove == true ? [scene.boardSide] : []
        let frame = boardFrame ?? layout.boardSize
        // From the first as the window opens: nothing glides then.
        let isAtRest = settled == nil || settled == layout
        return BoardView(
            game: scene.boardGame, orientation: scene.boardSide, movable: movable,
            showsLegalMoves: showsLegalMoves, showsCoordinates: showsCoordinates && isTable && isAtRest,
            // In the menus the menu says what happened (`MessagesMenuPanel`).
            lowMotion: lowMotion, speech: isTable ? .everyStep : .nothing, onMove: { scene.table?.play($0) }
        )
        .frame(width: frame.width, height: frame.height)
        .scaleEffect(
            x: frame.width > 0 ? layout.boardSize.width / frame.width : 1,
            y: frame.height > 0 ? layout.boardSize.height / frame.height : 1)
        .rotationEffect(layout.boardAngle)
        .position(layout.boardCenter)
        // In the menus it is a picture of the game, and the way to it.
        .allowsHitTesting(isTable)
        .accessibilityHidden(!isTable)
    }

    // MARK: - Round it

    @ViewBuilder
    private func around(_ layout: MessagesLayout) -> some View {
        // One name for the menus and a game, so that it stays at the top when a game opens.
        MessagesTitleName(scale: layout.nameScale)
            .position(layout.nameCenter)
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
        // One king too, which goes from beside the name to the opponent's bar when a game against
        // someone playing White opens, over whatever is between, and back when it is put away:
        // left beside the name, it made three kings on the screen (Sawyer, December 2026). Where
        // the player here plays White it fades out where it stands, and in again beside the name,
        // and their own bar draws its king (`MessagesLayout.showsKing`).
        //
        // It only glides there. It was carried as a piece is picked up, larger and on a shadow, and
        // set down when the board was at rest; Sawyer had that taken off for now, on 28 December
        // 2026. The commented lines bring it back.
        if layout.showsKing {
            // let carried = !(lowMotion || reduceMotion) && settled.map { $0.kingInBar != layout.kingInBar } == true
            MessagesTitleKing()
                // .scaleEffect(carried ? MessagesTitle.carriedScale : 1)
                // .shadow(color: .black.opacity(carried ? 0.4 : 0), radius: 4, y: 4)
                // .animation(.snappy(duration: 0.2), value: carried)
                .frame(width: layout.kingSide, height: layout.kingSide)
                .position(layout.kingCenter)
                .allowsHitTesting(false)
                .transition(Self.kingFades)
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
            toWindowMiddle: layout.menu.midX - layout.size.width / 2,
            windowLineWidth: max(0, layout.size.width - 32), statusRaise: layout.statusRaise,
            start: scene.startGame, open: scene.openBoard
        )
        // At full height Start Game stands at the menu's top, whatever the line under it says.
        .frame(width: layout.menu.width, height: layout.menu.height, alignment: isLarge ? .top : .center)
        .position(x: layout.menu.midX, y: layout.menu.midY)
        .transition(Self.menuGoes)
        if !isLarge, scene.menu == .waiting {
            MessagesWaitingLine()
                .frame(width: max(0, layout.size.width - 32))
                .position(layout.waitingLine)
                // The board under it is the way to the game.
                .allowsHitTesting(false)
                .transition(Self.menuGoes)
        }
    }

    /// The menu as a game opens: gone quickly, before the board is far on its way to the middle.
    /// Over the whole glide it lingered on the board coming up under it (Sawyer, December 2026).
    /// When the game is put away it comes back with the board.
    private static let menuGoes = AnyTransition.asymmetric(
        insertion: .opacity, removal: .opacity.animation(.easeOut(duration: 0.12)))

    /// The title's king where the player here plays White: gone as the name sets off for the top
    /// row, so that it is not left behind there, and back as the name comes to it again.
    private static let kingFades = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeIn(duration: 0.2).delay(0.2)),
        removal: .opacity.animation(.easeOut(duration: 0.2)))

    /// Round a game, after the board has set off for the middle. Gone quickly when the game is put
    /// away, as the menu goes when one opens: it lingered over the menu coming back.
    private static let afterTheBoard = AnyTransition.asymmetric(
        insertion: .opacity.animation(.easeInOut(duration: 0.25).delay(0.15)),
        removal: .opacity.animation(.easeOut(duration: 0.12)))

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
                taken: material.taken(by: seat), lead: material.lead(of: seat), note: note(for: seat, at: table),
                // The title's king stands in the opponent's bar when they play White.
                drawsKing: seat == table.side || !layout.kingInBar
            )
            .frame(width: layout.barWidth)
            .position(
                x: layout.size.width / 2,
                y: seat == table.side ? layout.playerBarY : layout.opponentBarY)
            .transition(Self.afterTheBoard)
        }
    }

    /// What the game says of a side, as it stands: lit for the side to move, and the score once
    /// it is over, with "Resigned" beside the score of whoever gave it up. Nothing until the last
    /// move has been shown being played, and then what it leaves: as the board stands before it,
    /// the opponent is to move, and their dots went to "Your turn" as the window opened (Sawyer,
    /// December 2026).
    private func note(for seat: Side, at table: MessagesGameModel) -> MessagesSeatNote {
        guard !table.isBehind else { return .none }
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
        let isShown = scene.showsSettings
        return ZStack {
            if isShown {
                MessagesSettingsCard(isCompact: !scene.isExpanded, close: scene.closeSettings)
                    .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.25), value: isShown)
    }
}

/// When to play the last move of the bubble that was opened: the game changed, the window grew, or
/// it was first laid out.
private struct RevealKey: Equatable {
    let table: ObjectIdentifier?
    let isExpanded: Bool
    let isLaidOut: Bool
}
