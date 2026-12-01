//
//  MoveGenerator.swift
//  HexChess
//
//  Created by Sawyer Christensen on 7/4/24.
//
//  Was PieceRules.swift: twenty-odd free functions in the global namespace, each existing twice —
//  once taking a `(Int, Int)` tuple and once taking an algebraic `String` that parsed its
//  arguments and handed them to the tuple version. Phase 2 of REFACTOR_PLAN.md collapsed that
//  pairing onto `Square` (see Domain.swift for why the notation string is computed, not stored)
//  and gathered what was left under this one namespace.
//
//  Built into both the app and the HexChessMessages iMessage extension.
//

import Foundation
import SpriteKit

/// Glinski's movement rules: which squares a piece may move to, and whether a king is attacked.
///
/// Stateless by design — every function takes the `GameState` it reads. The ones that take it
/// `inout` do so because they simulate a move with `makeMove`/`unmakeMove` and put the board back
/// before returning, not because they change anything a caller can observe.
public enum MoveGenerator {
    /// Every square `color`'s piece of `type` standing on `square` may legally move to.
    ///
    /// The `switch` is exhaustive, which is the point of the typed domain: it used to end in a
    /// `default:` returning no moves, so a mistyped piece name produced a legal position in which
    /// that piece had nowhere to go rather than a compile error.
    ///
    /// Pass `skipKingCheck` to get pseudo-legal moves — moves that ignore whether they leave the
    /// mover's own king in check.
    public static func validMoves(for color: PieceColor, type: PieceType, at square: Square, in gameState: inout GameState, skipKingCheck: Bool = false) -> [Square] {
        var possibleMoves: [Square] = []

        switch type {
        case .pawn:
            possibleMoves = pawnMoves(color, at: square, in: gameState)
        case .rook:
            possibleMoves = rookMoves(color, at: square, in: gameState)
        case .bishop:
            possibleMoves = bishopMoves(color, at: square, in: gameState)
        case .queen:
            // Rook- and bishop-direction destinations for a queen never overlap, so no dedup is needed.
            possibleMoves = rookMoves(color, at: square, in: gameState) + bishopMoves(color, at: square, in: gameState)
        case .king:
            possibleMoves = kingMoves(color, at: square, in: gameState)
        case .knight:
            possibleMoves = knightMoves(color, at: square, in: gameState)
        }

        if skipKingCheck { //this adds overhead (albiet very little) for one silly achievement (hextreme_measures). there might be a better way, but it also might not be worth it
            return possibleMoves // check up on this ^ (is skipKingCheck still needed?)
        } else { //normally this executes
            return filterMovesThatExposeKing(possibleMoves, for: color, at: square, in: &gameState)
        }
    }

