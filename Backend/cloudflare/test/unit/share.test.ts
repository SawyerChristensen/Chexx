// A finished game's link, on the studio's site (`src/share`): the server's reading of a link
// against the links `Tests/Formats/SharedGameTests.swift` pins, the board's picture, and what the
// Worker answers. Anyone can write a link, so much of this is what is refused.

import { readFileSync } from "node:fs";
import { crc32, inflateSync } from "node:zlib";
import { describe, expect, it } from "vitest";
import { fromOf, promotionOf, toOf } from "../../src/rules/board";
import { Game } from "../../src/rules/game";
import { decodeHexPgn } from "../../src/rules/hexpgn";
import { kindOf, sideOf } from "../../src/rules/rules";
import { Black, Kind, White, glinski } from "../../src/rules/variant";
import { iconSize } from "../../src/share/icon";
import { longestGame, longestName, readGame, resultText } from "../../src/share/link";
import { draw, pictureSize, radius } from "../../src/share/picture";
import { piecePNGs, pieceSize } from "../../src/share/pieces";
import { decodePNG, encodePNG, type Pixels } from "../../src/share/png";
import { answer } from "../../src/share/share";

/** `SharedGameTests.mateLink`: White mates in nine, e5 Ng9 … Nxi7#. */
const mate = "g=glinski&m=5Wt4ucABaCsn3r83MeBti4hr9319Xx7706GVE2i84q7E7CNk9Pw";
/** `SharedGameTests.promotionsLink`: one of each piece a pawn may become, then a draw agreed. */
const promotions = "g=glinski&m=10W20b2La3BH&e=d";
const home = "https://owlorchard.com/hexchess/game";

const board = glinski.board;
const cell = (name: string) => board.cellNamed(name);
const v1Games: { hexPgn: number[]; status: string }[] = JSON.parse(readFileSync(new URL("../../../../Tests/Support/Fixtures/v1-games.json", import.meta.url), "utf8"));

/** A game's moves as a link writes them (`SharedMoves.text(for:)`): the tests' own writing, which
 *  the two pinned links hold to Swift's. */
function written(moves: number[]): string {
  const digits = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
  return moves
    .map((move) => {
      const place = promotionOf(move) ? glinski.pieces.findIndex((k) => k.id === promotionOf(move)) + 1 : 0;
      const number = (fromOf(move) * board.cellCount + toOf(move)) * (glinski.pieces.length + 1) + place;
      return digits[Math.floor(number / 3844)] + digits[Math.floor(number / 62) % 62] + digits[number % 62];
    })
    .join("");
}

describe("a link's game", () => {
  it("is the game Swift wrote", () => {
    const shared = readGame(mate)!;
    expect(shared.game.records.map((r) => r.notation).join(" ")).toBe("e5 Ng9 Nf4 Rh8 d5 Rd8 i4 Re8 g5 g6 Bxk7 Ri5 Bxh8+ Bxh8 Nxg6 Rh6 Nxi7#");
    expect(shared.game.outcome).toEqual({ kind: "checkmate", winner: White });
    expect(shared).toMatchObject({ ending: "checkmate", winner: White, names: [null, null] });
    expect(resultText(shared)).toBe("White wins by Checkmate!");
  });

  it("promotes to the piece Swift wrote", () => {
    const shared = readGame(promotions)!;
    const pieces = ["b2", "b6", "c3", "c6"].map((name) => shared.game.board.cells[cell(name)]);
    expect(pieces.map(kindOf)).toEqual([Kind.Queen, Kind.Rook, Kind.Bishop, Kind.Knight]);
    expect(pieces.map(sideOf)).toEqual([White, Black, White, Black]);
    expect(resultText(shared)).toBe("Draw by Agreement!");
  });

  // Promotions among them, and captures en passant 2.0 would not allow.
  it("is every recorded game's, move for move", () => {
    for (const v1 of v1Games) {
      const moves = decodeHexPgn(v1.hexPgn);
      const over = Game.trusting(moves).outcome !== null;
      const shared = readGame(`g=glinski&m=${written(moves)}${over ? "" : "&e=d"}`);
      expect(shared?.game.moves).toEqual(moves);
    }
  });

  it.each([
    ["e=rw", "Black wins by Resignation!", Black],
    ["e=rb", "White wins by Resignation!", White],
    ["e=d", "Draw by Agreement!", null],
  ])("ended by its players with %s: %s", (ending, words, winner) => {
    for (const moves of ["", "&m=5Wt4ucABaCsn"]) {
      const shared = readGame(`g=glinski${moves}&${ending}`)!;
      expect(shared.winner).toBe(winner);
      expect(resultText(shared)).toBe(words);
    }
  });

  it("names the winner as the link does", () => {
    expect(resultText(readGame(`${mate}&w=Sam&b=Ada`)!)).toBe("Sam wins by Checkmate!");
    expect(resultText(readGame("g=glinski&w=Sam&b=CPU%20%28Hard%29&e=rw")!)).toBe("CPU (Hard) wins by Resignation!");
    expect(resultText(readGame("g=glinski&b=Ada&e=rb")!)).toBe("White wins by Resignation!");
  });

  it("keeps a name to one short line", () => {
    const names = (w: string) => readGame(`g=glinski&w=${encodeURIComponent(w)}&e=d`)!.names;
    expect(names("  Sam\nthe\tRook \u0000")).toEqual(["Sam the Rook", null]);
    expect(names(" \n ")).toEqual([null, null]);
    expect(Array.from(names("a".repeat(300))[0]!)).toHaveLength(longestName);
    // As Swift reads it: a plus is a plus, not a space.
    expect(readGame("g=glinski&w=1+1&e=d")!.names[0]).toBe("1+1");
  });

  it("passes over an item it does not know, or cannot read", () => {
    expect(readGame(mate.replace("g=", "later=1&g=") + "&also")?.ending).toBe("checkmate");
    expect(readGame(`${mate}&w=%E0%A4%A`)?.names).toEqual([null, null]);
  });
});

