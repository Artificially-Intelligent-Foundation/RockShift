// Fits concept G "Split Ring" to the founder's raster reference and writes ring-data.js.
// Usage: node design/src/fit-ring.js [reference.png]   (default design/reference/g-split-ring.png)
// Measures in reference pixels around the ring centre, with the reference's ~2% vertical stretch
// removed so the ring is a circle. Needs playwright-core and Google Chrome, like render.js.
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const SRC = process.argv[2] || join(ROOT, 'reference', 'g-split-ring.png');
const PW = process.env.PLAYWRIGHT_CORE
  || '/Volumes/MarsWork/Workspaces/Mars_agent/Mars_CRM/web/node_modules/playwright-core/index.js';
const CHROME = process.env.CHROME_PATH || '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

const pw = await import(PW);
const browser = await (pw.chromium ?? pw.default.chromium).launch({ executablePath: CHROME, headless: true });
const page = await browser.newPage();
const { w, h, data } = await page.evaluate(async (b64) => {
  const img = new Image(); img.src = `data:image/png;base64,${b64}`; await img.decode();
  const c = document.createElement('canvas'); c.width = img.width; c.height = img.height;
  const g = c.getContext('2d'); g.drawImage(img, 0, 0);
  return { w: img.width, h: img.height, data: Array.from(g.getImageData(0, 0, img.width, img.height).data) };
}, readFileSync(SRC).toString('base64'));
await browser.close();

const px = (x, y) => { const i = (Math.round(y) * w + Math.round(x)) * 4; return [data[i], data[i + 1], data[i + 2]]; };
const lit = (p, t = 110) => Math.max(...p) > t;
// 1. Tile and ring boxes; the tile's aspect gives the vertical stretch k.
let box = [w, h, 0, 0];
for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (Math.max(...px(x, y)) > 9) {
  box = [Math.min(box[0], x), Math.min(box[1], y), Math.max(box[2], x), Math.max(box[3], y)]; }
const tileW = box[2] - box[0], k = tileW / (box[3] - box[1]), mx = (box[0] + box[2]) / 2, my = (box[1] + box[3]) / 2;
let rb = [w, h, 0, 0];
for (let y = box[1]; y < box[3]; y++) for (let x = box[0]; x < box[2]; x++)
  if (Math.hypot(x - mx, y - my) < 430 && lit(px(x, y))) rb = [Math.min(rb[0], x), Math.min(rb[1], y), Math.max(rb[2], x), Math.max(rb[3], y)];
const cx = (rb[0] + rb[2]) / 2, cy = (rb[1] + rb[3]) / 2, R = (rb[2] - rb[0]) / 2;
const at = (r, deg) => { const t = (deg * Math.PI) / 180; return px(cx + r * Math.cos(t), cy + (r * Math.sin(t)) / k); };
const innerAt = (a) => { for (let r = 200; r < R + 20; r += 0.25) if (lit(at(r, a))) return r; return null; };

// 2. Cuts: gap centre and width at radii across the ring, both cuts folded onto the first.
const gaps = [];
for (let r = 305; r <= R - 10; r += 5) for (const c of [36, 216]) {
  const dark = []; for (let a = c - 6; a <= c + 6; a += 0.05) if (!lit(at(r, a))) dark.push(a);
  if (dark.length) gaps.push({ r, mid: (dark[0] + dark.at(-1)) / 2 - (c - 36), chord: ((dark.at(-1) - dark[0]) * Math.PI * r) / 180 });
}
const pt = (r, a) => [r * Math.cos((a * Math.PI) / 180), r * Math.sin((a * Math.PI) / 180)];
const inner = gaps.filter((g) => g.r <= 320), outer = gaps.filter((g) => g.r >= R - 30);
const mean = (xs) => xs.reduce((s, x) => s + x, 0) / xs.length;
const gapLine = [pt(mean(inner.map((g) => g.r)), mean(inner.map((g) => g.mid))), pt(mean(outer.map((g) => g.r)), mean(outer.map((g) => g.mid)))];
const gapWidth = mean(gaps.map((g) => g.chord));
// Inner radius where the thin end meets the cut: the thin end just before each cut, plus a little.
const gapEdge = mean([31, 32, 33, 34, 211, 212, 213, 214].map(innerAt)) + 3;

// 3. Inner contour, folded over the two half rings, 1 deg steps; the cuts carry the thin end on.
const raw = [];
for (let a = 0; a < 180; a += 0.5) {
  const v = [innerAt(a), innerAt(a + 180)].map((r) => Math.min(r ?? gapEdge, gapEdge));
  raw.push(mean(v));
}
const half = [];
for (let i = 0; i < 360; i += 2) half.push((raw[(i + 359) % 360] + 2 * raw[i] + raw[(i + 1) % 360]) / 4);

// 4. Conic colours in three radial bands (inner edge, middle, outer edge), folded, 2 deg steps.
const hex = (p) => `#${p.map((c) => Math.round(c).toString(16).padStart(2, '0')).join('')}`;
const colours = [];
for (let a = 0; a < 180; a += 2) {
  const band = (a2) => { const i = innerAt(a2) ?? gapEdge; return [at(i + 12, a2), at((i + R) / 2, a2), at(R - 12, a2)]; };
  const p = band(a), q = band(a + 180);
  colours.push(p.map((c, j) => hex(c.map((v, n) => (v + q[j][n]) / 2))).join(' '));
}

// 5. Pointer: polar contour around its centroid, smoothed, 3 deg steps.
let sx = 0, sy = 0, n = 0;
for (let y = -220; y < 220; y++) for (let x = -220; x < 220; x++)
  if (Math.hypot(x, y) < 215 && lit(px(cx + x, cy + y / k), 128)) { sx += x; sy += y; n++; }
const pc = [sx / n, sy / n], pr = [];
for (let a = 0; a < 360; a += 1) {
  const t = (a * Math.PI) / 180; let last = 0;
  for (let r = 0; r < 215; r += 0.25) if (lit(px(cx + pc[0] + r * Math.cos(t), cy + (pc[1] + r * Math.sin(t)) / k), 128)) last = r;
  pr.push(last);
}
const ptr = [];
for (let a = 0; a < 360; a += 3) ptr.push((pr[(a + 359) % 360] + pr[a] + pr[(a + 1) % 360]) / 3);

const r1 = (x) => Math.round(x * 10) / 10;
const out = `// Generated by design/src/fit-ring.js from design/reference/g-split-ring.png; do not edit by hand.
// Units are reference pixels around the ring centre, y down, angles clockwise from +x.
export const TILE_W = ${r1(tileW)};
export const R = ${r1(R)};
export const GAP = { line: ${JSON.stringify(gapLine.map((p) => p.map(r1)))}, width: ${r1(gapWidth)} };
/** Inner edge radius every 1 deg over 0..179; the ring repeats it at +180. */
export const INNER = [${half.map(r1).join(',')}];
/** Inner-edge, middle and outer-edge colour every 2 deg over 0..178; repeats at +180. */
export const COLOURS = ${JSON.stringify(colours)};
/** Pointer: centroid and contour radius every 3 deg. */
export const POINTER = { at: ${JSON.stringify(pc.map(r1))}, r: [${ptr.map(r1).join(',')}] };
`;
writeFileSync(join(ROOT, 'src', 'ring-data.js'), out);
console.log({ tileW, k, cx, cy, R, gapLine, gapWidth, gapEdge, pc, area: n });
