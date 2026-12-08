// PNG pictures, written and read with what the Workers runtime has: no canvas, no library, only
// `CompressionStream`. The board's picture is written as one (`picture.ts`), and the pieces drawn
// on it are read from the app's own (`pieces.ts`).
//
// Only what those need: eight bits a channel, not interlaced.

/** A picture as rows of pixels, top row first: `channels` bytes a pixel. 1 is grey, 2 grey and
 *  alpha, 3 red, green and blue, 4 those and alpha. */
export interface Pixels {
  width: number;
  height: number;
  channels: number;
  bytes: Uint8Array<ArrayBuffer>;
}

const signature = [137, 80, 78, 71, 13, 10, 26, 10];
/** A PNG's colour type for each count of channels. */
const colourTypes = [0, 0, 4, 2, 6];

const crcTable = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let bit = 0; bit < 8; bit++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

function crc(bytes: Uint8Array, from: number, to: number): number {
  let c = 0xffffffff;
  for (let i = from; i < to; i++) c = crcTable[(c ^ bytes[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

async function through(bytes: Uint8Array<ArrayBuffer>, stream: CompressionStream | DecompressionStream): Promise<Uint8Array<ArrayBuffer>> {
  return new Uint8Array(await new Response(new Blob([bytes]).stream().pipeThrough(stream)).arrayBuffer());
}

/** The picture as a PNG file. Each row is written as its difference from the row above, which a
 *  board's flat tiles make nearly all zeros: a third the size, and quicker to pack. */
export async function encodePNG(picture: Pixels): Promise<Uint8Array<ArrayBuffer>> {
  const { width, height, channels, bytes } = picture;
  const row = width * channels;
  const rows = new Uint8Array((row + 1) * height);
  for (let y = 0; y < height; y++) {
    const to = y * (row + 1);
    const from = y * row;
    if (y === 0) {
      rows.set(bytes.subarray(0, row), 1);
      continue;
    }
    rows[to] = 2; // "Up"
    for (let x = 0; x < row; x++) rows[to + 1 + x] = bytes[from + x] - bytes[from + x - row];
  }
  const packed = await through(rows, new CompressionStream("deflate"));

  const header = new Uint8Array(13);
  const view = new DataView(header.buffer);
  view.setUint32(0, width);
  view.setUint32(4, height);
  header.set([8, colourTypes[channels], 0, 0, 0], 8);

  const chunks: [string, Uint8Array][] = [["IHDR", header], ["IDAT", packed], ["IEND", new Uint8Array(0)]];
  const file = new Uint8Array(signature.length + chunks.reduce((sum, [, data]) => sum + 12 + data.length, 0));
  const out = new DataView(file.buffer);
  file.set(signature);
  let at = signature.length;
  for (const [name, data] of chunks) {
    out.setUint32(at, data.length);
    for (let i = 0; i < 4; i++) file[at + 4 + i] = name.charCodeAt(i);
    file.set(data, at + 8);
    out.setUint32(at + 8 + data.length, crc(file, at + 4, at + 8 + data.length));
    at += 12 + data.length;
  }
  return file;
}

/** Reads a PNG of eight bits a channel that is not interlaced and has no palette. Throws for any
 *  other: the pieces are the only ones read, and a test reads every one. */
export async function decodePNG(file: Uint8Array): Promise<Pixels> {
  if (signature.some((byte, i) => file[i] !== byte)) throw new Error("not a PNG");
  const view = new DataView(file.buffer, file.byteOffset, file.byteLength);
  let width = 0;
  let height = 0;
  let channels = 0;
  const data: Uint8Array[] = [];
  for (let at = signature.length; at + 12 <= file.length; ) {
    const length = view.getUint32(at);
    const name = String.fromCharCode(...file.subarray(at + 4, at + 8));
    const body = file.subarray(at + 8, at + 8 + length);
    if (name === "IHDR") {
      width = view.getUint32(at + 8);
      height = view.getUint32(at + 12);
      channels = colourTypes.indexOf(body[9], 1);
      if (body[8] !== 8 || channels < 1 || body[12] !== 0) throw new Error("a PNG this does not read");
    } else if (name === "IDAT") data.push(body);
    else if (name === "IEND") break;
    at += 12 + length;
  }
  if (!width || !height) throw new Error("a PNG with no header");

  const packed = new Uint8Array(data.reduce((sum, part) => sum + part.length, 0));
  data.reduce((at, part) => (packed.set(part, at), at + part.length), 0);
  const rows = await through(packed, new DecompressionStream("deflate"));
  const row = width * channels;
  if (rows.length !== (row + 1) * height) throw new Error("a PNG cut short");

  // Each row was written as its difference from the pixel before, the row above, or both.
  const bytes = new Uint8Array(row * height);
  for (let y = 0; y < height; y++) {
    const filter = rows[y * (row + 1)];
    const from = y * (row + 1) + 1;
    const to = y * row;
    for (let x = 0; x < row; x++) {
      const left = x >= channels ? bytes[to + x - channels] : 0;
      const up = y > 0 ? bytes[to + x - row] : 0;
      const upLeft = x >= channels && y > 0 ? bytes[to + x - row - channels] : 0;
      let predicted = 0;
      if (filter === 1) predicted = left;
      else if (filter === 2) predicted = up;
      else if (filter === 3) predicted = (left + up) >> 1;
      else if (filter === 4) {
        const p = left + up - upLeft;
        const a = Math.abs(p - left);
        const b = Math.abs(p - up);
        const c = Math.abs(p - upLeft);
        predicted = a <= b && a <= c ? left : b <= c ? up : upLeft;
      } else if (filter !== 0) throw new Error("a PNG with an unknown filter");
      bytes[to + x] = rows[from + x] + predicted;
    }
  }
  return { width, height, channels, bytes };
}
