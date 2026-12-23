// Decodes a loopback capture (pcap, as tcpdump -i lo0 -w writes it) of a WebSocket server on port 8765
// into its JSON messages to the client, each with the capture time of its first byte: [{wall, ...msg}].
// Server frames are unmasked; permessage-deflate is inflated with one context per connection, so a
// connection whose start was not captured cannot be read and is skipped.
import { constants, createInflateRaw } from "node:zlib";

export async function messages(buf, port = 8765) {
  const found = [];
  const le = buf.readUInt32LE(0) === 0xa1b2c3d4;
  const u32 = (o) => (le ? buf.readUInt32LE(o) : buf.readUInt32BE(o));
  const link = u32(20);
  const streams = new Map(); // dst port -> [{seq, ts, data}]
  for (let o = 24; o + 16 <= buf.length;) {
    const ts = u32(o) + u32(o + 4) / 1e6, incl = u32(o + 8);
    const pkt = buf.subarray(o + 16, o + 16 + incl);
    o += 16 + incl;
    const ip = link === 0 ? pkt.subarray(4) : pkt; // NULL loopback header
    if ((ip[0] >> 4) !== 4 || ip[9] !== 6) continue;
    const ihl = (ip[0] & 15) * 4, tcp = ip.subarray(ihl);
    const sport = tcp.readUInt16BE(0), dport = tcp.readUInt16BE(2), seq = tcp.readUInt32BE(4);
    const data = tcp.subarray((tcp[12] >> 4) * 4, ip.readUInt16BE(2) - ihl);
    if (sport !== port || !data.length) continue;
    if (!streams.has(dport)) streams.set(dport, []);
    streams.get(dport).push({ seq, ts, data: Buffer.from(data) });
  }
  for (const segs of streams.values()) {
    segs.sort((a, b) => a.seq - b.seq || a.ts - b.ts);
    // Reassemble, dropping retransmitted bytes; remember the time each byte offset arrived.
    const parts = [], times = [];
    let next = segs[0].seq, off = 0;
    for (const s of segs) {
      const skip = next - s.seq;
      if (skip >= s.data.length) continue;
      const d = s.data.subarray(Math.max(0, skip));
      parts.push(d); times.push([off, s.ts]); off += d.length; next = s.seq + s.data.length;
    }
    const all = Buffer.concat(parts);
    const timeAt = (p) => { let t = times[0][1]; for (const [o, ts] of times) { if (o > p) break; t = ts; } return t; };
    // An HTTP upgrade response comes first.
    let p = all.subarray(0, 4).toString() === "HTTP" ? all.indexOf("\r\n\r\n") + 4 : 0;
    let msg = [], first = 0, deflated = false;
    // permessage-deflate keeps one compression context for the whole connection.
    const inf = createInflateRaw();
    const inflate = (b) => new Promise((res, rej) => { const out = []; const on = (d) => out.push(d); inf.on("data", on); inf.once("error", rej); inf.write(b); inf.flush(constants.Z_SYNC_FLUSH, () => { inf.off("data", on); inf.off("error", rej); res(Buffer.concat(out)); }); });
    while (p + 2 <= all.length) {
      const b0 = all[p], b1 = all[p + 1];
      let len = b1 & 127, h = 2;
      if (len === 126) { len = all.readUInt16BE(p + 2); h = 4; } else if (len === 127) { len = Number(all.readBigUInt64BE(p + 2)); h = 10; }
      if (b1 & 128) h += 4; // masked (not expected from a server)
      if (p + h + len > all.length) break;
      const op = b0 & 15, fin = b0 & 128;
      if (op === 1 || op === 2) { msg = []; first = p; deflated = !!(b0 & 64); }
      if (op <= 2) msg.push(all.subarray(p + h, p + h + len));
      if (op <= 2 && fin) {
        let body = Buffer.concat(msg);
        if (deflated) { try { body = await inflate(Buffer.concat([body, Buffer.from([0, 0, 255, 255])])); } catch (e) { break; } }
        const s = body.toString("utf8");
        if (s.startsWith("{")) {
          try {
            const m = JSON.parse(s);
            found.push({ wall: +timeAt(first).toFixed(3), ...m });
          } catch {}
        }
      }
      p += h + len;
    }
  }
  return found.sort((a, b) => a.wall - b.wall);
}
