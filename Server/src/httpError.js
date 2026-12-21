/** An error whose status and message can be sent to the app. */
export class HttpError extends Error {
  /**
   * @param {number} status
   * @param {string} code short, stable and safe to log
   */
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}
