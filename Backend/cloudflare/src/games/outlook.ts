// What Random Match tells a player who waits (CLOUDFLARE_PLAN.md §2.2): how many have played today,
// and how long finding someone usually takes. Both are true or not said at all: with too few
// players or searches to go by they are null, and the app says it may take a while.

/** One search that found nobody waiting: how long it went on, in milliseconds, and whether someone
 *  came or the player gave up. A search that finds someone there waits for nothing, and says nothing
 *  of how long the next player will. */
export interface Search {
  waited: number;
  matched: boolean;
  ended: number;
}

/** What the app shows while it waits. */
export interface Outlook {
  /** How many played in the last day (`accounts/today.ts`), or null for too few to be worth saying. */
  players: number | null;
  /** How long a search usually takes, in seconds, or null where nobody can tell. */
  wait: number | null;
}

const day = 24 * 60 * 60 * 1000;
/** Searches older than this say nothing of today's. */
export const searchesLast = 14 * day;
export const searchesKept = 100;
/** Fewer matches than this are luck, not a usual wait. */
export const fewestMatches = 5;

/** The searches kept, with one more. */
export function remember(searches: Search[], search: Search): Search[] {
  return [...searches.filter((s) => search.ended - s.ended < searchesLast), search].slice(-searchesKept);
}

/** The wait by which half of the searches had found someone, in seconds. A player who gave up after a
 *  minute counts as a wait of more than a minute (the Kaplan–Meier estimate): counting the matches
 *  alone would promise a few seconds in a queue where nearly everyone gives up. Null when fewer
 *  than half ever find someone, or there are too few to tell. */
export function usualWait(searches: Search[], now: number): number | null {
  const recent = searches.filter((s) => now - s.ended < searchesLast);
  if (recent.filter((s) => s.matched).length < fewestMatches) return null;
  // At the same length, the matches come first: whoever gave up then was still waiting.
  recent.sort((a, b) => a.waited - b.waited || Number(b.matched) - Number(a.matched));
  let stillWaiting = 1;
  for (const [index, search] of recent.entries()) {
    if (!search.matched) continue;
    stillWaiting *= 1 - 1 / (recent.length - index);
    if (stillWaiting <= 0.5) return Math.ceil(search.waited / 1000);
  }
  return null;
}
