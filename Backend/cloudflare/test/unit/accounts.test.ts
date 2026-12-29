// The merge rules' pure parts (src/accounts/model.ts): which of two accounts is kept, and what the
// kept one takes from the other. The whole sign-in, against D1, is test/worker/accounts.test.ts.

import { describe, expect, it } from "vitest";
import { cleanName, countingWins, earnings, isCountry, isPlayerID, isTally, keepsTheirs, mostTallies, newPlayerID, type Account, type Progress } from "../../src/accounts/model";

function account(id: string, fields: Partial<Account> = {}): Account {
  return { id, name: id, country: "", elo: 1000, photoURL: null, avatar: null, achievements: {}, progress: {}, created: 0, seen: 0, claimed: false, identities: [], ...fields };
}

const phone = "6F2C1C52-8A0B-4D0E-9B37-52C1D1B0A7E4";
const ipad = "0B1D8A1E-3C55-4E0F-8D5C-7F1A6B2C9D30";
const mac = "C9E3F7A4-1B2D-4C6E-A8F0-5D4B3A291807";

describe("of two accounts", () => {
  it("the older one with a profile is kept; a guest never counts as older", () => {
    const old = account("old", { created: 1 });
    const recent = account("new", { created: 2 });
    expect(keepsTheirs(old, recent)).toBe(true);
    expect(keepsTheirs(recent, old)).toBe(false);
    expect(keepsTheirs(account("guest", { created: 1, elo: null }), recent)).toBe(false);
    // Made at the same moment: the one signed in here stays.
    expect(keepsTheirs(account("a", { created: 1 }), account("b", { created: 1 }))).toBe(false);
  });

  it("the kept one takes every achievement, the larger win count, both sets of openings, and a flag if it has none", () => {
    const kept = account("phone", { country: "", elo: 1300, achievements: { hex_machina: true }, progress: { totalWins: 12, winningOpenings: ["e4"] } });
    const theirs = account("ipad", { country: "NL", elo: 1020, achievements: { hexathon: true, locked: false }, progress: { totalWins: 3, winningOpenings: ["f5"] } });
    expect(earnings(theirs, kept)).toEqual({
      achievements: { hex_machina: true, hexathon: true },
      progress: { totalWins: 12, winningOpenings: ["e4", "f5"] },
      country: "NL",
    });
    expect(earnings(theirs, { ...kept, country: "PL" }).country).toBe("PL");
  });

  it("the kept one has both accounts' wins that a device told apart, and the larger count of the others", () => {
    const wins = (theirs: Progress, kept: Progress) => earnings(account("ipad", { progress: theirs }), account("phone", { progress: kept })).progress;
    // 10 and 4 from before there were tallies, which may be the same games; 5, 2 and 1 told apart.
    expect(wins({ totalWins: 6, tallies: { [ipad]: 2 } }, { totalWins: 16, tallies: { [phone]: 5, [mac]: 1 } })).toEqual({
      totalWins: 18,
      tallies: { [phone]: 5, [mac]: 1, [ipad]: 2 },
    });
    // A device that has told both accounts of the same wins.
    expect(wins({ totalWins: 3, tallies: { [phone]: 3 } }, { totalWins: 12, tallies: { [phone]: 2 } })).toEqual({ totalWins: 13, tallies: { [phone]: 3 } });
    expect(wins({}, {})).toEqual({});
  });
});

describe("wins on several devices", () => {
  it("add up, and a report sent twice or out of order adds nothing", () => {
    let kept: Progress = { totalWins: 15 };
    kept = countingWins(kept, 16, { id: phone, wins: 1 });
    kept = countingWins(kept, 18, { id: ipad, wins: 3 });
    expect(kept).toEqual({ totalWins: 19, tallies: { [phone]: 1, [ipad]: 3 } });
    expect(countingWins(kept, 18, { id: ipad, wins: 3 })).toEqual(kept);
    expect(countingWins(kept, 17, { id: ipad, wins: 2 })).toEqual(kept);
    expect(countingWins(kept, 20, { id: ipad, wins: 4 })).toEqual({ totalWins: 20, tallies: { [phone]: 1, [ipad]: 4 } });
  });

  it("are never more than were won, whatever order devices win, report and hear back in", () => {
    // A small generator of its own, so a failure can be played again.
    let seed = 7;
    const random = (n: number) => (seed = (seed * 48271) % 2147483647) % n;
    for (let round = 0; round < 300; round++) {
      let kept: Progress = { totalWins: random(20) };
      let won = kept.totalWins!;
      const devices = [phone, ipad, mac].map((id) => ({ id, wins: 0, total: random(won + 1) }));
      const report = (d: (typeof devices)[number]) => {
        kept = countingWins(kept, d.total, d.wins ? { id: d.id, wins: d.wins } : undefined);
      };
      for (let step = 0; step < 40; step++) {
        const device = devices[random(3)];
        const what = random(3);
        if (what === 0) { won++; device.wins++; device.total++; }
        else if (what === 1) report(device);
        else device.total = Math.max(device.total, kept.totalWins! + device.wins - (kept.tallies?.[device.id] ?? 0));
        expect(kept.totalWins, `round ${round}`).toBeLessThanOrEqual(won);
      }
      devices.forEach(report);
      expect(kept.totalWins, `round ${round}`).toBe(won);
    }
  });

  it("count as ever from 2.0, which sends no tally: the larger number", () => {
    const kept = { totalWins: 19, tallies: { [phone]: 1, [ipad]: 3 } };
    expect(countingWins(kept, 12)).toEqual(kept);
    expect(countingWins(kept, 21)).toEqual({ ...kept, totalWins: 21 });
    expect(countingWins({}, 0)).toEqual({});
  });

  it("are kept apart for so many devices and no more", () => {
    const tallies = Object.fromEntries(Array.from({ length: mostTallies }, (_, i) => [`full-${i}`, 1]));
    const full = { totalWins: mostTallies, tallies };
    expect(countingWins(full, 101, { id: phone, wins: 1 })).toEqual({ totalWins: 101, tallies });
    expect(countingWins(full, 101, { id: "full-0", wins: 2 }).tallies!["full-0"]).toBe(2);
  });

  it("come under a made-up id, never a name an object already has", () => {
    expect(isTally({ id: phone, wins: 1 })).toBe(true);
    expect(isTally({ id: phone.toLowerCase(), wins: 1 })).toBe(true);
    for (const id of ["constructor", "__proto__", "", 7]) expect(isTally({ id, wins: 1 })).toBe(false);
    for (const wins of [0, -1, 1.5, "1", undefined]) expect(isTally({ id: phone, wins })).toBe(false);
    expect(isTally(null)).toBe(false);
  });
});

describe("a player", () => {
  it("has an id shaped like a Firebase uid, so 1.x's ids fit beside new ones", () => {
    const id = newPlayerID();
    expect(id).toMatch(/^[A-Za-z0-9]{28}$/);
    expect(isPlayerID(id)).toBe(true);
    expect(isPlayerID("../etc")).toBe(false);
  });

  it("has a name of at most 24 characters, and a flag of two capitals or none", () => {
    expect(cleanName("  Hexie  ")).toBe("Hexie");
    expect(cleanName("x".repeat(40)).length).toBe(24);
    expect(cleanName(42)).toBe("");
    expect(isCountry("NL")).toBe(true);
    expect(isCountry("")).toBe(true);
    expect(isCountry("nl")).toBe(false);
  });
});
