import Anthropic from "@anthropic-ai/sdk";

import { readConfig } from "./config.js";
import { DailyLimiter } from "./dailyLimiter.js";
import { PhotoReader } from "./photoReader.js";
import { createApp } from "./server.js";

const config = readConfig(process.env);
const client = config.apiKey ? new Anthropic({ apiKey: config.apiKey, maxRetries: 2 }) : null;
const server = createApp({
  appToken: config.appToken,
  reader: new PhotoReader(client, config.model),
  limiter: new DailyLimiter(config.dailyLimit),
});

server.listen(config.port, () => console.log(`Listening on ${config.port}`));

process.on("SIGTERM", () => server.close(() => process.exit(0)));
