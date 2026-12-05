// Gliński's game, as `HexChessKit/Core/Variants/Glinski.swift` and `PieceKind.swift` declare it.
// Online play is Gliński's alone (`OnlineMatch.variant`), so it is the only variant ported.

import { BoardShape } from "./board-shape";
import { diagonals, knightJumps, orthogonals, up, upLeft, upRight, type Hex, type Mirror } from "./hex";

/** A piece kind's number, from 1 to 15: the low four bits of a piece code. */
export const Kind = { Pawn: 1, Knight: 2, Bishop: 3, Rook: 4, Queen: 5, King: 6 } as const;
export type Kind = (typeof Kind)[keyof typeof Kind];

/** 0 for White, 1 for Black: a piece code's fifth bit. */
export type Side = 0 | 1;
export const White: Side = 0;
export const Black: Side = 1;

export interface PawnMovement {
  pushes: Hex[];
  captures: Hex[];
  /** How far a pawn may push from these tiles, by White's names for them. One tile elsewhere. */
  longPushes: Record<string, number>;
  enPassant: boolean;
}

export type Movement = { kind: "steps"; slides: Hex[]; leaps: Hex[] } | { kind: "pawn"; pawn: PawnMovement };

export interface PieceKind {
  id: Kind;
  name: string;
  letter: string;
  isRoyal: boolean;
  movement: Movement;
}

export interface Variant {
  id: string;
  board: BoardShape;
  pieces: PieceKind[];
  setup: { white: string; black: Mirror };
  /** Gliński's pawns promote on any tile they cannot push on from. */
  promotionChoices: Kind[];
  quietMoveLimit: number;
  repetitionLimit: number;
  /** What the side that delivers stalemate scores. */
  stalemateScore: number;
}

const steps = (slides: Hex[], leaps: Hex[] = []): Movement => ({ kind: "steps", slides, leaps });

export const glinski: Variant = {
  id: "glinski",
  board: BoardShape.hexagon(6, "abcdefghikl"),
  pieces: [
    {
      id: Kind.Pawn,
      name: "pawn",
      letter: "P",
      isRoyal: false,
      movement: {
        kind: "pawn",
        pawn: {
          pushes: [up],
          captures: [upLeft, upRight],
          longPushes: { b1: 2, c2: 2, d3: 2, e4: 2, f5: 2, g4: 2, h3: 2, i2: 2, k1: 2 },
          enPassant: true,
        },
      },
    },
    { id: Kind.Knight, name: "knight", letter: "N", isRoyal: false, movement: steps([], knightJumps) },
    { id: Kind.Bishop, name: "bishop", letter: "B", isRoyal: false, movement: steps(diagonals) },
    { id: Kind.Rook, name: "rook", letter: "R", isRoyal: false, movement: steps(orthogonals) },
    { id: Kind.Queen, name: "queen", letter: "Q", isRoyal: false, movement: steps([...orthogonals, ...diagonals]) },
    { id: Kind.King, name: "king", letter: "K", isRoyal: true, movement: steps([], [...orthogonals, ...diagonals]) },
  ],
  setup: {
    white: "Pb1 Pc2 Pd3 Pe4 Pf5 Pg4 Ph3 Pi2 Pk1 Rc1 Nd1 Qe1 Bf1 Bf2 Bf3 Kg1 Nh1 Ri1",
    black: "flipped",
  },
  promotionChoices: [Kind.Queen, Kind.Rook, Kind.Bishop, Kind.Knight],
  quietMoveLimit: 50,
  repetitionLimit: 3,
  stalemateScore: 0.75,
};
