import { test } from "node:test";
import assert from "node:assert/strict";
import { mcpLine } from "../src/mcplog.js";
import { resolveHttpClient } from "../src/http.js";
import { noteClient } from "../src/status.js";

const req = (ua, extra = {}) => ({
  method: "POST",
  headers: { ...(ua ? { "user-agent": ua } : {}), ...(extra.headers ?? {}) },
  socket: { remoteAddress: "127.0.0.1" },
  ...(extra.url ? { url: extra.url } : {}),
});

test("initialize names the client, peer and user agent", () => {
  const body = { jsonrpc: "2.0", id: 1, method: "initialize", params: { clientInfo: { name: "grokbot", version: "1" } } };
  assert.equal(mcpLine(req("curl/8.7.1"), body), "mcp initialize from 127.0.0.1 ua=curl/8.7.1 client=grokbot/1");
});

test("tools/call shows the tool name; batches list every method", () => {
  const body = [{ method: "notifications/initialized" }, { id: 2, method: "tools/call", params: { name: "act" } }];
  assert.equal(mcpLine(req(), body), "mcp notifications/initialized,tools/call:act from 127.0.0.1 ua=-");
});

test("a request without a body logs its HTTP method", () => {
  assert.equal(mcpLine(req("x"), undefined), "mcp POST from 127.0.0.1 ua=x");
});

test("resolveHttpClient prefers non-generic User-Agent when clientInfo.name is openskydive", () => {
  const sessions = new Map();
  const seen = {};
  const initBody = { jsonrpc: "2.0", id: 1, method: "initialize", params: { clientInfo: { name: "openskydive", version: "1.0.0" } } };
  const r1 = resolveHttpClient(req("WorkBuddy/5.11.4"), new URL("http://127.0.0.1:18790/mcp"), initBody, sessions, seen);
  assert.equal(r1.client, "WorkBuddy/5.11.4");
  assert.ok(r1.sessionId);
  noteClient(seen, initBody, r1.client);
  assert.equal(seen.lastClient?.name, "WorkBuddy/5.11.4");

  const listBody = { jsonrpc: "2.0", id: 2, method: "tools/list" };
  const r2 = resolveHttpClient(req("node", { headers: { "mcp-session-id": r1.sessionId } }), new URL("http://127.0.0.1:18790/mcp"), listBody, sessions, seen);
  assert.equal(r2.client, "WorkBuddy/5.11.4");
});

test("mcpLine logs explicit ?client= query when clientInfo is absent or openskydive", () => {
  const initBody = { jsonrpc: "2.0", id: 1, method: "initialize", params: { clientInfo: { name: "openskydive", version: "1.0.0" } } };
  assert.equal(
    mcpLine(req("node", { url: "/mcp?client=workbuddy" }), initBody),
    "mcp initialize from 127.0.0.1 ua=node client=workbuddy",
  );
  const listBody = { jsonrpc: "2.0", id: 2, method: "tools/list" };
  assert.equal(
    mcpLine(req("node", { url: "/mcp?client=doubao" }), listBody),
    "mcp tools/list from 127.0.0.1 ua=node client=doubao",
  );
});
