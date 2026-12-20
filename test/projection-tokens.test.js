import { test } from "node:test";
import assert from "node:assert/strict";
import { tokens, prune, tag, limitsFor, projectedTokens } from "../src/agent/projection.js";

test("tokens: English text stays at 3.5 characters per token", () => {
  assert.equal(tokens("a".repeat(350)), 100);
});

test("tokens: CJK, kana and Hangul count one token per character", () => {
  assert.equal(tokens("中".repeat(1000)), 1000);
  assert.equal(tokens("かな".repeat(50)), 100);
  assert.equal(tokens("한글".repeat(50)), 100);
  assert.equal(tokens("按钮 Button"), Math.ceil(7 / 3.5 + 2));
});

// A Chinese web page's app state, about 3,000 characters: under the old 3.5-characters estimate
// eight of them looked like ~7k tokens and were never pruned, while the model counted ~24k.
test("prune: old Chinese app states are pruned once the real size passes the high mark", () => {
  const { pruneHigh, pruneLow } = limitsFor(1_000_000);
  const page = "搜索结果 商品 价格 加入购物车 ".repeat(200);
  const log = [];
  for (let i = 0; i < 8; i++) {
    log.push(tag({ role: "assistant", content: "", tool_calls: [{ id: `c${i}`, type: "function", function: { name: "observe", arguments: "{\"app\":\"safari\"}" } }] }, { kind: "call" }));
    log.push(tag({ role: "tool", tool_call_id: `c${i}`, content: `ok: state of safari follows\n\n${page}` }, { kind: "state", app: "safari", head: "ok: state of safari follows" }));
  }
  const t = { log, from: 0, pruned: new Set() };
  assert.ok(projectedTokens(t) > pruneHigh, "eight Chinese states pass the high mark");
  assert.ok(prune(t, { high: pruneHigh, low: pruneLow }) >= 4, "old states are pruned");
  assert.ok(projectedTokens(t) <= pruneLow, "the request is back under the low mark");
  assert.ok(!t.pruned.has(log.length - 1), "the newest state is kept");
});
