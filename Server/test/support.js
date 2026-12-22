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
        stream(request) {
          requests.push(request);
          return {
            async finalMessage() {
              if (error) throw error;
              return { stop_reason: stopReason, content: [{ type: "text", text: JSON.stringify(answer) }] };
            },
          };
        },
      },
    },
  };
}

/** The events the API streams for an answer with some thinking and then one text. */
export function streamedAnswer(answer) {
  const text = JSON.stringify(answer);
  const half = Math.floor(text.length / 2);
  const events = [
    {
      type: "message_start",
      message: {
        id: "msg_test",
        type: "message",
        role: "assistant",
        model: "claude-opus-5-6",
        content: [],
        stop_reason: null,
        stop_sequence: null,
        usage: { input_tokens: 1, output_tokens: 1 },
      },
    },
    { type: "content_block_start", index: 0, content_block: { type: "thinking", thinking: "", signature: "" } },
    { type: "content_block_delta", index: 0, delta: { type: "signature_delta", signature: "x" } },
    { type: "content_block_stop", index: 0 },
    { type: "content_block_start", index: 1, content_block: { type: "text", text: "" } },
    { type: "content_block_delta", index: 1, delta: { type: "text_delta", text: text.slice(0, half) } },
    { type: "content_block_delta", index: 1, delta: { type: "text_delta", text: text.slice(half) } },
    { type: "content_block_stop", index: 1 },
    { type: "message_delta", delta: { stop_reason: "end_turn", stop_sequence: null }, usage: { output_tokens: 9 } },
    { type: "message_stop" },
  ];
  return serverSentEvents(events);
}

export function serverSentEvents(events) {
  return events.map((event) => `event: ${event.type}\ndata: ${JSON.stringify(event)}\n\n`).join("");
}

/** Starts a server on a free port for the length of one test. */
export async function listen(t, server) {
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  t.after(() => server.close());
  return `http://127.0.0.1:${server.address().port}`;
}

/** A spine as Claude describes it. `corners` goes clockwise from the top left, in pixels. */
export function spineAnswer(corners, fields = {}) {
  const [topLeft, topRight, bottomRight, bottomLeft] = corners;
  return {
    topLeftX: topLeft[0],
    topLeftY: topLeft[1],
    topRightX: topRight[0],
    topRightY: topRight[1],
    bottomRightX: bottomRight[0],
    bottomRightY: bottomRight[1],
    bottomLeftX: bottomLeft[0],
    bottomLeftY: bottomLeft[1],
    title: "A",
    author: "",
    publisher: "",
    isLyingFlat: false,
    readsUpwards: true,
    isLegible: true,
    isCovered: false,
    ...fields,
  };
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

export const comicAnswer = {
  found: true,
  series: "Uma Revista",
  number: 12,
  alternatives: [72],
  confidence: "medium",
  isMonicaJovem: false,
};
