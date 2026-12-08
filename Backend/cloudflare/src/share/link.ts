// A finished game as its link carries it: the server's reading of what
// `HexChessKit/Formats/SharedGame.swift` writes, kept in step with it. Change one only with the
// other; `test/unit/share.test.ts` reads the link `SharedGameTests` pins.
//
//     https://owlorchard.com/hexchess/game?g=glinski&w=Sam&wi=…&b=Ada&bi=…&m=3Nv9Tw…&e=rb
//
// The server only reads links, to draw the game's board and say how it ended. It keeps nothing,
// and has no use for the players' ids (`wi`, `bi`), which are the app's.

import { moveOf } from "../rules/board";
import { Game, IllegalMove } from "../rules/game";
import { Black, glinski, White, type Side, type Variant } from "../rules/variant";

/** Gliński's game is the only one the server knows (`rules/variant.ts`), as online. */
const variants: Variant[] = [glinski];

/** More moves than any game has (`SharedGame.longestGame`). */
export const longestGame = 1000;
/** A name is kept to this many characters (`SharedGame.Player.longestName`). */
export const longestName = 40;

const digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";

export type EndingKind = "checkmate" | "stalemate" | "quietMoveLimit" | "repetition" | "resignation" | "agreement";

export interface SharedGame {
  /** The game, played again from the link's moves. */
  game: Game;
  /** How it ended: on the board, or as its players ended it. */
  ending: EndingKind;
  /** Who won, by the variant's scoring; null for a draw. */
  winner: Side | null;
  /** The players' names, null for a seat known only by its colour: White's, then Black's. */
  names: [string | null, string | null];
  /** `g`, `m` and `e` as the link had them, to make another link to the same game with. */
  items: { g: string; m: string; e: string | null };
}

/** The game in a link's query (what follows its `?`), or null for anything that is not one whole
 *  finished game: an unknown variant, a move no board has, a game not over. Never throws. */
export function readGame(query: string): SharedGame | null {
  const items = new Map<string, string>();
  for (const item of query.split("&")) {
    const equals = item.indexOf("=");
    if (equals < 0) continue;
    try {
      items.set(item.slice(0, equals), decodeURIComponent(item.slice(equals + 1)));
    } catch {
      // Not percent-encoded as a link is: passed over, as an item the reader does not know is.
    }
  }

  const variant = variants.find((v) => v.id === items.get("g"));
  if (!variant) return null;
  const text = items.get("m") ?? "";
  const moves = readMoves(text, variant);
  if (!moves || moves.length > longestGame) return null;

  let game: Game;
  try {
    // On trust, as the app plays them: a game begun on 1.x may hold a move 2.0 would not make.
    game = Game.trusting(moves, variant);
  } catch (e) {
    if (e instanceof IllegalMove) return null;
    throw e;
  }

  const e = items.get("e") ?? null;
  let ending: EndingKind;
  let winner: Side | null;
  if (e === null) {
    if (!game.outcome) return null;
    ending = game.outcome.kind;
    // A stalemate has a winner in Gliński's game, and none where it scores a half each.
    winner = ending === "checkmate" || (ending === "stalemate" && variant.stalemateScore > 0.5) ? game.outcome.winner : null;
  } else {
    // Only its players end a game so, and only one the board has not ended.
    if (game.outcome || !["rw", "rb", "d"].includes(e)) return null;
    ending = e === "d" ? "agreement" : "resignation";
    winner = e === "rw" ? Black : e === "rb" ? White : null;
  }
  return { game, ending, winner, names: [cleaned(items.get("w")), cleaned(items.get("b"))], items: { g: variant.id, m: text, e } };
}

/** `SharedMoves.moves(from:)`: each move a number in as many of `digits` as the variant's largest
 *  needs, `(from × tiles + to) × (pieces + 1) + promotion`, the promotion 0 or the piece's place
 *  among the variant's, counted from 1. */
function readMoves(text: string, variant: Variant): number[] | null {
  const cells = variant.board.cellCount;
  const kinds = variant.pieces.length + 1;
  const limit = cells * cells * kinds;
  let width = 1;
  for (let reach = digits.length; reach < limit; reach *= digits.length) width++;
  if (text.length % width !== 0) return null;

  const moves: number[] = [];
  for (let at = 0; at < text.length; at += width) {
    let number = 0;
    for (let i = 0; i < width; i++) {
      const value = digits.indexOf(text[at + i]);
      if (value < 0) return null;
      number = number * digits.length + value;
    }
    if (number >= limit) return null;
    const promotion = number % kinds;
    const tiles = Math.floor(number / kinds);
    moves.push(moveOf(Math.floor(tiles / cells), tiles % cells, promotion ? variant.pieces[promotion - 1].id : 0));
  }
  return moves;
}

/** A name on one line, trimmed, and no longer than `longestName`; null for none
 *  (`SharedGame.Player`). */
function cleaned(name: string | undefined): string | null {
  if (name === undefined) return null;
  const line = name.replace(/[\p{Cc}\p{Cf}\u2028\u2029]/gu, " ").replace(/^[\p{Zs}\t]+|[\p{Zs}\t]+$/gu, "");
  return line ? Array.from(line).slice(0, longestName).join("") : null;
}

const methods: Record<EndingKind, string> = {
  checkmate: "Checkmate",
  stalemate: "Stalemate",
  quietMoveLimit: "Fifty-Move Rule",
  repetition: "Threefold Repetition",
  resignation: "Resignation",
  agreement: "Agreement",
};

/** "Sam wins by Checkmate!", or "Draw by Agreement!": the game-over card's words, in English
 *  (`Outcome.resultText`, in the app). */
export function resultText(shared: SharedGame): string {
  const method = methods[shared.ending];
  if (shared.winner === null) return `Draw by ${method}!`;
  return `${shared.names[shared.winner] ?? (shared.winner === White ? "White" : "Black")} wins by ${method}!`;
}
