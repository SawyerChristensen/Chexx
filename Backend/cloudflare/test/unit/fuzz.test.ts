// Fuzzing the rules port against Swift's: random games played by `hexchess legal`
// (HexChessKit/CommandLine/Legal.swift), each position with a count and hash of its legal moves.
// The port must list the same moves everywhere. `npm run fuzz` runs fresh games through the same
// test; by default it reads the committed fixture `npm run fixtures` writes.

import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { Game } from "../../src/rules/game";
import { decodeHexPgn, encodeMove } from "../../src/rules/hexpgn";

interface Played {
  moves: number[];
  outcome: string;
  positions: string[];
}

const file = process.env.FUZZ_FILE ?? new URL("../fixtures/glinski-legal.jsonl", import.meta.url);
const games: Played[] = readFileSync(file, "utf8")
  .split("\n")
  .filter(Boolean)
  .map((line) => JSON.parse(line));

describe("the rules port against Swift's", () => {
  it("has games to check", () => expect(games.length).toBeGreaterThanOrEqual(100));

  it.each(games.map((game, index) => [index, game] as const))("lists Swift's legal moves in random game %i", (index, played) => {
    const moves = decodeHexPgn([0, ...played.moves]);
    const game = new Game();
    for (let ply = 0; ply <= moves.length; ply++) {
      const listed = summary(game.legalMoves(), played.positions[ply].includes(":"));
      if (listed !== played.positions[ply]) {
        expect.fail(`game ${index}, ply ${ply}: Swift lists ${played.positions[ply]}, the port ${listed}`);
      }
      if (ply < moves.length) game.play(moves[ply]);
    }
    expect(ending(game)).toBe(played.outcome);
  });
});

/** As Legal.swift writes it: "count:hash" of the sorted "from,to" pairs, or the pairs themselves. */
function summary(moves: number[], hashed: boolean): string {
  const text = moves
    .map(encodeMove)
    .sort((a, b) => a[0] - b[0] || a[1] - b[1])
    .map(([from, to]) => `${from},${to}`)
    .join(" ");
  return hashed ? `${moves.length}:${fnv1a(text)}` : text;
}

function fnv1a(text: string): string {
  let hash = 0x811c9dc5;
  for (const byte of new TextEncoder().encode(text)) {
    hash ^= byte;
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash.toString(16).padStart(8, "0");
}

function ending(game: Game): string {
  const outcome = game.outcome;
  if (!outcome) return "none";
  return outcome.winner === null ? outcome.kind : `${outcome.kind} ${outcome.winner}`;
}
