import assert from "node:assert/strict";
import { createServer } from "node:http";
import { test } from "node:test";
import { setTimeout } from "node:timers/promises";

import Anthropic from "@anthropic-ai/sdk";

import { DailyLimiter } from "../src/dailyLimiter.js";
import { PhotoReader } from "../src/photoReader.js";
import { readings } from "../src/readings.js";
import { createApp } from "../src/server.js";
import {
  bookAnswer,
  comicAnswer,
  fakeClient,
  jpeg,
  listen,
  serverSentEvents,
  spineAnswer,
  streamedAnswer,
} from "./support.js";

const TOKEN = "family-token";

async function start(t, client, { limit = 10, appToken = TOKEN } = {}) {
  const lines = [];
  const app = createApp({
    appToken,
    reader: new PhotoReader(client, "claude-opus-5-6"),
    limiter: new DailyLimiter(limit),
    log: (line) => lines.push(line),
  });
  const url = await listen(t, app);
  const identify = (body, token = TOKEN) =>
    fetch(`${url}/v1/identify`, {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: `Bearer ${token}` },
      body: typeof body === "string" ? body : JSON.stringify(body),
    });
  return { url, identify, lines };
}

test("health says whether the server is ready", async (t) => {
  const ready = await start(t, fakeClient(bookAnswer));
  assert.deepEqual(await (await fetch(`${ready.url}/health`)).json(), { ok: true, configured: true });
  const missingKey = await start(t, null);
  assert.deepEqual(await (await fetch(`${missingKey.url}/health`)).json(), { ok: true, configured: false });
});

test("identifies a book", async (t) => {
  const client = fakeClient(bookAnswer);
  const { identify, lines } = await start(t, client);
  const response = await identify({ kind: "book", image: jpeg(900, 1200) });
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), bookAnswer);
  const [request] = client.requests;
  assert.equal(request.model, "claude-opus-5-6");
  assert.equal(request.output_config.effort, "low");
  assert.equal(request.messages[0].content[0].source.media_type, "image/jpeg");
  assert.ok(!lines.join().includes("Um Título"), "what was read must not be logged");
});

test("converts shelf coordinates at the size Claude sees", async (t) => {
  const corners = [[0, 0], [500, 0], [500, 700], [0, 700]];
  const client = fakeClient({ spines: [spineAnswer(corners)] });
  const { identify } = await start(t, client);
  const { spines } = await (await identify({ kind: "shelf", image: jpeg(1000, 1400) })).json();
  assert.deepEqual(spines[0].box, [0, 0, 0.5, 0.5]);
  assert.deepEqual(spines[0].corners, [[0, 0], [0.5, 0], [0.5, 0.5], [0, 0.5]]);
  assert.match(client.requests[0].messages[0].content[1].text, /1000 pixels wide and 1400 pixels high/);
});

test("refuses bad requests before calling Claude", async (t) => {
  const client = fakeClient(bookAnswer);
  const { url, identify } = await start(t, client);
  const image = jpeg(10, 10);
  assert.equal((await identify({ kind: "book", image }, "wrong")).status, 401);
  assert.equal((await identify({ kind: "toString", image })).status, 400);
  assert.equal((await identify({ kind: "book", image: "zzz" })).status, 400);
  assert.equal((await identify("{")).status, 400);
  assert.equal((await identify("null")).status, 400);
  assert.equal((await fetch(`${url}/v1/other`)).status, 404);
  assert.equal(client.requests.length, 0);
});

test("stops at the daily limit", async (t) => {
  const { identify } = await start(t, fakeClient(bookAnswer), { limit: 1 });
  assert.equal((await identify({ kind: "book", image: jpeg(10, 10) })).status, 200);
  assert.equal((await identify({ kind: "book", image: jpeg(20, 20) })).status, 429);
});

test("a photo sent again gets the reading already under way", async (t) => {
  const client = fakeClient(bookAnswer);
  const answer = Promise.withResolvers();
  const { stream } = client.beta.messages;
  client.beta.messages.stream = (request) => {
    const { finalMessage } = stream(request);
    return { finalMessage: () => answer.promise.then(finalMessage) };
  };
  const { url, identify, lines } = await start(t, client, { limit: 1 });
  const body = { kind: "book", image: jpeg(10, 10) };
  const lost = new AbortController();
  const first = fetch(`${url}/v1/identify`, {
    method: "POST",
    headers: { Authorization: `Bearer ${TOKEN}` },
    body: JSON.stringify(body),
    signal: lost.signal,
  });
  while (client.requests.length === 0) await setTimeout(5);
  lost.abort();
  await assert.rejects(first);
  const again = identify(body);
  await setTimeout(50);
  answer.resolve();
  assert.deepEqual(await (await again).json(), bookAnswer);
  assert.deepEqual(await (await identify(body)).json(), bookAnswer);
  assert.equal(client.requests.length, 1);
  assert.ok(lines.some((line) => line.endsWith("client_gone")));
  assert.equal((await identify({ ...body, image: jpeg(20, 20) })).status, 429, "another photo is another reading");
});

