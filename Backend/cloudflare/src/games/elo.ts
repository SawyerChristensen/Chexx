// Ratings, worked out as 1.x and 2.0 work them out (`HexChess/Features/Online/Elo.swift`), so the
// scale carries on from Firestore's: start at 1000, K = 32, the expected score
// 1 / (1 + 10^((opponent - rating) / 400)), and the new rating rating + 32 × (score - expected),
// rounded. Both changes use the ratings in the seats when the game started.

/** A new player's rating, and every Game Center player's first. */
export const START = 1000;
const K = 32;

/** Swift's `.rounded()` rounds halves away from zero; `Math.round` rounds them up. */
const rounded = (x: number): number => Math.sign(x) * Math.round(Math.abs(x));

/** A player's rating after one game: `score` is 1 for a win, 0.75 for stalemating the opponent,
 *  0.5 for a draw, 0.25 for being stalemated, 0 for a loss. */
export function rating(own: number, opponent: number, score: number): number {
  const expected = 1 / (1 + Math.pow(10, (opponent - own) / 400));
  return rounded(own + K * (score - expected));
}
