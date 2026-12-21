import { once } from "node:events";

/** The smallest JPEG header that carries a size. */
export function jpeg(width, height) {
  const bytes = Buffer.from([
    0xff, 0xd8, 0xff, 0xe0, 0x00, 0x04, 0x00, 0x00, 0xff, 0xc0, 0x00, 0x0b, 0x08, 0, 0, 0, 0, 0x01, 0x01, 0x11, 0x00,
    0xff, 0xd9,
  ]);
  bytes.writeUInt16BE(height, 13);
  bytes.writeUInt16BE(width, 15);
  return bytes.toString("base64");
}

/** Stands in for the SDK client: records the request and gives back a prepared answer. */
export function fakeClient(answer, { stopReason = "end_turn", error } = {}) {
  const requests = [];
  return {
    requests,
    beta: {
      messages: {
        async create(request) {
          requests.push(request);
          if (error) throw error;
          return { stop_reason: stopReason, content: [{ type: "text", text: JSON.stringify(answer) }] };
        },
      },
    },
  };
}

/** Starts a server on a free port for the length of one test. */
export async function listen(t, server) {
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => server.close());
  return `http://127.0.0.1:${server.address().port}`;
}

export const bookAnswer = {
  found: true,
  title: "Um Título",
  subtitle: "",
  author: "Uma Autora",
  publisher: "",
  year: "1998",
  isbn: "",
  confidence: "high",
};