describe("what is not a game", () => {
  it.each([
    ["nothing", ""],
    ["no variant", "m=000&e=d"],
    ["a variant it does not know", "g=mccooey&e=d"],
    ["a game still going", "g=glinski&m=5Wt4uc"],
    ["no moves and no ending", "g=glinski"],
    ["an ending it does not know", "g=glinski&e=won"],
    ["an ending by its players after the board's own", `${mate}&e=rw`],
    ["a move cut short", "g=glinski&m=5Wt4u&e=d"],
    ["a character no move has", "g=glinski&m=5W-&e=d"],
    ["a number no move is", "g=glinski&m=zzz&e=d"],
    ["a move from an empty tile", "g=glinski&m=000&e=d"],
    ["a move by the side not to move", "g=glinski&m=20b&e=d"],
    ["a game longer than any", `g=glinski&m=${"5Wt".repeat(longestGame + 1)}&e=d`],
  ])("%s", (_, query) => {
    expect(readGame(query)).toBeNull();
  });

  // Whatever is lost from its end, a link is never taken for a shorter game.
  it("a link cut short, wherever", () => {
    for (const whole of [mate, "g=glinski&w=Sam&b=Ada&m=5Wt4ucABaCsn3r83Me&e=rb"]) {
      for (let length = 0; length < whole.length; length++) expect(readGame(whole.slice(0, length)), whole.slice(0, length)).toBeNull();
    }
  });
});

// Moves no game has, each from a piece of the side to move, as the reader insists, and to anywhere
// at all: its own pieces, the kings, a promotion in the middle of the board
// (`SharedGameTests.movesNoGameHasAreNeverTrappedOn`). Read or refused, and drawn, never thrown on.
describe("moves no game has", () => {
  it("are never trapped on", async () => {
    let state = 1;
    const random = (below: number) => {
      state = (Math.imul(state, 1664525) + 1013904223) >>> 0;
      return Math.floor((state / 2 ** 32) * below);
    };
    let read = 0;
    for (let seed = 0; seed < 300; seed++) {
      const game = new Game();
      const moves: number[] = [];
      for (let ply = 0; ply < 80; ply++) {
        const own = [...game.board.cells.keys()].filter((c) => game.board.cells[c] !== 0 && sideOf(game.board.cells[c]) === game.sideToMove);
        if (!own.length) break;
        const move = (own[random(own.length)] | (random(board.cellCount) << 8) | ((random(6) === 0 ? glinski.pieces[random(glinski.pieces.length)].id : 0) << 16)) >>> 0;
        try {
          game.playTrusted(move);
        } catch {
          break;
        }
        moves.push(move);
      }
      const shared = readGame(`g=glinski&m=${written(moves)}${game.outcome ? "" : "&e=d"}`);
      if (!shared) continue;
      read++;
      expect(shared.game.moves).toEqual(moves);
      if (seed % 10 === 0) await draw(shared.game);
    }
    expect(read).toBeGreaterThan(200);
  }, 30_000);
});

