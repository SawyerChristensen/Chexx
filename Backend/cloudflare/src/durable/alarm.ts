// The Durable Object's alarm is one stored row: every `setAlarm` is a row written, billed and counted
// against the free plan's daily limit (Pocket Poker's docs/online-play.md §15). Most events leave the next wake where
// it was, so the alarm is only written when it moves.

/** What to do with the alarm: `current` is when it's set for (null for none), `want` when the object
 *  next needs waking (null for never). An alarm already due stays — it fires at once either way. */
export function alarmChange(current: number | null, want: number | null, now: number): { kind: "keep" } | { kind: "delete" } | { kind: "set"; at: number } {
  if (want === null) return current === null ? { kind: "keep" } : { kind: "delete" };
  if (current !== null && (current === want || (want <= now && current <= now))) return { kind: "keep" };
  return { kind: "set", at: Math.max(now, want) };
}
