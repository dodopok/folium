import { HttpError } from "./httpError.js";

/** Limits of the high-resolution vision tier. Larger images are shrunk before Claude sees them. */
const MAX_EDGE = 2576;
const MAX_TOKENS = 4784;
const PATCH = 28;

/** Frame headers that carry the size of the picture. The others in this range are tables. */
const SIZE_MARKERS = new Set([
  0xc0, 0xc1, 0xc2, 0xc3, 0xc5, 0xc6, 0xc7, 0xc9, 0xca, 0xcb, 0xcd, 0xce, 0xcf,
]);

/**
 * Checks that the text is a JPEG in base 64 and reads its size from the header.
 *
 * @param {unknown} base64
 * @returns {{ data: string, width: number, height: number }}
 */
export function parseJPEG(base64) {
  if (typeof base64 !== "string" || !/^[A-Za-z0-9+/]+={0,2}$/.test(base64)) {
    throw new HttpError(400, "invalid_image");
  }
  const size = jpegSize(Buffer.from(base64, "base64"));
  if (!size) throw new HttpError(400, "invalid_image");
  return { data: base64, ...size };
}

function jpegSize(bytes) {
  if (bytes.length < 4 || bytes.readUInt16BE(0) !== 0xffd8) return null;
  let offset = 2;
  while (offset + 9 <= bytes.length) {
    if (bytes[offset] !== 0xff) return null;
    const marker = bytes[offset + 1];
    if (marker === 0xff) {
      offset += 1;
      continue;
    }
    if (SIZE_MARKERS.has(marker)) {
      const height = bytes.readUInt16BE(offset + 5);
      const width = bytes.readUInt16BE(offset + 7);
      return width > 0 && height > 0 ? { width, height } : null;
    }
    offset += 2 + bytes.readUInt16BE(offset + 2);
  }
  return null;
}

/**
 * Size of the picture as Claude sees it, which is the space its coordinates are in.
 *
 * @returns {{ width: number, height: number }}
 */
export function visibleSize(width, height) {
  if (fits(width, height)) return { width, height };
  if (height > width) {
    const rotated = visibleSize(height, width);
    return { width: rotated.height, height: rotated.width };
  }
  const aspect = width / height;
  let fitting = 1;
  let tooLarge = width;
  while (fitting + 1 < tooLarge) {
    const middle = Math.floor((fitting + tooLarge) / 2);
    if (fits(middle, Math.max(roundHalfToEven(middle / aspect), 1))) fitting = middle;
    else tooLarge = middle;
  }
  return { width: fitting, height: Math.max(roundHalfToEven(fitting / aspect), 1) };
}

function fits(width, height) {
  const columns = Math.ceil(width / PATCH);
  const rows = Math.ceil(height / PATCH);
  return columns * PATCH <= MAX_EDGE && rows * PATCH <= MAX_EDGE && columns * rows <= MAX_TOKENS;
}

/** The API rounds exact halves to the even neighbour. */
function roundHalfToEven(value) {
  const floor = Math.floor(value);
  if (value - floor !== 0.5) return Math.round(value);
  return floor % 2 === 0 ? floor : floor + 1;
}
