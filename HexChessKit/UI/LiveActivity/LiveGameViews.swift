import HexChessCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// What a Live Activity is drawn in: the board's colours on a dark ground. The theme is the one
/// chosen when the game started (`GameLiveActivityAttributes.theme`), which the widget puts in the
/// environment.
public enum LiveGameStyle {
    public static let background = Color.black.opacity(0.8)
    static let gold = Color(red: 1, green: 0.8, blue: 0.25)
    /// The last move, over the board's warm tiles and its pieces.
    static let arrow = Color(red: 0.93, green: 0.4, blue: 0.08).opacity(0.85)
}

extension LiveGame {
    /// Where the game stands, in one colour wherever it is said: white for this player's move, the
    /// theme's accent while the opponent's is awaited, gold for a win and a check's red for a loss.
    func tint(in theme: AppTheme) -> Color {
        switch result {
        case .won: LiveGameStyle.gold
        case .lost: BoardTheme.check
        case .drawn: .white
        case nil: isYourMove ? .white : theme.accent
        }
    }
}

/// The Lock Screen's Live Activity: the board, and beside it, centred, the opponent, whose turn it
/// is and the last move, or how the game ended.
public struct LiveGameBanner: View {
    let game: LiveGame
    let photo: Data?

    /// `photo` is the opponent's, a small JPEG.
    public init(game: LiveGame, photo: Data? = nil) {
        self.game = game
        self.photo = photo
    }

    private static let board: CGFloat = 124
    /// A little taller than the board, which stands at its middle: the Lock Screen gives a Live
    /// Activity at most 160 points.
    private static let column: CGFloat = 136
    /// How far left of the middle the text stands.
    private static let nudge: CGFloat = 4

    public var body: some View {
        HStack(spacing: 16) {
            LiveGameBoard(game: game)
                .frame(width: Self.board, height: Self.board)
            // Every headline one size, which "Waiting on Sam…" fits beside the board: at a larger
            // one it shrank to fit and stood smaller than "Your turn!". Without the opponent's row
            // above it, the waiting headline stands further from the move.
            LiveGameText(
                game: game, photo: photo, spacing: game.isOpponentsMove ? 18 : 10, photoSize: 34,
                nameFont: .headline, headlineFont: .title2, pieceSize: 34)
                .frame(height: Self.column)
                // A teensy bit left of the middle of what the board leaves (Sawyer, December
                // 2026). Moved, not narrowed, so what fits on a line is unchanged.
                .offset(x: -Self.nudge)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(game.spokenSummary)
    }
}

/// The text beside the board, centred: the opponent over whose turn it is over the last move, an
/// equal gap apart and together at the middle. While the opponent is to move the headline names
/// them, and they are left out.
struct LiveGameText: View {
    let game: LiveGame
    let photo: Data?
    let spacing: CGFloat
    let photoSize: CGFloat
    let nameFont: Font
    let headlineFont: Font
    let pieceSize: CGFloat

