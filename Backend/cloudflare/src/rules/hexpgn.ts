// Moves on the wire: two whole numbers, as 1.x's `hexPgn` writes each move
// (`HexChessKit/Formats/HexPgnV1.swift`): the from and to cells, with a promotion folded into the
// second by adding 91 to 94 (queen, rook, bishop, knight). Only Gliński's game fits: its cells stop
// at 90.

import { fromOf, moveOf, promotionOf, toOf } from "./board";
import { hex, plus } from "./hex";
import { Kind, glinski, type Side } from "./variant";

const promotionBase = 91;
const promotions: number[] = [Kind.Queen, Kind.Rook, Kind.Bishop, Kind.Knight];
const board = glinski.board;

/** The two numbers for a move. */
export function encodeMove(move: number): [number, number] {
  const promotion = promotionOf(move);
  const choice = promotions.indexOf(promotion);
  if (promotion && choice < 0) throw new Error("no such promotion");
  return [fromOf(move), toOf(move) + (promotion ? promotionBase + choice : 0)];
}

/** A move from its two numbers, played by `side`; null if they name none. The numbers for
 *  different promotions overlap, but only one of them names a tile this side can promote on. */
export function decodeMove(value: unknown, side: Side): number | null {
  if (!Array.isArray(value) || value.length !== 2) return null;
  const [from, to] = value;
  if (!Number.isInteger(from) || !Number.isInteger(to) || from < 0 || to < 0 || from >= board.cellCount) return null;
  if (to < promotionBase) return to < board.cellCount ? moveOf(from, to) : null;
  for (let choice = 0; choice < promotions.length; choice++) {
    const tile = to - promotionBase - choice;
    if (tile < 0 || tile >= board.cellCount) continue;
    if (isEndOfFile(tile, side)) return moveOf(from, tile, promotions[choice]);
  }
  return null;
}

/** A 1.x `hexPgn` field (a variant byte, then two numbers a move) as moves. */
export function decodeHexPgn(field: number[]): number[] {
  if (field.length && field[0] !== 0) throw new Error(`unknown variant ${field[0]}`);
  const moves: number[] = [];
  for (let index = 1; index + 1 < field.length; index += 2) {
    const move = decodeMove([field[index], field[index + 1]], (moves.length % 2) as Side);
    if (move === null) throw new Error(`unreadable move ${field[index]} ${field[index + 1]}`);
    moves.push(move);
  }
  return moves;
}

function isEndOfFile(cell: number, side: Side): boolean {
  return board.cellAt(plus(board.coordinate(cell), side === 0 ? hex(0, 1) : hex(0, -1))) < 0;
}
