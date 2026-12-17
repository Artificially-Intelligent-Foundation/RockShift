// The smallest WebSocket server the voice stream needs (RFC 6455): accept an upgrade, read masked client
// frames (text, binary, close, ping, fragmented messages), write unmasked text frames. The service has no
// other WebSocket use, so this avoids a dependency.
import { createHash } from "node:crypto";

const GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
const MAX = 4 * 1024 * 1024;

/** Completes the handshake on `socket` and returns { send(text), close(), on(event, fn) } (message, close). */
export function acceptWebSocket(req, socket) {
  const key = req.headers["sec-websocket-key"];
  if (!key) { socket.end("HTTP/1.1 400 Bad Request\r\n\r\n"); return null; }
  const accept = createHash("sha1").update(key + GUID).digest("base64");
  socket.write(`HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: ${accept}\r\n\r\n`);
  socket.setNoDelay(true);
  const handlers = { message: () => {}, close: () => {} };
  let buf = Buffer.alloc(0), parts = [], partOp = 0, closed = false;

  const frame = (op, payload) => {
    const n = payload.length;
    const head = n < 126 ? Buffer.from([0x80 | op, n]) : n < 65536 ? Buffer.from([0x80 | op, 126, n >> 8, n & 255])
      : Buffer.concat([Buffer.from([0x80 | op, 127]), (() => { const b = Buffer.alloc(8); b.writeBigUInt64BE(BigInt(n)); return b; })()]);
    if (!socket.destroyed) socket.write(Buffer.concat([head, payload]));
  };
  const finish = () => { if (closed) return; closed = true; handlers.close(); };

  socket.on("data", (chunk) => {
    buf = Buffer.concat([buf, chunk]);
    while (buf.length >= 2) {
      const fin = buf[0] & 0x80, op = buf[0] & 0x0f, masked = buf[1] & 0x80;
      let len = buf[1] & 0x7f, off = 2;
      if (len === 126) { if (buf.length < 4) return; len = buf.readUInt16BE(2); off = 4; }
      else if (len === 127) { if (buf.length < 10) return; len = Number(buf.readBigUInt64BE(2)); off = 10; }
      if (len > MAX) { socket.destroy(); finish(); return; }
      const need = off + (masked ? 4 : 0) + len;
      if (buf.length < need) return;
      const payload = Buffer.from(buf.subarray(need - len, need));
      if (masked) { const m = buf.subarray(off, off + 4); for (let i = 0; i < len; i++) payload[i] ^= m[i & 3]; }
      buf = buf.subarray(need);
      if (op === 8) { frame(8, Buffer.alloc(0)); socket.end(); finish(); return; }
      if (op === 9) { frame(10, payload); continue; }
      if (op === 10) continue;
      if (op !== 0) partOp = op;
      parts.push(payload);
      if (!fin) continue;
      const data = Buffer.concat(parts);
      parts = [];
      handlers.message(partOp === 1 ? data.toString("utf8") : data);
    }
  });
  socket.on("close", finish);
  socket.on("error", finish);

  return {
    send: (text) => frame(1, Buffer.from(text, "utf8")),
    close: () => { frame(8, Buffer.alloc(0)); socket.end(); finish(); },
    on: (event, fn) => { handlers[event] = fn; },
  };
}
