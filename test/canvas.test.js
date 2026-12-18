import { test } from "node:test";
import assert from "node:assert/strict";
import { findCanvas, fitLines, bbox, canvasOf, canvasNote } from "../src/canvas.js";
import { encodePng } from "../src/executor/native/png.js";
import { drawNote } from "../src/agent/tools.js";

// A dark window (Paint in dark theme) with a white page at (200, 120) 1000x560, a pointer and a
// stroke on the page.
function paint({ W = 1400, H = 800, page = { x: 200, y: 120, w: 1000, h: 560 } } = {}) {
  const data = Buffer.alloc(W * H * 4);
  for (let y = 0; y < H; y++) for (let x = 0; x < W; x++) {
    const i = (y * W + x) * 4;
    const on = x >= page.x && x < page.x + page.w && y >= page.y && y < page.y + page.h;
    const v = on ? 255 : 32;
    data[i] = data[i + 1] = data[i + 2] = v; data[i + 3] = 255;
  }
  const dot = (x0, y0, w, h) => { for (let y = y0; y < y0 + h; y++) for (let x = x0; x < x0 + w; x++) data.fill(0, (y * W + x) * 4, (y * W + x) * 4 + 3); };
  dot(640, 400, 18, 28); // the pointer
  for (let x = 300; x < 900; x++) dot(x, 300 + Math.round(40 * Math.sin(x / 40)), 1, 3); // a stroke
  return { width: W, height: H, data };
}

test("findCanvas reads the white page off a dark window, pointer and strokes included", () => {
  const r = findCanvas(paint());
  assert.ok(r, "a canvas");
  assert.ok(Math.abs(r.x - 200) <= 12 && Math.abs(r.y - 120) <= 12, `origin ${r.x},${r.y}`);
  assert.ok(Math.abs(r.width - 1000) <= 20 && Math.abs(r.height - 560) <= 20, `size ${r.width}x${r.height}`);
});

test("findCanvas finds nothing on a busy frame", () => {
  const W = 300, H = 200, data = Buffer.alloc(W * H * 4);
  for (let i = 0; i < W * H; i++) { data[i * 4] = (i * 37) & 255; data[i * 4 + 1] = (i * 91) & 255; data[i * 4 + 2] = (i * 13) & 255; data[i * 4 + 3] = 255; }
  assert.equal(findCanvas({ width: W, height: H, data }), null);
});

const rect = { x: 200, y: 120, width: 1000, height: 560 };

test("fitLines leaves a figure inside the canvas alone", () => {
  const lines = [[[300, 200], [500, 400]], [[600, 300], [900, 600]]];
  const f = fitLines(lines, rect);
  assert.equal(f.lines, lines);
  assert.equal(f.note, null);
});

test("fitLines centres a figure past the bottom edge without scaling it (run dc43a116)", () => {
  const lines = [[[826, 404], [1637 - 500, 1112 - 400]], [[900, 500], [1137, 712 + 30]]];
  const f = fitLines(lines, rect);
  const b = bbox(f.lines), w = bbox(lines);
  assert.ok(b.y1 <= rect.y + rect.height && b.y0 >= rect.y, "inside vertically");
  assert.ok(Math.abs((b.x1 - b.x0) - (w.x1 - w.x0)) < 1e-6, "same size");
  assert.ok(Math.abs((b.x0 + b.x1) / 2 - 700) < 1 && Math.abs((b.y0 + b.y1) / 2 - 400) < 1, "centred");
  assert.match(f.note, /centred/);
  assert.doesNotMatch(f.note, /scaled/);
});

test("fitLines scales a figure larger than the canvas down and keeps its shape", () => {
  const lines = [[[300, 100], [1300, 100], [1300, 900]]];
  const f = fitLines(lines, rect);
  const b = bbox(f.lines);
  assert.ok(b.x0 >= rect.x && b.x1 <= rect.x + rect.width && b.y0 >= rect.y && b.y1 <= rect.y + rect.height);
  assert.ok(Math.abs((b.x1 - b.x0) / (b.y1 - b.y0) - 1000 / 800) < 1e-6, "aspect kept");
  assert.match(f.note, /scaled to \d+%/);
});

test("fitLines leaves a figure whose centre is off the canvas alone (the canvas read wrong)", () => {
  const lines = [[[1250, 700], [1350, 790]]];
  assert.equal(fitLines(lines, rect).note, null);
  assert.equal(fitLines(lines, null).lines, lines);
});

test("canvasOf takes one frame at the last width and skips a frame of another size", async () => {
  const img = paint();
  const png = encodePng(img);
  const asked = [];
  const x = { lastSize: () => ({ width: 1400, height: 800 }), frame: async (app, o) => { asked.push(o); return png; } };
  const r = await canvasOf(x, "mspaint");
  assert.deepEqual(asked, [{ maxWidth: 1400 }]);
  assert.ok(r && Math.abs(r.width - 1000) <= 20);
  assert.equal(await canvasOf({ ...x, lastSize: () => ({ width: 1000, height: 800 }) }, "mspaint"), null);
  assert.equal(await canvasOf({ lastSize: () => null }, "mspaint"), null);
});

test("canvasNote states the canvas in the pixels of the screenshot the planner sees", () => {
  const note = canvasNote(encodePng(paint()), 2);
  assert.match(note, /x 10\d-6\d\d, y 6\d-\d{3}/);
  assert.equal(canvasNote(Buffer.from("not a png")), "");
});

test("drawNote names Paint on Windows and Notes on a Mac, with the same composition rules", () => {
  const win = drawNote(true, "win32"), mac = drawNote(true, "darwin");
  assert.match(win, /Paint/);
  assert.doesNotMatch(win, /Notes/);
  assert.match(mac, /Notes/);
  for (const t of [win, mac]) assert.match(t, /centred in the canvas/);
});