test("a photo that failed is read again", async (t) => {
  const client = fakeClient(bookAnswer, { error: new Error("x") });
  const { identify } = await start(t, client);
  const body = { kind: "book", image: jpeg(10, 10) };
  assert.equal((await identify(body)).status, 500);
  assert.equal((await identify(body)).status, 500);
  assert.equal(client.requests.length, 2);
});

test("without a key or a token it answers 503", async (t) => {
  const body = { kind: "book", image: jpeg(10, 10) };
  assert.equal((await (await start(t, null)).identify(body)).status, 503);
  assert.equal((await (await start(t, fakeClient(bookAnswer), { appToken: "" })).identify(body)).status, 503);
});

test("an answer that stopped early is an error, never a guess", async (t) => {
  for (const stopReason of ["max_tokens", "refusal", "schema_enforcement_failed"]) {
    const { identify } = await start(t, fakeClient(bookAnswer, { stopReason }));
    const response = await identify({ kind: "book", image: jpeg(10, 10) });
    assert.equal(response.status, 502);
    assert.deepEqual(await response.json(), { error: `unusable_answer_${stopReason}` });
  }
});

test("unexpected failures do not leak details", async (t) => {
  const { identify } = await start(t, fakeClient(bookAnswer, { error: new Error("secret detail") }));
  const response = await identify({ kind: "book", image: jpeg(10, 10) });
  assert.equal(response.status, 500);
  assert.deepEqual(await response.json(), { error: "internal_error" });
});

/** The real SDK against a local stand-in for the API: checks what actually goes over the wire. */
async function startWithRealClient(t, status, payload) {
  const received = [];
  const isStream = typeof payload === "string";
  const upstream = createServer(async (request, response) => {
    const chunks = [];
    for await (const chunk of request) chunks.push(chunk);
    received.push({ headers: request.headers, body: JSON.parse(Buffer.concat(chunks).toString()) });
    response.writeHead(status, { "Content-Type": isStream ? "text/event-stream" : "application/json" });
    response.end(isStream ? payload : JSON.stringify(payload));
  });
  const baseURL = await listen(t, upstream);
  const client = new Anthropic({ apiKey: "test-key", baseURL, maxRetries: 0 });
  return { received, ...(await start(t, client)) };
}

test("the SDK sends every kind of photo, with the schema, the effort and the fallback", async (t) => {
  const answers = { book: bookAnswer, shelf: { spines: [] }, comic: comicAnswer };
  assert.deepEqual(Object.keys(answers).sort(), Object.keys(readings).sort());
  for (const [kind, answer] of Object.entries(answers)) {
    const { received, identify } = await startWithRealClient(t, 200, streamedAnswer(answer));
    const response = await identify({ kind, image: jpeg(2000, 1500) });
    assert.equal(response.status, 200, kind);
    assert.deepEqual(await response.json(), answer);
    const [{ headers, body }] = received;
    assert.match(headers["anthropic-beta"], /server-side-fallback-2026-07-01/);
    assert.equal(body.stream, true);
    assert.equal(body.max_tokens, readings[kind].maxTokens);
    assert.equal(body.fallbacks, "default");
    assert.equal(body.output_config.format.type, "json_schema");
    assert.ok(!("betas" in body) && !("thinking" in body));
  }
});

test("an answer cut in the middle is an error", async (t) => {
  const whole = streamedAnswer(bookAnswer);
  const failure = { type: "error", error: { type: "overloaded_error", message: "x" } };
  const start = whole.slice(0, whole.indexOf("event: message_delta"));
  for (const payload of [start, start + serverSentEvents([failure])]) {
    const { identify } = await startWithRealClient(t, 200, payload);
    const response = await identify({ kind: "book", image: jpeg(10, 10) });
    assert.ok(response.status >= 500, `${response.status}`);
  }
});

test("API errors become simple codes", async (t) => {
  const cases = [
    [401, "authentication_error", 503, "claude_key_rejected"],
    [429, "rate_limit_error", 429, "claude_rate_limited"],
    [400, "invalid_request_error", 502, "claude_rejected_request"],
    [529, "overloaded_error", 502, "claude_unavailable"],
  ];
  for (const [upstreamStatus, type, status, code] of cases) {
    const payload = { type: "error", error: { type, message: "x" } };
    const { identify } = await startWithRealClient(t, upstreamStatus, payload);
    const response = await identify({ kind: "book", image: jpeg(10, 10) });
    assert.equal(response.status, status);
    assert.deepEqual(await response.json(), { error: code });
  }
});
