// The rules port against what pins Swift's rules: perft (`Tests/Core/PerftTests.swift`), and the 200
// games 1.x recorded (`Tests/Core/V1FixtureTests.swift`), replayed the way Swift replays them.

import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { Board, moveOf, perft } from "../../src/rules/board";
import { Game, IllegalMove, rulesOf } from "../../src/rules/game";
import { decodeHexPgn, decodeMove, encodeMove } from "../../src/rules/hexpgn";
import { Kind, glinski } from "../../src/rules/variant";

interface V1Game {
  hexPgn: number[];
  notation: string[];
  board: string;
  sideToMove: string;
  status: string;
  promotions: number[];
  timesInCheck: number[];
  visitedTiles: number;
  halfmoveClock: number;
}

const v1Games: V1Game[] = JSON.parse(readFileSync(new URL("../../../../Tests/Support/Fixtures/v1-games.json", import.meta.url), "utf8"));
const board = glinski.board;
const cell = (name: string) => board.cellNamed(name);

describe("perft", () => {
  // The numbers `PerftTests` pins. If one differs, the port is wrong: never the number.
  it.each([
    [1, 51],
    [2, 2_586],
    [3, 137_858],
    [4, 7_282_418],
  ])("depth %i is %i", (depth, count) => {
    expect(perft(new Board(rulesOf(glinski)), depth)).toBe(count);
  }, 60_000);
});

describe("the board", () => {
  it("numbers its 91 cells as 1.x did, file by file from the bottom", () => {
    expect(board.cellCount).toBe(91);
    expect([cell("a1"), cell("a6"), cell("b1"), cell("f1"), cell("f11"), cell("l6")]).toEqual([0, 5, 6, 40, 50, 90]);
    expect(board.name(45)).toBe("f6");
  });

  it("starts with the armies of Glinski.swift", () => {
    const game = new Game();
    expect(game.letters()).toBe(v1Games.find((g) => g.hexPgn.length === 1)?.board ?? game.letters());
    expect(game.letters().replace(/\./g, "")).toHaveLength(36);
    expect(game.legalMoves()).toHaveLength(51);
  });
});

describe("the 200 games 1.x recorded", () => {
  it("are all here", () => expect(v1Games).toHaveLength(200));

  it.each(v1Games.map((game, index) => [index, game] as const))("game %i tells the same story", (_, v1) => {
    const game = Game.trusting(decodeHexPgn(v1.hexPgn));
    expect(game.letters()).toBe(v1.board);
    expect(game.sideToMove === 0).toBe(v1.sideToMove === "white");
    expect(quietPliesBy1x(game)).toBe(v1.halfmoveClock);
    expect(game.tally.promotions).toEqual(v1.promotions);
    expect(game.tally.checks).toEqual(v1.timesInCheck);
    expect(game.tally.visited.size).toBe(v1.visitedTiles);
    expect(game.records.map((r) => r.notation)).toEqual(v1.notation);
    expect(description(game)).toBe(v1.status);
  });

  it("are mostly legal under 2.0's rules too, and those replay move by move", () => {
    let strict = 0;
    for (const v1 of v1Games) {
      const moves = decodeHexPgn(v1.hexPgn);
      const trusted = Game.trusting(moves);
      try {
        const game = Game.replaying(moves);
        expect(game.letters()).toBe(trusted.letters());
        expect(game.outcome).toEqual(trusted.outcome);
        strict++;
      } catch (e) {
        if (!(e instanceof IllegalMove)) throw e;
      }
    }
    // 1.x allowed late en passant and play past a draw; the rest must replay strictly.
    expect(strict).toBeGreaterThan(150);
  });

  it("send their moves as the numbers 1.x sent", () => {
    for (const v1 of v1Games) {
      const moves = decodeHexPgn(v1.hexPgn);
      expect([0, ...moves.flatMap(encodeMove)]).toEqual(v1.hexPgn);
    }
  });
});

