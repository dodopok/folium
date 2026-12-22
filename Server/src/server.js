import { createServer } from "node:http";

import { requireAppToken } from "./auth.js";
import { HttpError } from "./httpError.js";
import { RecentReadings } from "./recentReadings.js";

/** A photo at the largest size Claude can see is well below this. */
const MAX_BODY_BYTES = 12 * 1024 * 1024;

/**
 * @param {{
 *   appToken: string,
 *   reader: import("./photoReader.js").PhotoReader,
 *   limiter: import("./dailyLimiter.js").DailyLimiter,
 *   recent?: RecentReadings,
 *   log?: (line: string) => void,
 * }} dependencies
 */
export function createApp({ appToken, reader, limiter, recent = new RecentReadings(), log = console.log }) {
  const routes = {
    "GET /health": async () => ({ ok: true, configured: Boolean(appToken) && reader.isConfigured }),
    "POST /v1/identify": async (request) => {
      requireAppToken(request.headers.authorization, appToken);
      const { kind, image } = await readJSON(request);
      return recent.get(kind, image, async () => {
        limiter.consume();
        return reader.read(kind, image);
      });
    },
  };

  return createServer(async (request, response) => {
    const startedAt = performance.now();
    const path = new URL(request.url ?? "/", "http://localhost").pathname;
    const route = `${request.method} ${path}`;
    let status = 200;
    let body;
    let note = "";
    try {
      if (!Object.hasOwn(routes, route)) throw new HttpError(404, "not_found");
      body = await routes[route](request);
    } catch (error) {
      const known = error instanceof HttpError;
      status = known ? error.status : 500;
      body = { error: known ? error.code : "internal_error" };
      note = known ? ` ${error.code}` : ` ${error.name}`;
    }
    // The reading is done, but nobody is there to receive it. The phone may still come back for it.
    if (response.destroyed) note += " client_gone";
    // Neither the photo nor what was read from it goes to the log.
    if (path !== "/health") log(`${route} ${status} ${Math.round(performance.now() - startedAt)}ms${note}`);
    send(response, status, body);
  });
}

async function readJSON(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) throw new HttpError(413, "photo_too_large");
    chunks.push(chunk);
  }
  try {
    const body = JSON.parse(Buffer.concat(chunks).toString("utf8"));
    if (body && typeof body === "object") return body;
  } catch {
    // Falls through to the same answer as a body that is not an object.
  }
  throw new HttpError(400, "invalid_json");
}

function send(response, status, body) {
  const payload = JSON.stringify(body);
  response.writeHead(status, {
    "Content-Type": "application/json; charset=utf-8",
    "Content-Length": Buffer.byteLength(payload),
    "Cache-Control": "no-store",
    // An upload cut in the middle must not be read as the next request.
    ...(status === 413 ? { Connection: "close" } : {}),
  });
  response.end(payload);
}