describe("a PNG", () => {
  const noise = (width: number, height: number, channels: number): Pixels => {
    const bytes = new Uint8Array(width * height * channels);
    for (let i = 0; i < bytes.length; i++) bytes[i] = (i * 2654435761) >>> 24;
    return { width, height, channels, bytes };
  };

  it.each([1, 2, 3, 4])("comes back as it was written, with %i channels", async (channels) => {
    const picture = noise(37, 19, channels);
    expect(await decodePNG(await encodePNG(picture))).toEqual(picture);
  });

  // Against Node's own zlib, not the code that wrote it.
  it("is one any reader reads: its chunks' sums are right and its rows unpack", async () => {
    const picture = noise(40, 30, 3);
    const file = await encodePNG(picture);
    expect([...file.subarray(0, 8)]).toEqual([137, 80, 78, 71, 13, 10, 26, 10]);
    const view = new DataView(file.buffer);
    const names: string[] = [];
    let rows = 0;
    for (let at = 8; at < file.length; ) {
      const length = view.getUint32(at);
      const name = String.fromCharCode(...file.subarray(at + 4, at + 8));
      names.push(name);
      expect(view.getUint32(at + 8 + length), name).toBe(crc32(file.subarray(at + 4, at + 8 + length)));
      if (name === "IHDR") expect([view.getUint32(at + 8), view.getUint32(at + 12), ...file.subarray(at + 16, at + 21)]).toEqual([40, 30, 8, 2, 0, 0, 0]);
      if (name === "IDAT") rows = inflateSync(file.subarray(at + 8, at + 8 + length)).length;
      at += 12 + length;
    }
    expect(names).toEqual(["IHDR", "IDAT", "IEND"]);
    expect(rows).toBe((40 * 3 + 1) * 30);
  });

  it("that is not one is refused", async () => {
    await expect(decodePNG(new Uint8Array(40))).rejects.toThrow();
  });

  it("reads every piece's picture, at the size the board draws it", async () => {
    expect(Object.keys(piecePNGs).sort()).toEqual(["black", "white"].flatMap((side) => glinski.pieces.map((kind) => `${side}_${kind.name}`)).sort());
    for (const [name, base64] of Object.entries(piecePNGs)) {
      const piece = await decodePNG(Uint8Array.from(atob(base64), (c) => c.charCodeAt(0)));
      expect([piece.width, piece.height, piece.channels], name).toEqual([pieceSize, pieceSize, 2]);
      // Something of it is drawn, and its corner is clear.
      const alphas = piece.bytes.filter((_, i) => i % 2 === 1);
      expect(Math.max(...alphas), name).toBe(255);
      expect(alphas[0], name).toBe(0);
    }
  });
});