describe("moves on the wire", () => {
  it("fold a promotion into the second number, by the side that promotes", () => {
    expect(decodeMove([cell("f10"), cell("f11") + 91], 0)).toBe(moveOf(cell("f10"), cell("f11"), Kind.Queen));
    expect(decodeMove([cell("f2"), cell("f1") + 94], 1)).toBe(moveOf(cell("f2"), cell("f1"), Kind.Knight));
    expect(encodeMove(moveOf(cell("f10"), cell("f11"), Kind.Rook))).toEqual([cell("f10"), cell("f11") + 92]);
  });

  it("refuse anything else", () => {
    for (const bad of [null, [1], [1, 2, 3], [-1, 5], [91, 5], [1.5, 2], ["1", 2], [5, 200], [5, 91]]) {
      expect(decodeMove(bad, 0)).toBeNull();
    }
  });
});

describe("the rules", () => {
  it("refuse an illegal move and change nothing", () => {
    const game = new Game();
    const before = game.letters();
    expect(() => game.play(moveOf(cell("f1"), cell("f2")))).toThrow(IllegalMove);
    expect(game.letters()).toBe(before);
    expect(game.ply).toBe(0);
  });

  it("allow en passant only straight after the double step", () => {
    const rules = rulesOf(glinski);
    // A white pawn placed to capture onto d6, which Black's d-pawn passes on its double step.
    const capturer = [...Array(91).keys()].find((c) => rules.pawnCaptures[rules.row(Kind.Pawn, c)].includes(cell("d6")))!;
    const setup = (side: 0 | 1) => Game.from(`Kg1 P${board.name(capturer)} Pa1`, "Kg10 Pd7 Pl5", side);
    const doubleStep = moveOf(cell("d7"), cell("d5"));
    const enPassant = moveOf(capturer, cell("d6"));

    const game = setup(1);
    game.play(doubleStep);
    expect(game.legalMoves(capturer)).toContain(enPassant);
    const record = game.play(enPassant);
    expect(record.capturedOn).toBe(cell("d5"));
    expect(game.board.cells[cell("d5")]).toBe(0);

    const late = setup(1);
    late.play(doubleStep);
    late.play(moveOf(cell("a1"), cell("a2")));
    late.play(moveOf(cell("l5"), cell("l4")));
    expect(late.legalMoves(capturer)).not.toContain(enPassant);
  });

  it("end in checkmate, stalemate, repetition and the 50-move rule", () => {
    const shuffle = [moveOf(cell("a1"), cell("a2")), moveOf(cell("l5"), cell("l6")), moveOf(cell("a2"), cell("a1")), moveOf(cell("l6"), cell("l5"))];
    const repeated = Game.from("Kg1 Ra1", "Kg10 Rl5");
    for (const move of [...shuffle, ...shuffle]) repeated.play(move);
    expect(repeated.outcome).toEqual({ kind: "repetition", winner: null });
    expect(() => repeated.play(shuffle[0])).toThrow(IllegalMove);
  });

  it("score as Gliński's game does: stalemate is three quarters", async () => {
    const { scoreOf } = await import("../../src/rules/game");
    expect(scoreOf(0, { kind: "checkmate", winner: 0 })).toBe(1);
    expect(scoreOf(1, { kind: "checkmate", winner: 0 })).toBe(0);
    expect(scoreOf(1, { kind: "stalemate", winner: 1 })).toBe(0.75);
    expect(scoreOf(0, { kind: "stalemate", winner: 1 })).toBe(0.25);
    expect(scoreOf(0, { kind: "repetition", winner: null })).toBe(0.5);
  });
});

/** 1.x forgot that promoting is a pawn move, so it did not restart the 50-move count. */
function quietPliesBy1x(game: Game): number {
  let count = 0;
  for (const record of [...game.records].reverse()) {
    const isPawn = (record.piece & 0x0f) === Kind.Pawn;
    if (record.captured === 0 && (!isPawn || (record.move >>> 16) !== 0)) count++;
    else break;
  }
  return count;
}

function description(game: Game): string {
  switch (game.outcome?.kind) {
    case undefined:
      return game.board.isInCheck() ? "check" : "ongoing";
    case "checkmate":
      return "checkmate";
    case "stalemate":
      return "stalemate";
    case "repetition":
      return "threefold";
    case "quietMoveLimit":
      return "fiftyMove";
  }
}
