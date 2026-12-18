import { test } from "node:test";
import assert from "node:assert/strict";
import { smoothLines, turnDeg } from "../src/smooth.js";

// The rear wheel Claude Code drew on the MacBook Air on 2026-12-18: 24 points, radius 70, closed.
const WHEEL = [[510,420],[508,438],[501,455],[489,469],[475,481],[458,488],[440,490],[422,488],[405,481],[391,469],[379,455],[372,438],[370,420],[372,402],[379,385],[391,371],[405,359],[422,352],[440,350],[458,352],[475,359],[489,371],[501,385],[508,402],[510,420]];
const radius = (p) => Math.hypot(p[0] - 440, p[1] - 420);
const maxTurn = (l) => Math.max(...l.slice(1, -1).map((p, i) => turnDeg(l[i], p, l[i + 2])));

test("a 24-point wheel becomes a round circle: short steps, gentle turns, on its radius", () => {
  const [out] = smoothLines([WHEEL]);
  assert.ok(out.length > 100, `${out.length} points`);
  for (let i = 1; i < out.length; i++) assert.ok(Math.hypot(out[i][0] - out[i - 1][0], out[i][1] - out[i - 1][1]) <= 3.1);
  assert.ok(maxTurn(out) < 6, `largest turn ${maxTurn(out)}°`); // the polygon turns 15° at each vertex
  // The closing point turns gently too (closed: the seam is no corner).
  assert.ok(turnDeg(out.at(-2), out[0], out[1]) < 6);
  for (const p of out) assert.ok(Math.abs(radius(p) - 70) < 1.5, `point ${p} off the radius`);
});

test("every given point is kept, in order", () => {
  const [out] = smoothLines([WHEEL]);
  let k = 0;
  for (const p of out) if (k < WHEEL.length && p[0] === WHEEL[k][0] && p[1] === WHEEL[k][1]) k++;
  assert.equal(k, WHEEL.length);
});

test("corners and straight lines stay as drawn", () => {
  const beak = [[0, 0], [100, 0], [0, 20], [0, 0]];
  const frame = [[10, 10], [20, 30], [40, 30]];
  const bar = [[0, 0], [300, 0]];
  assert.deepEqual(smoothLines([beak, frame, bar]), [beak, frame, bar]);
});

test("a gentle bend between two corners is rounded, the corners are not", () => {
  // A neck: sharp start, three gentle bends, sharp end.
  const neck = [[0, 0], [40, 10], [70, 30], [90, 60], [100, 100]];
  const [out] = smoothLines([neck]);
  assert.ok(out.length > neck.length);
  assert.deepEqual([out[0], out.at(-1)], [neck[0], neck.at(-1)]);
  assert.ok(maxTurn(out) < 5);
});

test("a huge figure is sampled more coarsely instead of growing without bound", () => {
  const big = Array.from({ length: 2000 }, (_, i) => [5000 * Math.cos(i / 100), 5000 * Math.sin(i / 100)]);
  const out = smoothLines([big]);
  assert.ok(out[0].length <= 20000, `${out[0].length} points`);
});

test("short or repeated-point lines pass unchanged", () => {
  assert.deepEqual(smoothLines([[[1, 1], [1, 1]], [[0, 0], [5, 5]]]), [[[1, 1], [1, 1]], [[0, 0], [5, 5]]]);
});
