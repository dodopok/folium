/**
 * What the server can read. Each reading has the prompt, the schema of the answer and how to turn it into what the
 * app expects.
 *
 * Titles come back exactly as printed because the app compares them with the library.
 */

const text = { type: "string" };
const flag = { type: "boolean" };
const confidence = { type: "string", enum: ["low", "medium", "high"] };

function object(properties) {
  return { type: "object", properties, required: Object.keys(properties), additionalProperties: false };
}

const COMMON_RULES =
  "Copy what is printed, in the original language and with its accents. Never complete or translate from memory: " +
  "use an empty string for anything that cannot be read.";

const book = {
  effort: "low",
  maxTokens: 4000,
  prompt: () =>
    "This photo shows one book from a home library in Brazil: its cover, spine, back cover or title page. " +
    `Identify it. ${COMMON_RULES} ` +
    "Write titles in normal capitalisation even when they are printed in capitals. " +
    "Separate several authors with a comma, and leave out translators and editors unless there is no author. " +
    "The ISBN is only what is printed in the photo. " +
    "Set found to false when there is no book. " +
    "Confidence is high only when the title is fully legible.",
  schema: object({
    found: flag,
    title: text,
    subtitle: text,
    author: text,
    publisher: text,
    year: text,
    isbn: text,
    confidence,
  }),
  toResponse: (answer) => answer,
};

const shelf = {
  effort: "medium",
  maxTokens: 24000,
  prompt: ({ width, height }) =>
    "This photo shows one shelf of a bookcase in a home library in Brazil. " +
    "List every book of the main shelf, one entry per physical book: standing books from left to right, then books " +
    "lying flat from top to bottom. Leave out books of the shelves above and below, which appear cut at the edges " +
    "of the photo, and anything that is not a book, such as toys, cups and notebooks. " +
    `${COMMON_RULES} ` +
    "Books may lean, be upside down or be partly covered: read each spine by itself and never join the text of two " +
    "books. When only the author, the publisher or a number can be read, leave the title empty. " +
    "Keep the volume number and the subtitle in the title when they are printed, because they tell apart the books " +
    "of a series. " +
    "Write titles in normal capitalisation even when they are printed in capitals. " +
    "readsUpwards is true when the title of a standing spine starts at the bottom and runs up. " +
    "Include books whose spine cannot be read, with isLegible false and empty texts. " +
    `The image is ${width} pixels wide and ${height} pixels high. ` +
    "For each spine give the box in absolute pixel coordinates of this image, with the origin at the top left, " +
    "tight around the spine.",
  schema: object({
    spines: {
      type: "array",
      items: object({
        left: { type: "integer" },
        top: { type: "integer" },
        right: { type: "integer" },
        bottom: { type: "integer" },
        title: text,
        author: text,
        publisher: text,
        isLyingFlat: flag,
        readsUpwards: flag,
        isLegible: flag,
      }),
    },
  }),
  toResponse: ({ spines }, { width, height }) => ({
    spines: spines
      .map(({ left, top, right, bottom, ...spine }) => ({
        box: [portion(left, width), portion(top, height), portion(right, width), portion(bottom, height)],
        ...spine,
      }))
      .filter(({ box: [left, top, right, bottom] }) => right > left && bottom > top),
  }),
};

const comic = {
  effort: "low",
  maxTokens: 4000,
  prompt: () =>
    "This photo shows the cover of one Brazilian comic, usually Turma da Mônica Jovem or an older magazine such as " +
    "Mônica, Cebolinha, Cascão, Chico Bento, Magali or a Disney or superhero title. " +
    "Read the series and the issue number, which is usually small, near the logo, the price or the barcode. " +
    "Never use the price, the date, an age rating or the part of a story, such as 1/2, as the number. " +
    "The number is null when it cannot be read. " +
    "Fill alternatives with up to three other numbers it could be, most likely first, only when in doubt. " +
    "Confidence is high only when every digit of the number is sharp. " +
    "isMonicaJovem is true only for the magazine Turma da Mônica Jovem. " +
    "Set found to false when there is no comic.",
  schema: object({
    found: flag,
    series: text,
    number: { anyOf: [{ type: "integer" }, { type: "null" }] },
    alternatives: { type: "array", items: { type: "integer" } },
    confidence,
    isMonicaJovem: flag,
  }),
  toResponse: (answer) => ({
    ...answer,
    alternatives: answer.alternatives.filter((number) => number > 0 && number !== answer.number).slice(0, 3),
  }),
};

export const readings = { book, shelf, comic };

/** Position from 0 to 1. */
function portion(pixel, side) {
  return Math.min(1, Math.max(0, pixel / side));
}