describe("the board's picture", () => {
  /** A tile's centre in the picture, as `draw` places it. */
  const centreOf = (name: string): { x: number; y: number } => {
    const tiles = board.coordinates.map((tile) => ({ x: tile.q * 1.5, y: -(2 * tile.r + tile.q) * (Math.sqrt(3) / 2) }));
    const middle = (values: number[]) => (Math.min(...values) + Math.max(...values)) / 2;
    const tile = tiles[cell(name)];
    return { x: pictureSize / 2 + (tile.x - middle(tiles.map((t) => t.x))) * radius, y: pictureSize / 2 + (tile.y - middle(tiles.map((t) => t.y))) * radius };
  };
  const colourAt = (picture: Pixels, x: number, y: number): number[] => [...picture.bytes.subarray((y * pictureSize + x) * 3, (y * pictureSize + x) * 3 + 3)];
  /** The picture's colour `dx` pixels right of a tile's centre. */
  const colourOf = (picture: Pixels, name: string, dx = 0): number[] => colourAt(picture, Math.floor(centreOf(name).x) + dx, Math.floor(centreOf(name).y));

  it("is the board as the game ended, in the app's colours", async () => {
    const picture = await draw(readGame(mate)!.game);
    expect([picture.width, picture.height, picture.channels]).toEqual([pictureSize, pictureSize, 3]);
    expect(colourAt(picture, 0, 0)).toEqual([255, 255, 255]);
    // Empty tiles of each shade (`AppTheme.beige`), by `BoardShape.shade(of:)`.
    expect(colourOf(picture, "f6")).toEqual([0xe8, 0xab, 0x6f]);
    expect(colourOf(picture, "a1")).toEqual([0xd1, 0x8b, 0x47]);
    expect(colourOf(picture, "a3")).toEqual([0xff, 0xce, 0x9e]);
    // The last move, Nxi7#, left g6, which is tinted: half way to the tint.
    const plain = colourOf(await draw(readGame("g=glinski&e=d")!.game), "g6");
    expect(colourOf(picture, "g6")).toEqual(plain.map((c, i) => Math.round(c + ([255, 237, 97][i] - c) * 0.5)));
    // The mated king's tile is red, between the king's picture and the tile's corner.
    expect(colourOf(picture, "g10", Math.ceil(pieceSize / 2) + 2)).toEqual([255, 59, 48]);
    // A piece is drawn where one stands: under White's king the tile does not show.
    expect(colourOf(picture, "g1")).not.toEqual(colourOf(await draw(Game.from("Kf1", "Kg10")), "g1"));
  });

  it("lays a checkmated king on its side", async () => {
    // The same king on the same tile, mated and standing: one's picture is the other's turned a
    // quarter of a circle clockwise, so a row of it read rightward is a column of the other read
    // upward, its head at the right.
    const mated = await draw(readGame(mate)!.game);
    const standing = await draw(Game.from("Kg1", "Kg10"));
    const left = Math.round(centreOf("g10").x - pieceSize / 2);
    const top = Math.round(centreOf("g10").y - pieceSize / 2);
    // Black's king is drawn in black, which neither the tile nor the red under a mated king is.
    const isInk = (picture: Pixels, x: number, y: number) => colourAt(picture, left + x, top + y)[0] < 128;
    const column = (picture: Pixels, x: number) => Array.from({ length: pieceSize }, (_, y) => isInk(picture, x, y));
    const row = (picture: Pixels, y: number) => Array.from({ length: pieceSize }, (_, x) => isInk(picture, x, y));
    for (const line of [Math.floor(pieceSize / 2), Math.floor(pieceSize / 3)]) {
      expect(column(standing, line).filter(Boolean).length).toBeGreaterThan(10);
      expect(row(mated, line)).toEqual(column(standing, line).reverse());
    }
  });
});

