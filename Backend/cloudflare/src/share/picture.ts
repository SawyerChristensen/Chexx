// A picture of a finished game's board, which a message app shows under the game's link: the
// position the game ended in, drawn as the app draws it (`HexChessKit/UI/Board`), in the app's
// first theme, from White's side, on white. The last move's two tiles are tinted, and a checkmated
// king lies on its side, fallen to the right, on a red tile, as in the app (`BoardTint`,
// `BoardMateTile`, `Topple`).
//
// Drawn pixel by pixel: a Worker has no canvas. A tile is the pixels within its three pairs of
// edges, and a piece is the app's own picture of it, laid over (`pieces.ts`).

import { fromOf, toOf } from "../rules/board";
import type { Game } from "../rules/game";
import { kindOf, sideOf } from "../rules/rules";
import { piecePNGs, pieceSize } from "./pieces";
import { decodePNG, type Pixels } from "./png";

/** The picture is a square of this many pixels: a message's bubble is some 900 across. */
export const pictureSize = 1080;
/** From a tile's centre to a corner. The board is 17 of them wide and 19.05 tall, which leaves a
 *  margin all round: a bubble that is not square cuts the picture's sides off, not the board's. */
export const radius = 50;

type Colour = [number, number, number];
/** The beige theme (`AppTheme.beige`): the tiles by shade, and what tints the last move's two. */
const tiles: Colour[] = [[0xe8, 0xab, 0x6f], [0xd1, 0x8b, 0x47], [0xff, 0xce, 0x9e]];
const lastMove = { colour: [255, 237, 97] as Colour, opacity: 0.5 };
/** `BoardTheme.check`, the system's red. */
const mate: Colour = [255, 59, 48];

/** The pieces' pictures, by name, read once. */
let sprites: Promise<Map<string, Pixels>> | undefined;

function pieces(): Promise<Map<string, Pixels>> {
  sprites ??= (async () => {
    const read = new Map<string, Pixels>();
    for (const [name, base64] of Object.entries(piecePNGs)) {
      const piece = await decodePNG(Uint8Array.from(atob(base64), (c) => c.charCodeAt(0)));
      if (piece.width !== pieceSize || piece.height !== pieceSize) throw new Error(`${name} is not ${pieceSize} pixels a side`);
      read.set(name, piece);
    }
    return read;
  })();
  return sprites;
}

/** The board as `game` left it: red, green and blue for each pixel. */
export async function draw(game: Game): Promise<Pixels> {
  const board = game.variant.board;
  const picture: Pixels = { width: pictureSize, height: pictureSize, channels: 3, bytes: new Uint8Array(pictureSize * pictureSize * 3).fill(255) };

  // Tiles are flat on top, and White is at the bottom (`BoardLayout`).
  const halfHeight = Math.sqrt(3) / 2;
  const points = board.coordinates.map((tile) => ({ x: tile.q * 1.5, y: -(2 * tile.r + tile.q) * halfHeight }));
  const middle = (values: number[]) => (Math.min(...values) + Math.max(...values)) / 2;
  const midX = middle(points.map((p) => p.x));
  const midY = middle(points.map((p) => p.y));
  const centres = points.map((p) => ({ x: pictureSize / 2 + (p.x - midX) * radius, y: pictureSize / 2 + (p.y - midY) * radius }));

  const last = game.records.at(-1)?.move;
  const tinted = last === undefined ? [] : [fromOf(last), toOf(last)];
  const mated = game.outcome?.kind === "checkmate" ? game.board.royalCell(game.board.side) : -1;

  centres.forEach((centre, cell) => {
    const { q, r } = board.coordinates[cell];
    let colour = tiles[(((q - r) % 3) + 3) % 3];
    if (tinted.includes(cell)) colour = colour.map((c, i) => c + (lastMove.colour[i] - c) * lastMove.opacity) as Colour;
    if (cell === mated) colour = mate;
    tile(picture, centre.x, centre.y, colour);
  });

  const read = await pieces();
  centres.forEach((centre, cell) => {
    const code = game.board.cells[cell];
    if (code === 0) return;
    const kind = game.variant.pieces.find((k) => k.id === kindOf(code));
    const piece = kind && read.get(`${sideOf(code) === 0 ? "white" : "black"}_${kind.name}`);
    if (piece) lay(piece, picture, Math.round(centre.x - pieceSize / 2), Math.round(centre.y - pieceSize / 2), cell === mated);
  });
  return picture;
}

/** Fills a tile. A pixel on its edge is mixed by how much of it the tile covers, and the tile is
 *  half a pixel larger all round, which covers the hairline that smoothing leaves between two. */
function tile(picture: Pixels, cx: number, cy: number, colour: Colour): void {
  const inner = (radius * Math.sqrt(3)) / 2 + 0.5;
  const slant = Math.sqrt(3) / 2;
  const { width, height, bytes } = picture;
  for (let y = Math.max(0, Math.floor(cy - inner - 1)); y <= Math.min(height - 1, Math.ceil(cy + inner + 1)); y++) {
    const dy = y + 0.5 - cy;
    for (let x = Math.max(0, Math.floor(cx - radius - 2)); x <= Math.min(width - 1, Math.ceil(cx + radius + 2)); x++) {
      const dx = (x + 0.5 - cx) * slant;
      // How far past the nearest of the six edges, each a pair with the one across from it.
      const cover = inner + 0.5 - Math.max(Math.abs(dy), Math.abs(dx + dy / 2), Math.abs(dx - dy / 2));
      if (cover <= 0) continue;
      const at = (y * width + x) * 3;
      const share = Math.min(1, cover);
      for (let i = 0; i < 3; i++) bytes[at + i] = Math.round(bytes[at + i] + (colour[i] - bytes[at + i]) * share);
    }
  }
}

/** Lays a piece's picture over the board with its top left corner at (`left`, `top`); turned a
 *  quarter of a circle clockwise, onto its side, for a checkmated king. A piece's picture is square. */
function lay(piece: Pixels, picture: Pixels, left: number, top: number, fallen: boolean): void {
  const { width, channels } = piece;
  const coloured = channels >= 3;
  for (let y = 0; y < piece.height; y++) {
    for (let x = 0; x < width; x++) {
      const from = (fallen ? (piece.height - 1 - x) * width + y : y * width + x) * channels;
      const alpha = (channels === 2 || channels === 4 ? piece.bytes[from + channels - 1] : 255) / 255;
      const px = left + x;
      const py = top + y;
      if (alpha === 0 || px < 0 || py < 0 || px >= picture.width || py >= picture.height) continue;
      const at = (py * picture.width + px) * 3;
      for (let i = 0; i < 3; i++) {
        const value = piece.bytes[from + (coloured ? i : 0)];
        picture.bytes[at + i] = Math.round(picture.bytes[at + i] + (value - picture.bytes[at + i]) * alpha);
      }
    }
  }
}
