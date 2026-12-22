import Anthropic from "@anthropic-ai/sdk";

import { HttpError } from "./httpError.js";
import { parseJPEG, visibleSize } from "./image.js";
import { readings } from "./readings.js";

/** Reads one photo with Claude. */
export class PhotoReader {
  #client;
  #model;

  /**
   * @param {{ beta: { messages: { stream: Function } } } | null} client `null` while there is no key
   * @param {string} model
   */
  constructor(client, model) {
    this.#client = client;
    this.#model = model;
  }

  get isConfigured() {
    return this.#client !== null;
  }

  /**
   * @param {unknown} kind "book", "shelf" or "comic"
   * @param {unknown} image JPEG in base 64
   * @returns {Promise<object>} what the app expects for that kind
   */
  async read(kind, image) {
    if (typeof kind !== "string" || !Object.hasOwn(readings, kind)) throw new HttpError(400, "invalid_kind");
    const { data, width, height } = parseJPEG(image);
    if (!this.#client) throw new HttpError(503, "server_not_configured");
    const reading = readings[kind];
    const size = visibleSize(width, height);
    const message = await this.#ask(reading, data, size);
    return reading.toResponse(parseAnswer(message), size);
  }

  async #ask(reading, data, size) {
    try {
      // Streamed because the SDK refuses to wait for an answer as long as a whole shelf in a single response.
      const stream = this.#client.beta.messages.stream({
        model: this.#model,
        max_tokens: reading.maxTokens,
        output_config: {
          effort: reading.effort,
          format: { type: "json_schema", schema: reading.schema },
        },
        // If a photo is declined by mistake, the API answers with another model in the same call.
        betas: ["server-side-fallback-2026-07-01"],
        fallbacks: "default",
        messages: [
          {
            role: "user",
            content: [
              { type: "image", source: { type: "base64", media_type: "image/jpeg", data } },
              { type: "text", text: reading.prompt(size) },
            ],
          },
        ],
      });
      return await stream.finalMessage();
    } catch (error) {
      throw translate(error);
    }
  }
}

function parseAnswer(message) {
  if (message.stop_reason !== "end_turn") throw new HttpError(502, `unusable_answer_${message.stop_reason}`);
  const text = message.content.findLast((block) => block.type === "text")?.text;
  try {
    return JSON.parse(text);
  } catch {
    throw new HttpError(502, "unusable_answer");
  }
}

/** The app only needs to know whether to try again. The cause stays in the log, without the photo or the key. */
function translate(error) {
  if (error instanceof Anthropic.AuthenticationError || error instanceof Anthropic.PermissionDeniedError) {
    return new HttpError(503, "claude_key_rejected");
  }
  if (error instanceof Anthropic.RateLimitError) return new HttpError(429, "claude_rate_limited");
  if (error instanceof Anthropic.BadRequestError) return new HttpError(502, "claude_rejected_request");
  if (error instanceof Anthropic.APIError) return new HttpError(502, "claude_unavailable");
  return error;
}
