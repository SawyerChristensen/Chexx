// Tiles and steps on an endless hex grid, in axial coordinates: a port of
// `HexChessKit/Core/Board/Hex.swift`. `q` counts files from left to right and `r` counts tiles up a
// file. The step to a tile's upper-right neighbour is always (1, 0), whichever half of the board it
// is on.

export interface Hex {
  q: number;
  r: number;
}

export const hex = (q: number, r: number): Hex => ({ q: q + 0, r: r + 0 });
export const plus = (a: Hex, b: Hex): Hex => hex(a.q + b.q, a.r + b.r);
export const times = (a: Hex, n: number): Hex => hex(a.q * n, a.r * n);
export const negated = (a: Hex): Hex => hex(-a.q, -a.r);
export const same = (a: Hex, b: Hex): boolean => a.q === b.q && a.r === b.r;

export const up = hex(0, 1);
export const upRight = hex(1, 0);
export const downRight = hex(1, -1);
export const down = hex(0, -1);
export const downLeft = hex(-1, 0);
export const upLeft = hex(-1, 1);

/** The six directions across a tile's edges, clockwise from up. A rook's. */
export const orthogonals = [up, upRight, downRight, down, downLeft, upLeft];

/** The six directions through a tile's corners, clockwise from one o'clock. A bishop's. */
export const diagonals = orthogonals.map((step, i) => plus(step, orthogonals[(i + 1) % 6]));

/** The twelve knight jumps: two tiles straight, then one to either side. */
export const knightJumps = orthogonals.flatMap((step, i) => [
  plus(times(step, 2), orthogonals[(i + 1) % 6]),
  plus(times(step, 2), orthogonals[(i + 5) % 6]),
]);

/** How Black's army and Black's "forward" relate to White's. Gliński's is `flipped`: top to bottom,
 *  each piece facing its counterpart on the same file. */
export type Mirror = "flipped" | "rotated";

export function mirrored(mirror: Mirror, step: Hex): Hex {
  return mirror === "flipped" ? hex(step.q, -step.q - step.r) : negated(step);
}