describe("the Worker", () => {
  const get = (address: string, method = "GET") => answer(new Request(address, { method }));

  it("answers a game's link with a page whose preview is its board", async () => {
    const response = (await get(`${home}?${mate}&w=Sam&wi=abc123&b=Ada`))!;
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toBe("text/html; charset=utf-8");
    const page = await response.text();
    expect(page).toContain('<meta property="og:title" content="Sam wins by Checkmate! · Hex Chess">');
    // The picture's address is the board alone: no names, no ids.
    expect(page).toContain(`<meta property="og:image" content="${home}.png?${mate.replace("&", "&#38;")}">`);
    expect(page).toContain(`<meta property="og:image:width" content="${pictureSize}">`);
    expect(page).toContain("White: Sam · Black: Ada");
    // The link itself, for Safari's banner to hand the app.
    expect(page).toContain(`app-argument=${`${home}?${mate}&w=Sam&wi=abc123&b=Ada`.replaceAll("&", "&#38;")}"`);
  });

  it("draws the board the page names", async () => {
    const response = (await get(`${home}.png?${mate}`))!;
    expect(response.status).toBe(200);
    expect(response.headers.get("Content-Type")).toBe("image/png");
    const picture = await decodePNG(new Uint8Array(await response.arrayBuffer()));
    const drawn = await draw(readGame(mate)!.game);
    expect([picture.width, picture.height, picture.channels]).toEqual([pictureSize, pictureSize, 3]);
    expect(Buffer.compare(picture.bytes, drawn.bytes)).toBe(0);
  });

  it("reads a link with a slash before its `?`, as the app does", async () => {
    expect((await get(`${home}/?${promotions}`))!.status).toBe(200);
  });

  it("writes a name as words, whatever it holds", async () => {
    const name = encodeURIComponent(`<script>alert("x")</script>`);
    const page = await (await get(`${home}?g=glinski&w=${name}&e=rb`))!.text();
    expect(page).not.toContain("<script");
    expect(page).toContain("&#60;script&#62;alert(&#34;x&#34;)&#60;/script&#62; wins by Resignation!");
    expect((await get(`${home}?g=glinski&e=d`))!.headers.get("Content-Security-Policy")).toContain("default-src 'none'");
  });

  it("says so, of a link that is not a whole game", async () => {
    const page = (await get(`${home}?g=glinski&m=5Wt4uc`))!;
    expect(page.status).toBe(404);
    expect(await page.text()).not.toContain("og:image");
    expect((await get(`${home}.png?g=glinski&m=5Wt4uc`))!.status).toBe(404);
    expect((await get(home))!.status).toBe(404);
  });

  it("has Hex Chess's icon for its link's icon, not the studio's owl", async () => {
    // A message app takes the apple-touch-icon before the icon, so both name the app's.
    for (const link of [`${home}?${mate}`, `${home}?g=glinski&m=5Wt4uc`]) {
      const page = await (await get(link))!.text();
      expect(page, link).toContain('<link rel="icon" href="/hexchess/game-icon.png" type="image/png">');
      expect(page, link).toContain('<link rel="apple-touch-icon" href="/hexchess/game-icon.png">');
      expect(page, link).not.toContain("/assets/owl");
    }
  });

  it("answers that icon itself: the app's, flat and square, whatever the game", async () => {
    const icon = (await get(`${home}-icon.png`))!;
    expect(icon.status).toBe(200);
    expect(icon.headers.get("Content-Type")).toBe("image/png");
    const bytes = new Uint8Array(await icon.arrayBuffer());
    const picture = await decodePNG(bytes);
    expect([picture.width, picture.height]).toEqual([iconSize, iconSize]);
    // Square to its corners, as an apple-touch-icon is: a phone rounds them itself.
    const alpha = picture.channels === 4 ? [picture.bytes[3], picture.bytes[picture.bytes.length - 1]] : [255, 255];
    expect(alpha).toEqual([255, 255]);
    const ofAGame = new Uint8Array(await (await get(`${home}-icon.png?${mate}`))!.arrayBuffer());
    expect(Buffer.compare(ofAGame, bytes)).toBe(0);
  });

  it("only reads: nothing is sent to it", async () => {
    expect((await get(`${home}?${mate}`, "POST"))!.status).toBe(405);
    expect((await get(`${home}?${mate}`, "HEAD"))!.status).toBe(200);
  });

  it("leaves every other address to the site", async () => {
    for (const path of ["/hexchess/games", "/hexchess/game/more", "/hexchess/game.jpg", "/hexchess/join/QWERTY", "/"]) {
      expect(await get(`https://owlorchard.com${path}?${mate}`), path).toBeNull();
    }
  });
});

describe("wrangler.share.toml", () => {
  const toml = readFileSync(new URL("../../wrangler.share.toml", import.meta.url), "utf8");
  const lines = toml.split("\n").filter((line) => !line.trim().startsWith("#"));

  // A route without a `*` matches no address with a `?`: every link would miss the Worker.
  it("stands in front of the site for a game's addresses alone", () => {
    expect(lines).toContain('routes = [{ pattern = "owlorchard.com/hexchess/game*", zone_name = "owlorchard.com" }]');
  });

  it("keeps nothing: no database, no bucket, no object, and no log of an address", () => {
    expect(lines.some((line) => /d1_databases|r2_buckets|durable_objects|kv_namespaces/.test(line))).toBe(false);
    expect(lines).toContain("invocation_logs = false");
  });

  it("is not also at a workers.dev address", () => {
    expect(lines).toContain("workers_dev = false");
    expect(lines).toContain("preview_urls = false");
  });

  it("shares no rate limit with the game server", () => {
    const ids = (text: string) => [...text.matchAll(/namespace_id = "(\d+)"/g)].map((m) => m[1]);
    const games = ids(readFileSync(new URL("../../wrangler.toml", import.meta.url), "utf8"));
    expect(ids(toml)).toHaveLength(1);
    expect(games).not.toContain(ids(toml)[0]);
  });

  // workerd refuses to start a Worker whose main module exports anything but its handlers.
  it("has a main module that exports only the handler", () => {
    const index = readFileSync(new URL("../../src/share/index.ts", import.meta.url), "utf8");
    expect(index.split("\n").filter((line) => line.startsWith("export "))).toEqual(["export default {"]);
  });
});