    public static func pawnMoves(_ color: PieceColor, at square: Square, in gameState: GameState) -> [Square] {
        let columns = hexColumns
        var validBoardMoves: [Square] = []
        let (colIndex, rowIndex) = (square.col, square.row)

        if color == .white {
            // Move up 1
            if Square(col: colIndex, row: rowIndex + 1).isOnBoard,
               gameState[colIndex, rowIndex + 1] == nil { //cannot capture straight, needs to be empty
                validBoardMoves.append(Square(col: colIndex, row: rowIndex + 1))

                // If it hasn't moved at all, bonus move!
                if gameState[colIndex, rowIndex]?.hasMoved == false,
                   gameState[colIndex, rowIndex + 2] == nil {
                    validBoardMoves.append(Square(col: colIndex, row: rowIndex + 2)) // opening bonus 2 tiles!
                }
            }
            // Capture logic for left and right
            if colIndex < 5 { // Left side of board
                //left on left
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //right on left
                if Square(col: colIndex + 1, row: rowIndex + 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex + 1]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex + 1))
                }
                //en passant left on left
                if Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex - 1]?.color == .black 
                    && gameState[colIndex - 1, rowIndex - 1]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex)) //looking below, capturing above
                }
                //en passant right on left
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .black
                    && gameState[colIndex + 1, rowIndex]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex + 1))//looking below, capturing above
                }
            } else if colIndex == 5 { // Center of board
                //left on center
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //right on center
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
                //en passant left on center
                if Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex - 1]?.color == .black
                    && gameState[colIndex - 1, rowIndex - 1]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //en passant right on center
                if Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex - 1]?.color == .black 
                    && gameState[colIndex + 1, rowIndex - 1]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
            } else { // Right side of board
                //left on right
                if Square(col: colIndex - 1, row: rowIndex + 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex + 1]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex + 1))
                }
                //right on right
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
                //en passant left on right
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .black 
                    && gameState[colIndex - 1, rowIndex]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex + 1))
                }
                //en passant right on right
                if Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex - 1]?.color == .black 
                    && gameState[colIndex + 1, rowIndex - 1]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
            }
        }

        if color == .black {
            // Move down 1
            if Square(col: colIndex, row: rowIndex - 1).isOnBoard,
               gameState[colIndex, rowIndex - 1] == nil {
                validBoardMoves.append(Square(col: colIndex, row: rowIndex - 1))

                // If it hasn't moved at all, bonus move!
                if gameState[colIndex, rowIndex]?.hasMoved == false,
                   gameState[colIndex, rowIndex - 2] == nil {
                    validBoardMoves.append(Square(col: colIndex, row: rowIndex - 2)) // opening bonus 2 tiles!
                }
            }
            // Capture logic for left and right
            if colIndex < 5 { // Left side of board
                //left on left
                if Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
                }
                //right on left
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
                //en passant left on left
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .white 
                    && gameState[colIndex - 1, rowIndex]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
                }
                //en passant right on left
                if Square(col: colIndex + 1, row: rowIndex + 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex + 1]?.color == .white
                    && gameState[colIndex + 1, rowIndex + 1]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
            } else if colIndex == 5 { // Center of board
                //left on center
                if Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
                }
                //right on center
                if Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
                }
                //en passant left on center
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .white 
                    && gameState[colIndex - 1, rowIndex]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
                }
                //en passant right on center
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .white
                    && gameState[colIndex + 1, rowIndex]?.isEnPassantTarget == true {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
                }
            } else { // Right side of board
                //left on right
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //right on right
                if colIndex + 1 < columns.count,
                   Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
                }
                //en passant left on right
                if Square(col: colIndex - 1, row: rowIndex + 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex + 1]?.color == .white 
                    && gameState[colIndex - 1, rowIndex + 1]?.isEnPassantTarget == true  {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //en passant right on right
                if colIndex + 1 < columns.count,
                   Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .white 
                    && gameState[colIndex + 1, rowIndex]?.isEnPassantTarget == true  {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
                }
            }
        }
        return validBoardMoves
    }

    public static func rookMoves(_ color: PieceColor, at square: Square, in gameState: GameState) -> [Square] {
        var validBoardMoves: [Square] = []
        let (colIndex, rowIndex) = (square.col, square.row)

        // Rook moves in four directions: up, down, left, right

        // Move up
        var counter = 1
        while Square(col: colIndex, row: rowIndex + counter).isOnBoard {
            if gameState[colIndex, rowIndex + counter] == nil {
                validBoardMoves.append(Square(col: colIndex, row: rowIndex + counter))
            } else if gameState[colIndex, rowIndex + counter]?.color == color {
                break
            } else {
                validBoardMoves.append(Square(col: colIndex, row: rowIndex + counter))
                break
            }
            counter += 1
        }

        // Move down
        counter = 1
        while Square(col: colIndex, row: rowIndex - counter).isOnBoard {
            if gameState[colIndex, rowIndex - counter] == nil {
                validBoardMoves.append(Square(col: colIndex, row: rowIndex - counter))
            } else if gameState[colIndex, rowIndex - counter]?.color == color {
                break
            } else {
                validBoardMoves.append(Square(col: colIndex, row: rowIndex - counter))
                break
            }
            counter += 1
        }

        // Move up left...
        counter = 1

            // ...on the right side of the board
            while colIndex - counter >= 5 && Square(col: colIndex - counter, row: rowIndex + counter).isOnBoard {
                if gameState[colIndex - counter, rowIndex + counter] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex + counter))
                } else if gameState[colIndex - counter, rowIndex + counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex + counter))
                    break
                }
                counter += 1
            }

            // ...on the middle/left side of the board
            var new_starting_row = rowIndex + counter - 1
            while colIndex - counter < 5 && Square(col: colIndex - counter, row: new_starting_row).isOnBoard {
                if gameState[colIndex - counter, new_starting_row] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row))
                } else if gameState[colIndex - counter, new_starting_row]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row))
                    break
                }
                counter += 1
                }

        // Move up right...
        counter = 1
    
            // ...on the left side of the board
            while colIndex + counter <= 5 && Square(col: colIndex + counter, row: rowIndex + counter).isOnBoard {
                if gameState[colIndex + counter, rowIndex + counter] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex + counter))
                } else if gameState[colIndex + counter, rowIndex + counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex + counter))
                    break
                }
                counter += 1
            }

            // ...on the middle/right side of the board
            new_starting_row = rowIndex + counter - 1
            while colIndex + counter > 5 && Square(col: colIndex + counter, row: new_starting_row).isOnBoard {
                if gameState[colIndex + counter, new_starting_row] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row))
                } else if gameState[colIndex + counter, new_starting_row]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row))
                    break
                }
                counter += 1
            }
    
        // Move down left...
        counter = 1
    
            // ...on the right side of the board
            while colIndex - counter >= 5 && Square(col: colIndex - counter, row: rowIndex).isOnBoard {
                if gameState[colIndex - counter, rowIndex] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex))
                } else if gameState[colIndex - counter, rowIndex]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex))
                    break
                }
                counter += 1
            }

            // ...on the middle/left side of the board
            new_starting_row = rowIndex + counter - 1
            while colIndex - counter < 5 && Square(col: colIndex - counter, row: new_starting_row - counter).isOnBoard {
                if gameState[colIndex - counter, new_starting_row - counter] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row - counter))
                } else if gameState[colIndex - counter, new_starting_row - counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row - counter))
                    break
                }
                counter += 1
            }

        // Move down right...
        counter = 1
    
            // ...on the left side of the board
            while colIndex + counter <= 5 && Square(col: colIndex + counter, row: rowIndex).isOnBoard {
                if gameState[colIndex + counter, rowIndex] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex))
                } else if gameState[colIndex + counter, rowIndex]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex))
                    break
                }
                counter += 1
            }
    
            // ...on the middle/right side of the board
            new_starting_row = rowIndex + counter - 1
            while colIndex + counter > 5 && Square(col: colIndex + counter, row: new_starting_row - counter).isOnBoard {
                if gameState[colIndex + counter, new_starting_row - counter] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row - counter))
                } else if gameState[colIndex + counter, new_starting_row - counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row - counter))
                    break
                }
                counter += 1
            }

        return validBoardMoves
    }

    public static func bishopMoves(_ color: PieceColor, at square: Square, in gameState: GameState) -> [Square] {
        var validBoardMoves: [Square] = []
        let (colIndex, rowIndex) = (square.col, square.row)

        // Bishop moves in six diagonal directions: up left, up right, down left, down right, perfect left, perfect right
    
        // Move up left diagonal...
        var counter = 1
        var downCounter = 1
    
            // ...on the right side of the board
            while colIndex - counter >= 5 && Square(col: colIndex - counter, row: rowIndex + (counter * 2)).isOnBoard {
                if gameState[colIndex - counter, rowIndex + (counter * 2)] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex + (counter * 2)))
                } else if gameState[colIndex - counter, rowIndex + (counter * 2)]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex + (counter * 2)))
                    break
                }
                counter += 1
            }
        
            // ...on the middle/left side of the board
            var new_starting_row = rowIndex + counter - 1
            while colIndex - counter < 5 && Square(col: colIndex - counter, row: new_starting_row + counter).isOnBoard {
                if gameState[colIndex - counter, new_starting_row + counter] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row + counter))
                } else if gameState[colIndex - counter, new_starting_row + counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row + counter))
                    break
                }
                counter += 1
            }
    
        // Move up right diagonal...
        counter = 1
    
            // ...on the left side of the board
            while colIndex + counter <= 5 && Square(col: colIndex + counter, row: rowIndex + (counter * 2)).isOnBoard {
                if gameState[colIndex + counter, rowIndex + (counter * 2)] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex + (counter * 2)))
                } else if gameState[colIndex + counter, rowIndex + (counter * 2)]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex + (counter * 2)))
                    break
                }
                counter += 1
            }

            // ...on the middle/right side of the board
            new_starting_row = rowIndex + counter - 1
            while colIndex + counter > 5 && Square(col: colIndex + counter, row: new_starting_row + counter).isOnBoard {
                if gameState[colIndex + counter, new_starting_row + counter] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row + counter))
                } else if gameState[colIndex + counter, new_starting_row + counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row + counter))
                    break
                }
                counter += 1
            }
    
        // Move down left diagonal...
        counter = 1
        downCounter = 1
    
            // ...on the right side of the board
            while colIndex - counter >= 5 && Square(col: colIndex - counter, row: rowIndex - counter).isOnBoard {
                if gameState[colIndex - counter, rowIndex - counter] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex - counter))
                } else if gameState[colIndex - counter, rowIndex - counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: rowIndex - counter))
                    break
                }
                counter += 1
            }

            // ...on the middle/left side of the board
            new_starting_row = rowIndex - counter + 1
            while colIndex - counter < 5 && Square(col: colIndex - counter, row: new_starting_row - (downCounter * 2)).isOnBoard {
                if gameState[colIndex - counter, new_starting_row - (downCounter * 2)] == nil {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row - (downCounter * 2)))
                } else if gameState[colIndex - counter, new_starting_row - (downCounter * 2)]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - counter, row: new_starting_row - (downCounter * 2)))
                    break
                }
                counter += 1
                downCounter += 1
            }
    
        // Move down right diagonal...
        counter = 1
        downCounter = 1
    
            // ...on the left side of the board
            while colIndex + counter <= 5 && Square(col: colIndex + counter, row: rowIndex - counter).isOnBoard {
                if gameState[colIndex + counter, rowIndex - counter] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex - counter))
                } else if gameState[colIndex + counter, rowIndex - counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: rowIndex - counter))
                    break
                }
                counter += 1
            }

            // ...on the middle/right side of the board
            new_starting_row = rowIndex - counter + 1
            while colIndex + counter > 5 && Square(col: colIndex + counter, row: new_starting_row - (downCounter * 2)).isOnBoard {
                if gameState[colIndex + counter, new_starting_row - (downCounter * 2)] == nil {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row - (downCounter * 2)))
                } else if gameState[colIndex + counter, new_starting_row - (downCounter * 2)]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + counter, row: new_starting_row - (downCounter * 2)))
                    break
                }
                counter += 1
                downCounter += 1
            }
    
        // Move perfectly left...
        counter = 1
    
            // ...on the right side of the board
            while colIndex - (counter * 2) > 4 && Square(col: colIndex - (counter * 2), row: rowIndex + counter).isOnBoard {
                if gameState[colIndex - (counter * 2), rowIndex + counter] == nil {
                    validBoardMoves.append(Square(col: colIndex - (counter * 2), row: rowIndex + counter))
                } else if gameState[colIndex - (counter * 2), rowIndex + counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - (counter * 2), row: rowIndex + counter))
                    break
                }
                counter += 1
            }

            // ...crossing the middle column
            new_starting_row = rowIndex + counter - 1
            while colIndex - (counter * 2) == 4 && Square(col: colIndex - (counter * 2), row: new_starting_row).isOnBoard {
                if gameState[colIndex - (counter * 2), new_starting_row] == nil {
                    validBoardMoves.append(Square(col: colIndex - (counter * 2), row: new_starting_row))
                } else if gameState[colIndex - (counter * 2), new_starting_row]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - (counter * 2), row: new_starting_row))
                    break
                }
                counter += 1
            }

            // ...on the left side of the board
            new_starting_row = new_starting_row + counter - 1
            while colIndex - (counter * 2) < 4 && Square(col: colIndex - (counter * 2), row: new_starting_row - counter).isOnBoard {
                if gameState[colIndex - (counter * 2), new_starting_row - counter] == nil {
                    validBoardMoves.append(Square(col: colIndex - (counter * 2), row: new_starting_row - counter))
                } else if gameState[colIndex - (counter * 2), new_starting_row - counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex - (counter * 2), row: new_starting_row - counter))
                    break
                }
                counter += 1
            }
    
        // Move perfectly right...
        counter = 1
    
            // ...on the left side of the board
            while colIndex + (counter * 2) < 6 && Square(col: colIndex + (counter * 2), row: rowIndex + counter).isOnBoard {
                if gameState[colIndex + (counter * 2), rowIndex + counter] == nil {
                    validBoardMoves.append(Square(col: colIndex + (counter * 2), row: rowIndex + counter))
                } else if gameState[colIndex + (counter * 2), rowIndex + counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + (counter * 2), row: rowIndex + counter))
                    break
                }
                counter += 1
            }

            // ...crossing the middle column
            new_starting_row = rowIndex + counter - 1
            while colIndex + (counter * 2) == 6 && Square(col: colIndex + (counter * 2), row: new_starting_row).isOnBoard {
                if gameState[colIndex + (counter * 2), new_starting_row] == nil {
                    validBoardMoves.append(Square(col: colIndex + (counter * 2), row: new_starting_row))
                } else if gameState[colIndex + (counter * 2), new_starting_row]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + (counter * 2), row: new_starting_row))
                    break
                }
                counter += 1
            }

            // ...on the right side of the board
            new_starting_row = new_starting_row + counter - 1
            while colIndex + (counter * 2) > 6 && Square(col: colIndex + (counter * 2), row: new_starting_row - counter).isOnBoard {
                if gameState[colIndex + (counter * 2), new_starting_row - counter] == nil {
                    validBoardMoves.append(Square(col: colIndex + (counter * 2), row: new_starting_row - counter))
                } else if gameState[colIndex + (counter * 2), new_starting_row - counter]?.color == color {
                    break
                } else {
                    validBoardMoves.append(Square(col: colIndex + (counter * 2), row: new_starting_row - counter))
                    break
                }
                counter += 1
            }

        return validBoardMoves
    }

    public static func kingMoves(_ color: PieceColor, at square: Square, in gameState: GameState) -> [Square] {
        var validBoardMoves: [Square] = []
        let (colIndex, rowIndex) = (square.col, square.row)

        // King moves one tile in all directions: up, down, left, right, up left, up right, down left, down right, up diagonal left, up diagonal right, down diagonal left, and down diagonal right (12 total directions)

        // Move up
        if Square(col: colIndex, row: rowIndex + 1).isOnBoard {
            if gameState[colIndex, rowIndex + 1] == nil || gameState[colIndex, rowIndex + 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex, row: rowIndex + 1))
            }
        }

        // Move down
        if Square(col: colIndex, row: rowIndex - 1).isOnBoard {
            if gameState[colIndex, rowIndex - 1] == nil || gameState[colIndex, rowIndex - 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex, row: rowIndex - 1))
            }
        }

        // Move left
        if colIndex - 2 > 4 && Square(col: colIndex - 2, row: rowIndex + 1).isOnBoard {//on the right of the board
            if gameState[colIndex - 2, rowIndex + 1] == nil || gameState[colIndex - 2, rowIndex + 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 2, row: rowIndex + 1))
            }
        } else if colIndex - 2 == 4 && Square(col: colIndex - 2, row: rowIndex).isOnBoard {//crossing the midde column
            if gameState[colIndex - 2, rowIndex] == nil || gameState[colIndex - 2, rowIndex]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 2, row: rowIndex))
            }
        } else if colIndex - 2 < 4 && Square(col: colIndex - 2, row: rowIndex - 1).isOnBoard {// on the left of the board
            if gameState[colIndex - 2, rowIndex - 1] == nil || gameState[colIndex - 2, rowIndex - 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 2, row: rowIndex - 1))
            }
        }

        // Move right
        if colIndex + 2 < 6 && Square(col: colIndex + 2, row: rowIndex + 1).isOnBoard {//on the left of the board
            if gameState[colIndex + 2, rowIndex + 1] == nil || gameState[colIndex + 2, rowIndex + 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 2, row: rowIndex + 1))
            }
        } else if colIndex + 2 == 6 && Square(col: colIndex + 2, row: rowIndex).isOnBoard {//crossing the middle column
            if gameState[colIndex + 2, rowIndex] == nil || gameState[colIndex + 2, rowIndex]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 2, row: rowIndex))
            }
        } else if colIndex + 2 > 6 && Square(col: colIndex + 2, row: rowIndex - 1).isOnBoard {//on the right of the board
            if gameState[colIndex + 2, rowIndex - 1] == nil || gameState[colIndex + 2, rowIndex - 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 2, row: rowIndex - 1))
            }
        }

        // Move up left
        if colIndex - 1 >= 5 && Square(col: colIndex - 1, row: rowIndex + 1).isOnBoard {//on the right of the board
            if gameState[colIndex - 1, rowIndex + 1] == nil || gameState[colIndex - 1, rowIndex + 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex + 1))
            }
        } else if colIndex - 1 < 5 && Square(col: colIndex - 1, row: rowIndex).isOnBoard {//on the middle/left of the board
            if gameState[colIndex - 1, rowIndex] == nil || gameState[colIndex - 1, rowIndex]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
            }
        }

        // Move up right
        if colIndex + 1 <= 5 && Square(col: colIndex + 1, row: rowIndex + 1).isOnBoard {//on the left of the board
            if gameState[colIndex + 1, rowIndex + 1] == nil || gameState[colIndex + 1, rowIndex + 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex + 1))
            }
        } else if colIndex + 1 > 5 && Square(col: colIndex + 1, row: rowIndex).isOnBoard {//on right middle/right of the board
            if gameState[colIndex + 1, rowIndex] == nil || gameState[colIndex + 1, rowIndex]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
            }
        }

        // Move down left
        if colIndex - 1 >= 5 && Square(col: colIndex - 1, row: rowIndex).isOnBoard {//on the right of the board
            if gameState[colIndex - 1, rowIndex] == nil || gameState[colIndex - 1, rowIndex]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
            }
        } else if colIndex - 1 < 5 && Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard {// on the middle/left of the board
            if gameState[colIndex - 1, rowIndex - 1] == nil || gameState[colIndex - 1, rowIndex - 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
            }
        }

        // Move down right
        if colIndex + 1 <= 5 && Square(col: colIndex + 1, row: rowIndex).isOnBoard {//on the left of the board
            if gameState[colIndex + 1, rowIndex] == nil || gameState[colIndex + 1, rowIndex]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
            }
        } else if colIndex + 1 > 5 && Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard {//on the middle/right of the board
            if gameState[colIndex + 1, rowIndex - 1] == nil || gameState[colIndex + 1, rowIndex - 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
            }
        }
    
        // Move up left diagonal
        if colIndex - 1 >= 5 && Square(col: colIndex - 1, row: rowIndex + 2).isOnBoard {//on the right of the board
            if gameState[colIndex - 1, rowIndex + 2] == nil || gameState[colIndex - 1, rowIndex + 2]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex + 2))
            }
        } else if colIndex - 1 < 5 && Square(col: colIndex - 1, row: rowIndex + 1).isOnBoard {//on the middle/left of the board
            if gameState[colIndex - 1, rowIndex + 1] == nil || gameState[colIndex - 1, rowIndex + 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex + 1))
            }
        }
    
        // Move up right diagonal
        if colIndex + 1 <= 5 && Square(col: colIndex + 1, row: rowIndex + 2).isOnBoard {//on the left of the board
            if gameState[colIndex + 1, rowIndex + 2] == nil || gameState[colIndex + 1, rowIndex + 2]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex + 2))
            }
        } else if colIndex + 1 > 5 && Square(col: colIndex + 1, row: rowIndex + 1).isOnBoard {//on the middle/right of the board
            if gameState[colIndex + 1, rowIndex + 1] == nil || gameState[colIndex + 1, rowIndex + 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex + 1))
            }
        }
    
        // Move down left diagonal
        if colIndex - 1 >= 5 && Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard {//on the right of the board
            if gameState[colIndex - 1, rowIndex - 1] == nil || gameState[colIndex - 1, rowIndex - 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
            }
        } else if colIndex - 1 < 5 && Square(col: colIndex - 1, row: rowIndex - 2).isOnBoard {//on the middle/left of the board
            if gameState[colIndex - 1, rowIndex - 2] == nil || gameState[colIndex - 1, rowIndex - 2]?.color != color {
                validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 2))
            }
        }
    
        // Move down right diagonal
        if colIndex + 1 <= 5 && Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard {//on the left of the board
            if gameState[colIndex + 1, rowIndex - 1] == nil || gameState[colIndex + 1, rowIndex - 1]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
            }
        } else if colIndex + 1 > 5 && Square(col: colIndex + 1, row: rowIndex - 2).isOnBoard {//on the middle/right of the board
            if gameState[colIndex + 1, rowIndex - 2] == nil || gameState[colIndex + 1, rowIndex - 2]?.color != color {
                validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 2))
            }
        }
    
        return validBoardMoves
    }

    public static func knightMoves(_ color: PieceColor, at square: Square, in gameState: GameState) -> [Square] {
        var validBoardMoves: [Square] = []
        let (colIndex, rowIndex) = (square.col, square.row)

        func tryAddMove(col: Int, row: Int) {
            if Square(col: col, row: row).isOnBoard,
               gameState[col, row] == nil || gameState[col, row]?.color != color {
                validBoardMoves.append(Square(col: col, row: row))
            }
        }
    
        //this is the most complicated piece, a diagram of knight movement can be found at:
        //https://en.wikipedia.org/wiki/File:Glinski_Chess_Knight.svg

        // Move UP 2, UPPER LEFT 1...
        if colIndex > 5 {
            tryAddMove(col: colIndex - 1, row: rowIndex + 3)
        }
        if colIndex <= 5 {
            tryAddMove(col: colIndex - 1, row: rowIndex + 2)
        }

        // Move UP 2, UPPER RIGHT 1
        if colIndex >= 5 {
            tryAddMove(col: colIndex + 1, row: rowIndex + 2)
        }
        if colIndex < 5 {
            tryAddMove(col: colIndex + 1, row: rowIndex + 3)
        }

        // UPPER LEFT 2, UP 1
        if colIndex <= 5 {
            tryAddMove(col: colIndex - 2, row: rowIndex + 1)
        }
        if colIndex == 6 {
            tryAddMove(col: colIndex - 2, row: rowIndex + 2)
        }
        if colIndex >= 7 {
            tryAddMove(col: colIndex - 2, row: rowIndex + 3)
        }

        // UPPER RIGHT 2, UP 1
        if colIndex >= 5 {
            tryAddMove(col: colIndex + 2, row: rowIndex + 1)
        }
        if colIndex == 4 {
            tryAddMove(col: colIndex + 2, row: rowIndex + 2)
        }
        if colIndex <= 3 {
            tryAddMove(col: colIndex + 2, row: rowIndex + 3)
        }

        // UPPER LEFT 2, BOTTOM LEFT 1
        if colIndex <= 5 {
            tryAddMove(col: colIndex - 3, row: rowIndex - 1)
        }
        if colIndex == 6 {
            tryAddMove(col: colIndex - 3, row: rowIndex)
        }
        if colIndex == 7 {
            tryAddMove(col: colIndex - 3, row: rowIndex + 1)
        }
        if colIndex >= 8 {
            tryAddMove(col: colIndex - 3, row: rowIndex + 2)
        }

        // UPPER RIGHT 2, BOTTOM RIGHT 1
        if colIndex >= 5 {
            tryAddMove(col: colIndex + 3, row: rowIndex - 1)
        }
        if colIndex == 4 {
            tryAddMove(col: colIndex + 3, row: rowIndex)
        }
        if colIndex == 3 {
            tryAddMove(col: colIndex + 3, row: rowIndex + 1)
        }
        if colIndex <= 2 {
            tryAddMove(col: colIndex + 3, row: rowIndex + 2)
        }

        // LOWER LEFT 2, UPPER LEFT 1
        if colIndex <= 5 {
            tryAddMove(col: colIndex - 3, row: rowIndex - 2)
        }
        if colIndex == 6 {
            tryAddMove(col: colIndex - 3, row: rowIndex - 1)
        }
        if colIndex == 7 {
            tryAddMove(col: colIndex - 3, row: rowIndex)
        }
        if colIndex >= 8 {
            tryAddMove(col: colIndex - 3, row: rowIndex + 1)
        }

        // LOWER RIGHT 2, UPPER RIGHT 1
        if colIndex >= 5 {
            tryAddMove(col: colIndex + 3, row: rowIndex - 2)
        }
        if colIndex == 4 {
            tryAddMove(col: colIndex + 3, row: rowIndex - 1)
        }
        if colIndex == 3 {
            tryAddMove(col: colIndex + 3, row: rowIndex)
        }
        if colIndex <= 2 {
            tryAddMove(col: colIndex + 3, row: rowIndex + 1)
        }

        // LOWER LEFT 2, DOWN 1
        if colIndex <= 5 {
            tryAddMove(col: colIndex - 2, row: rowIndex - 3)
        }
        if colIndex == 6 {
            tryAddMove(col: colIndex - 2, row: rowIndex - 2)
        }
        if colIndex >= 7 {
            tryAddMove(col: colIndex - 2, row: rowIndex - 1)
        }

        // LOWER RIGHT 2, DOWN 1
        if colIndex >= 5 {
            tryAddMove(col: colIndex + 2, row: rowIndex - 3)
        }
        if colIndex == 4 {
            tryAddMove(col: colIndex + 2, row: rowIndex - 2)
        }
        if colIndex <= 3 {
            tryAddMove(col: colIndex + 2, row: rowIndex - 1)
        }

        // DOWN 2, BOTTOM LEFT 1
        if colIndex > 5 {
            tryAddMove(col: colIndex - 1, row: rowIndex - 2)
        }
        if colIndex <= 5 {
            tryAddMove(col: colIndex - 1, row: rowIndex - 3)
        }

        // DOWN 2, LOWER RIGHT 1
        if colIndex >= 5 {
            tryAddMove(col: colIndex + 1, row: rowIndex - 3)
        }
        if colIndex < 5 {
            tryAddMove(col: colIndex + 1, row: rowIndex - 2)
        }

        return validBoardMoves
    }

    private static func filterMovesThatExposeKing(_ moves: [Square], for color: PieceColor, at square: Square, in gameState: inout GameState) -> [Square] {
        guard !moves.isEmpty else { return moves }

        // A move by a piece other than the king can only expose its own king to check if the king is
        // already in check (so it needs blocking/capturing) or the piece was pinned, blocking a sliding
        // attacker (rook/bishop/queen). If the opponent has no sliding pieces left, neither is possible,
        // so every pseudo-legal move is legal and we can skip the make/unmake simulation entirely.
        let opponentColor = color.opponent
        let movingPieceType = gameState[square]?.type
        if movingPieceType != .king {
            if gameState.sliderCount(for: opponentColor) == 0 {
                if !isKingInCheck(for: color, in: gameState) {
                    return moves
                }
            } else if movingPieceType != .pawn {
                // Sliders are on the board, but a piece that isn't pinned to its own king can't expose
                // that king by moving (unless the king is already in check, which still needs the full
                // per-move check below). Pawns are excluded from this shortcut because an en passant
                // capture removes two pawns from the same rank at once, which can expose the king even
                // though neither pawn is individually pinned.
                if !isKingInCheck(for: color, in: gameState) && !isPinned(square, for: color, in: &gameState) {
                    return moves
                }
            }
        }

        return moves.filter { move in
            let undoInfo = gameState.makeMove(from: square, to: move)

            let inCheck = isKingInCheck(for: color, in: gameState) //can swap out this function for the commented out one, the commented out one fs works but is slow

            gameState.unmakeMove(undoInfo: undoInfo)

            return !inCheck
        }
    }

    /// Whether `color`'s king is attacked.
    ///
    /// Reads the king's square fresh from `gameState` on every call, which matters because a
    /// simulated king move updates it.
    ///
    /// This replaces both the old `isKingInCheck` (file-private) and
    /// `isKingInCheckUsingKingSight(for:in:)`, whose `(Bool, String)` return carried a human-readable
    /// description of the attacker that no caller ever read — all four used only the Bool.
    public static func isKingInCheck(for color: PieceColor, in gameState: GameState) -> Bool {
        let kingSquare = color == .white ? gameState.whiteKingPosition : gameState.blackKingPosition
        return checkingSquare(against: color, atKing: kingSquare, in: gameState) != nil
    }

    // Determines whether the piece at `square` is pinned to its own king by a sliding attacker, by
    // briefly removing it from the board and checking whether that opens the king's rook/bishop sight
    // line to an enemy rook/queen or bishop/queen. This is far cheaper than simulating every one of the
    // piece's candidate moves individually, since it costs a handful of ray scans per piece instead of
    // per move.
    private static func isPinned(_ square: Square, for color: PieceColor, in gameState: inout GameState) -> Bool {
        let opponentColor = color.opponent
        let kingSquare = color == .white ? gameState.whiteKingPosition : gameState.blackKingPosition
        let removedPiece = gameState[square]

        let rookSightBefore = rookMoves(color, at: kingSquare, in: gameState)
        gameState[square] = nil
        let rookSightAfter = rookMoves(color, at: kingSquare, in: gameState)
        gameState[square] = removedPiece

        for sighted in rookSightAfter where !rookSightBefore.contains(sighted) {
            if let blocker = gameState[sighted], blocker.color == opponentColor,
               blocker.type == .rook || blocker.type == .queen {
                return true
            }
        }

        let bishopSightBefore = bishopMoves(color, at: kingSquare, in: gameState)
        gameState[square] = nil
        let bishopSightAfter = bishopMoves(color, at: kingSquare, in: gameState)
        gameState[square] = removedPiece

        for sighted in bishopSightAfter where !bishopSightBefore.contains(sighted) {
            if let blocker = gameState[sighted], blocker.color == opponentColor,
               blocker.type == .bishop || blocker.type == .queen {
                return true
            }
        }

        return false
    }

    /// The piece currently giving check to `color`'s king, or nil if that king isn't in check.
    ///
    /// Used by the Hexclusion Zone (smothered mate) achievement, which needs to know the checker is
    /// a knight.
    public static func checkingPiece(against color: PieceColor, in gameState: GameState) -> Piece? {
        let kingSquare = color == .white ? gameState.whiteKingPosition : gameState.blackKingPosition
        guard let attacker = checkingSquare(against: color, atKing: kingSquare, in: gameState) else { return nil }
        return gameState[attacker]
    }

    /// The square holding the piece that attacks `color`'s king standing on `kingSquare`, or nil if
    /// that king is not attacked.
    ///
    /// Takes the king's square as a parameter rather than reading it from `gameState`, so the pin
    /// detection can ask "would the king be attacked from here" about a square the king is not
    /// actually on.
    ///
    /// Was `isKingInCheckUsingKingSight(for:at:in:) -> (Bool, (Int, Int)?)`; the Bool was always
    /// just `square != nil`, so the Optional says it on its own.
    public static func checkingSquare(against color: PieceColor, atKing kingSquare: Square, in gameState: GameState) -> Square? {
        let opponentColor = color.opponent

        // Rook/bishop/queen threats can only exist if the opponent still has a sliding piece on the
        // board, so the ray scans below are skipped entirely once that count hits zero
        if gameState.sliderCount(for: opponentColor) > 0 {
            // Rook and Queen threats (straight-line moves)
            let rookRays = rookMoves(color, at: kingSquare, in: gameState)
            for threat in rookRays {
                if let piece = gameState[threat],
                   piece.color == opponentColor,
                   (piece.type == .rook || piece.type == .queen) {
                    return threat
                }
            }

            // Bishop and Queen threats (diagonal moves)
            let bishopRays = bishopMoves(color, at: kingSquare, in: gameState)
            for threat in bishopRays {
                if let piece = gameState[threat],
                   piece.color == opponentColor,
                   (piece.type == .bishop || piece.type == .queen) {
                    return threat
                }
            }
        }

        // Knight threats (L-shaped moves)
        let knightHops = knightMoves(color, at: kingSquare, in: gameState)
        for threat in knightHops {
            if let piece = gameState[threat],
               piece.color == opponentColor,
               piece.type == .knight {
                return threat
            }
        }

        // Opposing king potential threats (should never happen, this is so they are avoided)
        let kingSteps = kingMoves(color, at: kingSquare, in: gameState)
        for threat in kingSteps {
            if let piece = gameState[threat],
               piece.color == opponentColor,
               piece.type == .king {
                return threat
            }
        }

        // Pawn threats (single step diagonal moves towards the king)
        let pawnDiagonals = pawnCaptures(color, at: kingSquare, in: gameState)
        for threat in pawnDiagonals { //this is also checking straight ahead, wrong //fix this later
            if let piece = gameState[threat],
               piece.color == opponentColor,
               piece.type == .pawn {
                return threat
            }
        }

        return nil // No threats detected
    }

    public static func pawnCaptures(_ color: PieceColor, at square: Square, in gameState: GameState) -> [Square] {
        let columns = hexColumns
        var validBoardMoves: [Square] = []
        let (colIndex, rowIndex) = (square.col, square.row)

        if color == .white {
            // Capture logic for left and right
            if colIndex < 5 { // Left side of board
                //left on left
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //right on left
                if Square(col: colIndex + 1, row: rowIndex + 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex + 1]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex + 1))
                }
            } else if colIndex == 5 { // Center of board
                //left on center
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //right on center
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
            } else { // Right side of board
                //left on right
                if Square(col: colIndex - 1, row: rowIndex + 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex + 1]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex + 1))
                }
                //right on right
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .black {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
            }
        }

        if color == .black {
            // Capture logic for left and right
            if colIndex < 5 { // Left side of board
                //left on left
                if Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
                }
                //right on left
                if Square(col: colIndex + 1, row: rowIndex).isOnBoard,
                   gameState[colIndex + 1, rowIndex]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex))
                }
            } else if colIndex == 5 { // Center of board
                //left on center
                if Square(col: colIndex - 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex - 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex - 1))
                }
                //right on center
                if Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
                }
            } else { // Right side of board
                //left on right
                if Square(col: colIndex - 1, row: rowIndex).isOnBoard,
                   gameState[colIndex - 1, rowIndex]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex - 1, row: rowIndex))
                }
                //right on right
                if colIndex + 1 < columns.count,
                   Square(col: colIndex + 1, row: rowIndex - 1).isOnBoard,
                   gameState[colIndex + 1, rowIndex - 1]?.color == .white {
                    validBoardMoves.append(Square(col: colIndex + 1, row: rowIndex - 1))
                }
            }
        }
        return validBoardMoves
    }
}
