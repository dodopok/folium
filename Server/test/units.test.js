import assert from "node:assert/strict";
import { test } from "node:test";

import { requireAppToken } from "../src/auth.js";
import { readConfig } from "../src/config.js";
import { DailyLimiter } from "../src/dailyLimiter.js";
import { parseJPEG, visibleSize } from "../src/image.js";
import { readings } from "../src/readings.js";
import { jpeg, spineAnswer } from "./support.js";

test("config has safe defaults", () => {
  assert.deepEqual(readConfig({}), {
    port: 8080,
    appToken: "",
    apiKey: "",
    model: "claude-opus-5-6",
    dailyLimit: 600,
  });
  assert.equal(readConfig({ DAILY_LIMIT: "-3" }).dailyLimit, 600);
  assert.equal(readConfig({ DAILY_LIMIT: "25", PORT: "3000" }).dailyLimit, 25);
});

test("only the right token gets in", () => {
  assert.doesNotThrow(() => requireAppToken("Bearer family", "family"));
  for (const header of [undefined, "", "family", "Bearer other", "Bearer family2", "bearer family"]) {
    assert.throws(() => requireAppToken(header, "family"), { status: 401 });
  }
  assert.throws(() => requireAppToken("Bearer ", ""), { status: 503 });
});

test("the daily limit starts over the next day", () => {
  let now = new Date("2026-12-21T23:59:00Z");
  const limiter = new DailyLimiter(2, () => now);
  limiter.consume();
  limiter.consume();
  assert.throws(() => limiter.consume(), { status: 429 });
  now = new Date("2026-12-22T00:01:00Z");
  assert.doesNotThrow(() => limiter.consume());
});

test("reads the size of a JPEG", () => {
  const { width, height } = parseJPEG(jpeg(1932, 2576));
  assert.deepEqual({ width, height }, { width: 1932, height: 2576 });
});

test("refuses what is not a JPEG", () => {
  const png = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0, 0, 0, 0]).toString("base64");
  for (const value of [undefined, 12, "", "not base 64!", png, jpeg(0, 10)]) {
    assert.throws(() => parseJPEG(value), { status: 400 });
  }
});

test("knows the size at which Claude sees a photo", () => {
  assert.deepEqual(visibleSize(1050, 1400), { width: 1050, height: 1400 });
  const { width, height } = visibleSize(2576, 1932);
  assert.ok(width < 2576);
  assert.ok(Math.ceil(width / 28) * Math.ceil(height / 28) <= 4784);
  assert.ok(Math.abs(width / height - 2576 / 1932) < 0.002);
  const portrait = visibleSize(1932, 2576);
  assert.deepEqual(portrait, { width: height, height: width });
});

test("shelf corners become parts of the photo, with the box around them", () => {
  const { spines } = readings.shelf.toResponse(
    {
      spines: [
        spineAnswer([[100, 60], [150, 50], [200, 440], [150, 450]], { isCovered: true }),
        spineAnswer([[900, 0], [1100, 0], [1100, 500], [900, 500]]),
        spineAnswer([[300, 10], [300, 10], [300, 400], [300, 400]]),
      ],
    },
    { width: 1000, height: 500 },
  );
  assert.deepEqual(spines.map((item) => item.box), [
    [0.1, 0.1, 0.2, 0.9],
    [0.9, 0, 1, 1],
  ]);
  assert.deepEqual(spines[0].corners, [
    [0.1, 0.12],
    [0.15, 0.1],
    [0.2, 0.88],
    [0.15, 0.9],
  ]);
  assert.equal(spines[0].title, "A");
  assert.deepEqual(spines.map((item) => item.isCovered), [true, false]);
  assert.ok(!("topLeftX" in spines[0]));
});

test("the shelf prompt keeps out other shelves and guesses", () => {
  const prompt = readings.shelf.prompt({ width: 1000, height: 500 });
  assert.match(prompt, /shelves above and below/);
  assert.match(prompt, /leave the title empty/);
  assert.match(prompt, /1000 pixels wide and 500 pixels high/);
  assert.match(prompt, /A small thing in front, such as a bookmark or a charm, does not count/);
});

test("comic alternatives leave out the answer itself", () => {
  const answer = { found: true, series: "Turma", number: 12, confidence: "medium", isMonicaJovem: true };
  const response = readings.comic.toResponse({ ...answer, alternatives: [12, 72, 0, 17, 21, 22] });
  assert.deepEqual(response.alternatives, [72, 17, 21]);
});

test("every schema is closed and asks for all its fields", () => {
  const check = (schema) => {
    if (schema.type === "object") {
      assert.equal(schema.additionalProperties, false);
      assert.deepEqual(schema.required, Object.keys(schema.properties));
      Object.values(schema.properties).forEach(check);
    }
    if (schema.type === "array") check(schema.items);
  };
  for (const reading of Object.values(readings)) check(reading.schema);
});
