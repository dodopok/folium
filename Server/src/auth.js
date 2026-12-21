import { createHash, timingSafeEqual } from "node:crypto";

import { HttpError } from "./httpError.js";

/**
 * Only the family's app knows the token.
 *
 * @param {string | undefined} header value of the Authorization header
 * @param {string} expectedToken
 */
export function requireAppToken(header, expectedToken) {
  if (!expectedToken) throw new HttpError(503, "server_not_configured");
  const token = /^Bearer (.+)$/.exec(header ?? "")?.[1] ?? "";
  if (!timingSafeEqual(digest(token), digest(expectedToken))) throw new HttpError(401, "invalid_token");
}

/** Hashing gives both sides the same length, which a constant-time comparison needs. */
function digest(text) {
  return createHash("sha256").update(text).digest();
}
