// The OpenSkydive app service: one local daemon that every agent connects to over MCP
// Streamable HTTP (http://127.0.0.1:<port>/mcp). Stateless per request; the Runtime (executor,
// vision provider, request queue) is shared, so agents never fight over the same window.
// The HUD drives the built-in agent through /agent, /agent/steer, /agent/stop and /events (SSE);
// an MCP agent that takes over its decisions attaches through /channel/* (agent/channel.js).
import { createServer } from "node:http";
import { StreamableHTTPServerTransport } from "@modelcontextprotocol/sdk/server/streamableHttp.js";
import { Runtime, VERSION } from "./tools.js";
import { RunManager } from "./agent/runs.js";
import { agentRoute } from "./agent/http.js";
import { axTrusted } from "./executor/axframe.js";
import { mcpLine } from "./mcplog.js";
import { modelStatus, noteClient } from "./status.js";

export function serve({ port = 18790, host = "127.0.0.1", token = process.env.OPENSKYDIVE_TOKEN } = {}) {
  const rt = new Runtime();
  const runs = new RunManager(rt);
  const started = new Date().toISOString();
  const seen = {};

  const http = createServer(async (req, res) => {
    const url = new URL(req.url, `http://${req.headers.host}`);
    if (url.pathname === "/health") {
      const ax = await axTrusted();
      res.writeHead(200, { "content-type": "application/json" });
      res.end(JSON.stringify({ name: "openskydive", version: VERSION, started, provider: rt.cfg.provider.name, model: rt.cfg.provider.model,
        agent: { provider: rt.cfg.agent?.provider ?? rt.cfg.provider.name, active_run: runs.active && !runs.active.result ? runs.active.id : null },
        models: modelStatus(rt, seen, runs.channel), ax_trusted: ax }));
      return;
    }
    if (token && req.headers.authorization !== `Bearer ${token}`) { res.writeHead(401).end(); return; }
    if (url.pathname === "/events" || url.pathname.startsWith("/agent")) return agentRoute(req, res, url, runs);
    if (url.pathname.startsWith("/channel/")) return runs.channel.route(req, res, url);
    if (url.pathname !== "/mcp") { res.writeHead(404).end(); return; }
    try {
      const chunks = [];
      for await (const c of req) chunks.push(c);
      const body = chunks.length ? JSON.parse(Buffer.concat(chunks).toString("utf8")) : undefined;
      rt.log(mcpLine(req, body));
      noteClient(seen, body);
      const server = rt.server();
      const transport = new StreamableHTTPServerTransport({ sessionIdGenerator: undefined, enableJsonResponse: true });
      res.on("close", () => { transport.close(); server.close(); });
      await server.connect(transport);
      await transport.handleRequest(req, res, body);
    } catch (e) {
      rt.log(`http error ${e.message}`);
      if (!res.headersSent) res.writeHead(500, { "content-type": "application/json" });
      res.end(JSON.stringify({ jsonrpc: "2.0", error: { code: -32603, message: e.message }, id: null }));
    }
  });

  http.listen(port, host, () => rt.log(`app: listening on http://${host}:${port}/mcp`));
  const stop = async () => { runs.active?.stop(); http.close(); await rt.executor.close(); process.exit(0); };
  for (const sig of ["SIGTERM", "SIGINT", "SIGHUP"]) process.on(sig, stop);
  return http;
}
