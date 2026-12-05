// A finished game's result and ratings, written to D1 by its `GameObject` in one batch, which D1
// runs as a transaction (CLOUDFLARE_PLAN.md §2.2, §5.1, decision C10).
//
// - The batch is keyed by the game's own id, so a retry never counts a game twice.
// - Both changes use the ratings in the seats when the game started, and each is added to the
//   player's rating as it is now, so two games at once both count.
// - A game against a guest is unrated for both, and the same two players get at most three rated
//   games a (UTC) day: the count and the insert are one statement, so two games ending together
//   cannot both slip under it.

import { rating } from "./elo";
import type { Match, Ratings } from "./match";

export async function recordResult(db: D1Database, match: Match): Promise<{ rated: boolean; ratings: Ratings | null }> {
  const r = match.record;
  const white = r.white;
  const end = r.end;
  if (!white || !end || r.ended === null) throw new Error("only a finished game has a result");
  const scores = match.scores();
  const rateable = match.rateable && scores !== null;
  const blackBefore = r.black.rating;
  const whiteBefore = white.rating;
  const blackAfter = rateable ? rating(blackBefore!, whiteBefore!, scores.black) : null;
  const whiteAfter = rateable ? rating(whiteBefore!, blackBefore!, scores.white) : null;
  const pair = [r.black.id, white.id].sort().join("|");
  const day = new Date(r.ended).toISOString().slice(0, 10);
  const applied = "EXISTS (SELECT 1 FROM results WHERE game = ?1 AND rated = 1 AND applied = 0)";

  const [, , , , row] = await db.batch([
    db
      .prepare(
        `INSERT OR IGNORE INTO results (game, code, black, white, outcome, winner, black_before, white_before, black_after, white_after, rated, pair, day, ended)
         VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10,
                 CASE WHEN ?11 = 1 AND (SELECT COUNT(*) FROM results WHERE pair = ?12 AND day = ?13 AND rated = 1) < 3 THEN 1 ELSE 0 END,
                 ?12, ?13, ?14)`,
      )
      .bind(r.id, r.code, r.black.id, white.id, end.kind, end.winner, blackBefore, whiteBefore, blackAfter, whiteAfter, rateable ? 1 : 0, pair, day, r.ended),
    db.prepare(`UPDATE players SET elo = elo + ?2 WHERE id = ?3 AND elo IS NOT NULL AND ${applied}`).bind(r.id, (blackAfter ?? 0) - (blackBefore ?? 0), r.black.id),
    db.prepare(`UPDATE players SET elo = elo + ?2 WHERE id = ?3 AND elo IS NOT NULL AND ${applied}`).bind(r.id, (whiteAfter ?? 0) - (whiteBefore ?? 0), white.id),
    db.prepare("UPDATE results SET applied = 1 WHERE game = ?1 AND rated = 1").bind(r.id),
    db.prepare("SELECT rated, voided, black_before, black_after, white_before, white_after FROM results WHERE game = ?1").bind(r.id),
  ]);
  const result = row.results[0] as { rated: number; voided: number; black_before: number; black_after: number; white_before: number; white_after: number } | undefined;
  if (!result || result.rated !== 1) return { rated: false, ratings: null };
  return {
    rated: true,
    ratings: { black: { before: result.black_before, after: result.black_after }, white: { before: result.white_before, after: result.white_after } },
  };
}

/** Takes a result's rating changes back: an app said, after the end, that it saw another end
 *  (shadow mode). Harmless to run twice. */
export async function voidResult(db: D1Database, game: string): Promise<void> {
  const live = "EXISTS (SELECT 1 FROM results WHERE game = ?1 AND applied = 1 AND voided = 0)";
  await db.batch([
    db.prepare(`UPDATE players SET elo = elo - (SELECT black_after - black_before FROM results WHERE game = ?1) WHERE id = (SELECT black FROM results WHERE game = ?1) AND ${live}`).bind(game),
    db.prepare(`UPDATE players SET elo = elo - (SELECT white_after - white_before FROM results WHERE game = ?1) WHERE id = (SELECT white FROM results WHERE game = ?1) AND ${live}`).bind(game),
    db.prepare("UPDATE results SET voided = 1, rated = 0 WHERE game = ?1 AND voided = 0").bind(game),
  ]);
}

/** Shadow mode's record of every disagreement (CLOUDFLARE_PLAN.md §5, point 4). */
export async function recordDisagreement(db: D1Database, match: Match, kind: "illegalMove" | "endReport", detail: string, now: number): Promise<void> {
  console.warn(`shadow mode: game ${match.record.code} (${match.record.id}), ply ${match.moves.length}: ${detail}`);
  await db
    .prepare("INSERT INTO disagreements (game, code, ply, kind, detail, at) VALUES (?, ?, ?, ?, ?, ?)")
    .bind(match.record.id, match.record.code, match.moves.length, kind, detail, now)
    .run();
}
