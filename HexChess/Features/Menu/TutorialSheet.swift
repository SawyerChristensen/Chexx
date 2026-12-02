//
//  TutorialView.swift
//  HexChess
//
//  Created by Sawyer Christensen on 12/30/24.
//

import SwiftUI
import HexChessKit

struct TutorialSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    /// Separate from `body` deliberately: this view is one long VStack of Text, and adding an
    /// inline button chain to a view that size risks the Swift type-checker giving up — which
    /// is exactly what happened in `MainMenuView`.
    private var closeButton: some View {
        Button(action: { dismiss() }) {
            Text("Close")
                .font(.system(size: 32, weight: .semibold, design: .serif))
                .padding()
                .frame(minWidth: 189, maxHeight: 47)
                .background(Color.accentColor)
                .foregroundColor(colorScheme == .dark ? Color.black : Color.white)
                .clipShape(HexagonEdgeRectangleShape())
        }
        .crossPlatformHoverEffect()
        .padding(.vertical, 24)
    }

    var body: some View {
        VStack(spacing: 0) {
        ScrollView {
            VStack(alignment: .center, spacing: 10) {
                Text("How to Play Hexagonal Chess")
                    .font(.largeTitle)
                    .fontWeight(.semibold)
                    .padding(.top, 20)
                    .multilineTextAlignment(.center)
                
                Text("Glińkski's Variant")
                    .font(.title3)
                    .fontWeight(.medium)
                    .italic()
                
                Divider()
                    .padding(10)
                
                Text("1. Introduction")
                    .font(.title2)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Text("      The most popular form of hexagonal chess was created by Władysław Gliński in 1936. During its peak in Eastern Europe there were once more than half a million players of Gliński's game. While many variants have since been created, Gliński's remains the most popular. It is played similarly to regular chess, albeit with some notable differences.")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 10)
                
                Text("2. Piece Movement")
                    .font(.title2)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(5)
                
                Text("The Rook")
                    .font(.title2)
                    .italic()
                
                Text("      The rook moves orthogonally in straight lines. This means the rook moves across the edges of each tile. Because a hexagon has six edges instead of a square's four, there are six possible directions the rook can move in hexagonal chess.")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Image("RookMovement")
                    .resizable()
                    .scaledToFit()
                    .padding(10)
                
                Divider()
                    .padding(10)
                
                Text("The Bishop")
                    .font(.title2)
                    .italic()
                
                Text("      The bishop moves along the diagonals (towards the corners of its tile rather than its edges) and always stays on its color. Since a hexagon has six corners, there are six possible diagonal directions. Note that in hexagonal chess, the corners of hexagons diagonal to each other do not touch.")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Image("BishopMovement")
                    .resizable()
                    .scaledToFit()
                    .padding(10)
                 
                 Divider()
                     .padding(10)
                 
                 Text("The Queen")
                     .font(.title2)
                     .italic()
                 
                 Text("      The queen combines the orthogonal movement of the rook with the diagonal movement of the bishop, granting her a total of 12 possible directions. As in standard chess, the queen remains the most dangerous and valuable piece on the board.")
                     .font(.body)
                     .frame(maxWidth: .infinity, alignment: .leading)
                 
                 Image("QueenMovement")
                     .resizable()
                     .scaledToFit()
                     .padding(10)
                    
                Divider()
                    .padding(10)
                
                Text("The King")
                    .font(.title2)
                    .italic()
                
                Text("      The king moves similarly to the queen, but can only move one tile in any direction. A beginner's mistake is forgetting about the one-tile diagonal movement, as those tiles do not share an edge with the king's tile.")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Image("KingMovement")
                    .resizable()
                    .scaledToFit()
                    .padding(10)
                
                Divider()
                    .padding(10)
                
                Text("The Knight")
                    .font(.title2)
                    .italic()
                
                Text("      The knight moves in a slightly obtuse L-shape. It travels two tiles orthogonally (across edges) and then one tile to the left or right. The knight is the only piece that can jump over other pieces to reach its destination.")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Image("KnightMovement")
                    .resizable()
                    .scaledToFit()
                    .padding(10)
                
                Divider()
                    .padding(10)
                
                Text("The Pawn")
                    .font(.title2)
                    .italic()
                
                Text("      The pawn advances one tile at a time along the columns, with the option to advance two tiles on its first move. It can still be captured en passant. It captures pieces to its immediate left and right (not \"diagonally\" in the hexagonal sense) and can be promoted to any other piece upon reaching the last row.")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Image("PawnMovement")
                    .resizable()
                    .scaledToFit()
                    .padding(10)
                
                Divider()
                    .padding(10)
                
                Text("3. Other Differences")
                    .font(.title2)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                
                Text("      There is no castling in hexagonal chess. There are also nine pawns instead of eight, as well as three bishops (one for each color) instead of the usual two.")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Image("StartingPositions")
                    .resizable()
                    .scaledToFit()
                    .padding(10)
                
                Text("      All legal moves are highlighted by default when playing in any mode. To disable this, simply toggle the \"Show Legal Moves\" option in settings. When playing in the \"Pass & Play\" mode, the board rotates after each player's turn. To make this rotation instant, enable the \"Low Motion\" option in settings.")
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                
                Divider()
                    .padding(10)
                
                Text("4. Acknowledgements")
                    .font(.title2)
                    .fontWeight(.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                
                Text("      Original Rules by Władysław Gliński")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .italic()
                
                Text("      iOS App by Sawyer Christensen")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .italic()
                
                Text("      Pieces by Cburnett, CC BY-SA 3.0, via Wikimedia Commons")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .italic()
                
                Text("      Main Menu Theme - Habanera by Georges Bizet, via the YouTube Audio Library")
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .italic()

            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)

        // iOS only. On macOS the rules open as their own window (see `HexChessApp`), which comes
        // with a close button in its title bar and can be clicked away from, so an in-content
        // button would just be clutter.
        //
        // This view used to have no way out at all on macOS: its toolbar was commented out,
        // stub action and all, and a SwiftUI `.sheet` is an AppKit modal sheet there — clicking
        // the window behind it does nothing. Opening the rules trapped you until you quit.
        #if !os(macOS)
        closeButton
        #endif
        }
        .navigationTitle("Tutorial")
    }
}

#if os(macOS)
/// Identifies the rules window scene declared in `HexChessApp`.
///
/// The rules are a window on macOS rather than a sheet: a sheet is modal, so it cannot be
/// clicked away from, and a document this long needs a close affordance that does not depend on
/// scrolling to the end to find it.
enum RulesWindow {
    static let id = "rules"
}
#endif

struct TutorialView_Previews: PreviewProvider {
    static var previews: some View {
        TutorialSheet()
    }
}
