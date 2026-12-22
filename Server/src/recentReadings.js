import { createHash } from "node:crypto";

/**
 * Remembers each reading for a few minutes. A phone that loses the connection sends the same photo again and gets
 * the reading that was already under way, instead of paying for another one. The photo itself is not kept.
 */
export class RecentReadings {
  #lifetime;
  #readings = new Map();

  /** @param {number} lifetime milliseconds to keep an answer that is ready */
  constructor(lifetime = 10 * 60 * 1000) {
    this.#lifetime = lifetime;
  }

  /**
   * @param {unknown} kind
   * @param {unknown} image
   * @param {() => Promise<object>} read runs only when this photo is not known
   * @returns {Promise<object>}
   */
  get(kind, image, read) {
    const key = createHash("sha256").update(JSON.stringify([kind, image])).digest("hex");
    const known = this.#readings.get(key);
    if (known) return known;
    const reading = read();
    this.#readings.set(key, reading);
    const forget = () => this.#readings.delete(key);
    // A failure is forgotten at once, so the next attempt starts over.
    reading.then(() => setTimeout(forget, this.#lifetime).unref(), forget);
    return reading;
  }
}
