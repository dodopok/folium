import { HttpError } from "./httpError.js";

/** Caps the readings of each day, so a mistake can never turn into a large bill. */
export class DailyLimiter {
  #limit;
  #now;
  #day = "";
  #count = 0;

  /**
   * @param {number} limit
   * @param {() => Date} now
   */
  constructor(limit, now = () => new Date()) {
    this.#limit = limit;
    this.#now = now;
  }

  /** Counts one reading, or throws when the day is over the limit. */
  consume() {
    const day = this.#now().toISOString().slice(0, 10);
    if (day !== this.#day) {
      this.#day = day;
      this.#count = 0;
    }
    if (this.#count >= this.#limit) throw new HttpError(429, "daily_limit_reached");
    this.#count += 1;
  }
}