    var body: some View {
        VStack(spacing: spacing) {
            if !game.isOpponentsMove {
                LiveGameOpponent(game: game, photo: photo, size: photoSize)
                    .font(nameFont)
            }
            LiveGameHeadline(game: game, font: headlineFont)
            LiveGameLastMove(game: game, pieceSize: pieceSize)
                .font(.callout)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

/// The Dynamic Island, opened: the board, from the top of its leading side, beside the camera. Its
/// side is no wider than the board, so that the text has the rest.
public struct LiveGameIslandBoard: View {
    let game: LiveGame

    public init(game: LiveGame) { self.game = game }

    /// As tall as the island lets it be beside the camera: the island is 160 points at most.
    public static let size: CGFloat = 126

    public var body: some View {
        LiveGameBoard(game: game)
            .frame(width: Self.size, height: Self.size)
    }
}

/// The Dynamic Island's text, in its trailing side, under the camera: whose turn it is over the last
/// move, at the board's middle. The opponent's photo and name are left out: under the camera, three
/// lines sit low beside the board and close together.
public struct LiveGameIslandColumn: View {
    let game: LiveGame

    public init(game: LiveGame) { self.game = game }

    /// How far below the board's top this side starts, under the camera.
    private static let underCamera: CGFloat = 24
    /// Centred on the board, as far above its middle as below, while what it says fits; longer, it
    /// grows down from under the camera rather than squeeze.
    private static let height = LiveGameIslandBoard.size - 2 * underCamera

    public var body: some View {
        // "Waiting on Sam…" takes two lines and a closer gap; a one-line headline stands further
        // from the move.
        VStack(spacing: game.isOpponentsMove ? 10 : 16) {
            LiveGameHeadline(game: game, font: .title3)
            LiveGameLastMove(game: game, pieceSize: 34)
                .font(.body)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .frame(minHeight: Self.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(game.spokenSummary)
    }
}

/// The opponent's name beside their Game Center photo, or, for a player without one, their king,
/// which says which side they play.
struct LiveGameOpponent: View {
    let game: LiveGame
    let photo: Data?
    let size: CGFloat

    /// `photo` is a small JPEG; `size` is the photo's.
    init(game: LiveGame, photo: Data? = nil, size: CGFloat = 24) {
        self.game = game
        self.photo = photo
        self.size = size
    }

    var body: some View {
        HStack(spacing: 8) {
            if let photo, let picture = Image(jpeg: photo) {
                picture
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 0.5))
            } else if let rules = game.rules, let king = rules.pieces.first(where: \.isRoyal) {
                LiveGamePiece(piece: Piece(game.side.opponent, king.id), rules: rules, size: size)
            }
            Text(game.opponentName)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

/// "Your turn!", or what else the game is waiting for or came to, in its colour (`tint`).
struct LiveGameHeadline: View {
    let game: LiveGame
    let font: Font

    @Environment(\.appTheme) private var theme

    var body: some View {
        Text(game.headline)
            .font(font.weight(.bold))
            .foregroundStyle(game.tint(in: theme))
            .lineLimit(2)
            .minimumScaleFactor(0.6)
    }
}

/// The last move, after the piece that made it, and a check at the end of its sentence, as a
/// move's notation ends in "+": on a line of its own it would not fit beside the board.
struct LiveGameLastMove: View {
    let game: LiveGame
    let pieceSize: CGFloat

    var body: some View {
        if let line = sentence {
            HStack(spacing: 6) {
                if let rules = game.rules, let piece = game.movedPiece(in: rules) {
                    LiveGamePiece(piece: piece, rules: rules, size: pieceSize)
                }
                line
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var sentence: Text? {
        let check = Text(packageString("Check!")).fontWeight(.bold).foregroundStyle(BoardTheme.check)
        switch (game.moveLine, game.isCheck) {
        case (let move?, true): return Text(move).italic().foregroundStyle(.secondary) + Text(" ") + check
        case (let move?, false): return Text(move).italic().foregroundStyle(.secondary)
        case (nil, true): return check
        case (nil, false): return nil
        }
    }
}

/// A piece off the board. A black one is outlined in white, so that it shows on the dark: its
/// silhouette, a little to each side of it, behind it.
struct LiveGamePiece: View {
    let piece: Piece
    let rules: Variant
    let size: CGFloat

    var body: some View {
        let image = PieceImage(piece: piece, variant: rules)
        ZStack {
            if piece.side == .black {
                let width = max(1, size * 0.04)
                ForEach(0..<8, id: \.self) { step in
                    let angle = Double(step) * .pi / 4
                    Color.white
                        .mask(image)
                        .offset(x: cos(angle) * width, y: sin(angle) * width)
                }
            }
            image
        }
        .frame(width: size, height: size)
    }
}

extension Image {
    /// A photo the app sent with the Live Activity.
    init?(jpeg data: Data) {
        #if canImport(UIKit)
        guard let image = UIImage(data: data) else { return nil }
        self.init(uiImage: image)
        #elseif canImport(AppKit)
        guard let image = NSImage(data: data) else { return nil }
        self.init(nsImage: image)
        #endif
    }
}

/// The Dynamic Island's left corner, and the whole of it when another activity shares it: a
/// tile in the colour of where the game stands.
public struct LiveGameMark: View {
    let game: LiveGame

    @Environment(\.appTheme) private var theme

    public init(game: LiveGame) { self.game = game }

    public var body: some View {
        Hexagon()
            .fill(game.tint(in: theme))
            .frame(width: 18, height: 18)
            .accessibilityLabel(game.headline)
    }
}

/// The Dynamic Island's right corner: "Your turn!", an hourglass while the opponent thinks, or the
/// result.
public struct LiveGameShortStatus: View {
    let game: LiveGame

    @Environment(\.appTheme) private var theme

    public init(game: LiveGame) { self.game = game }

    public var body: some View {
        Group {
            if let status = game.shortStatus {
                Text(status)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Image(systemName: "hourglass")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(game.tint(in: theme))
        .accessibilityLabel(game.headline)
    }
}
