/**
 * Settings read from the environment. The key itself stays with the SDK client: nothing else can see it.
 *
 * @param {Record<string, string | undefined>} env
 */
export function readConfig(env) {
  return {
    port: positiveInteger(env.PORT, 8080),
    appToken: env.APP_TOKEN?.trim() ?? "",
    apiKey: env.ANTHROPIC_API_KEY?.trim() ?? "",
    model: env.CLAUDE_MODEL?.trim() || "claude-opus-5-6",
    dailyLimit: positiveInteger(env.DAILY_LIMIT, 600),
  };
}

function positiveInteger(text, fallback) {
  const value = Number(text);
  return Number.isInteger(value) && value > 0 ? value : fallback;
}
