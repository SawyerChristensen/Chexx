// How many play Hex Chess, for whoever waits in Random Match (`games/outlook.ts`).

const day = 24 * 60 * 60 * 1000;
/** A smaller number would put a player off more than it tells them. */
export const fewestPlayers = 10;

/** How many have opened the app in the last day (it signs in at each launch), or null for fewer than
 *  `fewestPlayers`. Only accounts a device of 2.0's has signed in to: the import marks every 1.x
 *  player as seen on the day it runs. */
export async function playersToday(db: D1Database, now: number): Promise<number | null> {
  const row = await db
    .prepare("SELECT COUNT(*) AS players FROM players WHERE seen > ? AND EXISTS (SELECT 1 FROM identities WHERE player = players.id AND kind = 'device')")
    .bind(now - day)
    .first<{ players: number }>();
  return row && row.players >= fewestPlayers ? row.players : null;
}
