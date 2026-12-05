// A made-up 1.x Firebase: sign-ins and `users` documents with every case the import's rules decide
// (CLOUDFLARE_PLAN.md §6.1), and 120 ordinary players so the top 100 has a cut. Nobody real is in it.
// `test/fixtures/legacy-export.json` is what `npm run export` makes of it; a unit test checks the two
// agree. After changing this file, write the fixture again:
//
//   npx tsx test/made-up-firebase.ts

import { fakeFirebase, jpegBase64, signIn, type FakeFirebase } from "./fake-google";

/** When the fixture says it was exported. */
export const exportedAt = new Date("2026-12-05T12:00:00.000Z");

export function madeUpFirebase(): FakeFirebase {
  const firebase = fakeFirebase();
  const user = (uid: string, fields: Record<string, unknown>, createTime = "2024-03-01T12:00:00.000000Z") => firebase.users.set(uid, { fields, createTime });

  // Apple, with a 2.0 test build's photo, a flag, achievements and progress: the top of the board.
  firebase.signIns.push(signIn("anaApple0001", { "apple.com": "001234.apple.ana" }, "1690000000000"));
  user("anaApple0001", {
    displayName: "Ana",
    country: "PL",
    eloScore: 1712,
    avatar: jpegBase64(1),
    achievements: { hex_machina: true, hexathon: true, hexplorer: false },
    achievementProgress: { totalWins: 41, winningOpenings: ["f5", "e4", "f5"] },
    deviceToken: "a device token the import never reads",
    fcmToken: "nor this",
  });
  // Google, with 1.x's Google photo as a link.
  firebase.signIns.push(signIn("cyGoogle0002", { "google.com": "109876543210" }, "1691000000000"));
  user("cyGoogle0002", { displayName: "Cy", country: "nl", eloScore: 1650, profileImageURL: "https://lh3.googleusercontent.com/a/cy=s200", achievements: { friendly_hexchange: true } });
  // Email and password: comes with the email, no password (item 6). A name SQL must quote.
  firebase.signIns.push(signIn("boEmail00003", { password: "bo@example.com" }, "1692000000000", "bo@example.com"));
  user("boEmail00003", { displayName: "Bo O'Brien; --", country: "IE", eloScore: 1650 });
  // Apple and a teamPlayerID from a test build of 2.0: Game Center comes too (item 7).
  firebase.signIns.push(signIn("deeTeamGC004", { "apple.com": "001234.apple.dee", "gc.apple.com": "T:_dee0123456789" }, "1693000000000"));
  user("deeTeamGC004", { displayName: "Dee", country: "US", eloScore: 1500, gameCenterPhotoBase64: jpegBase64(4) });
  // A gamePlayerID only: not what 2.0 proves, so it stays behind.
  firebase.signIns.push(signIn("eveGamePl005", { "google.com": "105555555555", "gc.apple.com": "G:1234567890" }, "1694000000000"));
  user("eveGamePl005", { displayName: "Eve", eloScore: 1400 });
  // No rating in the document: comes over at 1000.
  firebase.signIns.push(signIn("fayNoElo0006", { "apple.com": "001234.apple.fay" }, "1695000000000"));
  user("fayNoElo0006", { displayName: "Fay", country: "FR" });
  // 1.x's placeholders, and a photo that isn't a JPEG: name, flag and photo stay behind.
  firebase.signIns.push(signIn("gusPlaceh007", { "apple.com": "001234.apple.gus" }, "1696000000000"));
  user("gusPlaceh007", { displayName: "none found on hard drive", country: "none found on server", eloScore: 1100, gameCenterPhotoBase64: btoa("\x89PNG not a jpeg") });

  // Left out: guests (one with a stray document), a sign-in with no document, a deleted account's
  // document.
  for (let i = 1; i <= 5; i++) firebase.signIns.push(signIn(`guest${String(i).padStart(7, "0")}`));
  user("guest0000001", { displayName: "a guest", eloScore: 1999 });
  firebase.signIns.push(signIn("hal0NoDoc008", { "google.com": "108888888888" }));
  user("ivyDeleted09", { displayName: "Ivy", eloScore: 1800 });

  // 120 ordinary players, some tied, so the top 100 has a cut and an order for ties.
  for (let i = 1; i <= 120; i++) {
    const uid = `player${String(i).padStart(6, "0")}`;
    firebase.signIns.push(signIn(uid, { "apple.com": `001234.apple.p${i}` }, String(1700000000000 + i * 86_400_000)));
    user(uid, { displayName: `Player ${i}`, country: ["DE", "JP", "BR", ""][i % 4], eloScore: 1000 + ((i * 37) % 300) - 100 });
  }
  return firebase;
}

// Run directly: writes the fixture from this made-up Firebase, with the real export.
if (process.argv[1]?.endsWith("made-up-firebase.ts")) {
  const { answerGoogle, testServiceKey } = await import("./fake-google");
  const { exportFirebase } = await import("../scripts/export");
  const { legacyFirebase } = await import("../src/legacy/firebase");
  const { writeFileSync } = await import("node:fs");
  const key = await testServiceKey();
  const firebase = madeUpFirebase();
  const reader = legacyFirebase({ GOOGLE_SERVICE_KEY: key.json, FIREBASE_PROJECT: "hexchess-2ca93" }, async (url, init) => {
    const answer = await answerGoogle(firebase, key.publicKey, "hexchess-2ca93", url, init);
    if (!answer) throw new Error(`reached ${url}`);
    return answer;
  })!;
  const file = await exportFirebase(reader, "hexchess-2ca93", exportedAt);
  writeFileSync(new URL("./fixtures/legacy-export.json", import.meta.url), `${JSON.stringify(file, null, 1)}\n`);
  console.log(`wrote test/fixtures/legacy-export.json: ${file.players.length} entries`);
}
