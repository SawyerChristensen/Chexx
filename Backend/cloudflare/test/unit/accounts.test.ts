// The merge rules' pure parts (src/accounts/model.ts): which of two accounts is kept, and what the
// kept one takes from the other. The whole sign-in, against D1, is test/worker/accounts.test.ts.

import { describe, expect, it } from "vitest";
import { cleanName, earnings, isCountry, isPlayerID, keepsTheirs, newPlayerID, type Account } from "../../src/accounts/model";

function account(id: string, fields: Partial<Account> = {}): Account {
  return { id, name: id, country: "", elo: 1000, photoURL: null, avatar: null, achievements: {}, progress: {}, created: 0, seen: 0, claimed: false, identities: [], ...fields };
}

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
