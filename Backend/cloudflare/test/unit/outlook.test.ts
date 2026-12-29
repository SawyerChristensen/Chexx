import { describe, expect, it } from "vitest";
import { fewestMatches, remember, searchesKept, searchesLast, usualWait, type Search } from "../../src/games/outlook";

const now = Date.UTC(2027, 0, 1);
const search = (seconds: number, matched: boolean, ended = now): Search => ({ waited: seconds * 1000, matched, ended });
const found = (...seconds: number[]) => seconds.map((s) => search(s, true));
const gaveUp = (...seconds: number[]) => seconds.map((s) => search(s, false));

describe("the usual wait of Random Match", () => {
  it("is the middle one when everyone finds someone", () => {
    expect(usualWait(found(200, 40, 90, 50, 100), now)).toBe(90);
  });

  it("is longer than the matches alone say, for those who gave up were still waiting", () => {
    const matches = found(5, 10, 60, 120, 180);
    expect(usualWait(matches, now)).toBe(60);
    expect(usualWait([...matches, ...gaveUp(7, 20, 30, 40)], now)).toBe(120);
  });

  it("is not said where most give up, however fast the few matches were", () => {
    expect(usualWait([...found(1, 2, 3, 4, 5), ...gaveUp(...Array(20).fill(60))], now)).toBeNull();
  });

  it("is hardly moved by someone who opens the search and closes it at once, over and over", () => {
    expect(usualWait([...found(200, 40, 90, 50, 100), ...gaveUp(...Array(50).fill(1))], now)).toBe(90);
  });

  it("is not said of a handful of matches, or of old ones", () => {
    expect(usualWait([], now)).toBeNull();
    expect(usualWait(found(...Array(fewestMatches - 1).fill(10)), now)).toBeNull();
    expect(usualWait(Array(20).fill(search(10, true, now - searchesLast)), now)).toBeNull();
  });
});

describe("the searches kept", () => {
  it("are the last ones, of the last two weeks", () => {
    let kept: Search[] = [search(1, true, now - searchesLast)];
    kept = remember(kept, search(2, true));
    expect(kept).toEqual([search(2, true)]);
    for (let i = 0; i < searchesKept + 5; i++) kept = remember(kept, search(i, false));
    expect(kept).toHaveLength(searchesKept);
    expect(kept.at(-1)).toEqual(search(searchesKept + 4, false));
  });
});
