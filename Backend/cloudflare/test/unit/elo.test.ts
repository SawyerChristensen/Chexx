import { readFileSync } from "node:fs";
import { describe, expect, it } from "vitest";
import { rating, START } from "../../src/games/elo";

const fixture = (path: string) => JSON.parse(readFileSync(new URL(path, import.meta.url), "utf8"));

describe("ratings", () => {
  it("start where 1.x's did", () => expect(START).toBe(1000));

  // The 210 results 1.x recorded, the same file `OnlineTests.testRatingsChangeAs1xChangedThem` reads.
  it("change as 1.x changed them", () => {
    const changes: { a: number; b: number; newA: number; newB: number; score: number }[] = fixture("../../../../Tests/Support/Fixtures/v1-elo.json");
    expect(changes).toHaveLength(210);
    for (const change of changes) {
      expect(rating(change.a, change.b, change.score), JSON.stringify(change)).toBe(change.newA);
      expect(rating(change.b, change.a, 1 - change.score), JSON.stringify(change)).toBe(change.newB);
    }
  });

  // 10,000 random cases from the app's own Elo.swift (scripts/fixtures.sh), so Swift's `pow` and
  // `Math.pow` are seen to agree wherever it could matter.
  it("change as Elo.swift changes them, in 10,000 random cases", () => {
    const cases: { a: number; b: number; score: number; newA: number }[] = fixture("../fixtures/elo-random.json");
    expect(cases).toHaveLength(10_000);
    const wrong = cases.filter((c) => rating(c.a, c.b, c.score) !== c.newA);
    expect(wrong).toEqual([]);
  });

  it("round halves away from zero, as Swift does", () => {
    // 1000 against 1000 after a 0.25: 1000 + 32 × (0.25 − 0.5) = 992 exactly; 0.75 gives 1008.
    expect(rating(1000, 1000, 0.25)).toBe(992);
    expect(rating(1000, 1000, 0.75)).toBe(1008);
  });
});
