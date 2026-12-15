// HTTP routes of the built-in agent, for the HUD:
//   POST /agent        {instruction, provider?, max_turns?} -> {run_id}
//   POST /agent/steer  {run_id?, text}                      -> {run_id}  (a finished run starts a new one)
//   POST /agent/stop   {run_id?}                            -> {run_id, stopped}
//   POST /agent/memory/reset {}                             -> {reset: true}  (clears agent-memory.json)
//   GET  /events       SSE; each `data:` line is one JSON event with `type` and `run_id`.
//                      Replays kept events after Last-Event-ID (or ?after=); without one, replays the
//                      events of ?run_id= or of the run in progress, so a HUD that subscribes just
//                      after POST /agent misses nothing. Then streams live, with a ping every 15 s.
// These endpoints drive the desktop, so browsers are refused: any request with an Origin header,
// and POSTs that are not application/json (no CORS-simple form posts).

const json = (res, code, v) => { res.writeHead(code, { "content-type": "application/json" }); res.end(JSON.stringify(v)); };

async function readJson(req) {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const s = Buffer.concat(chunks).toString("utf8");
  return s ? JSON.parse(s) : {};
}

export async function agentRoute(req, res, url, runs) {
  if (req.headers.origin) return json(res, 403, { error: "browser requests are not accepted" });
  if (req.method === "GET" && url.pathname === "/events") return events(req, res, url, runs);
  if (req.method !== "POST") return json(res, 405, { error: "method not allowed" });
  if (!/^application\/json\b/i.test(req.headers["content-type"] ?? "")) return json(res, 415, { error: "content-type must be application/json" });
  let body;
  try { body = await readJson(req); } catch { return json(res, 400, { error: "body is not JSON" }); }
  try {
    if (url.pathname === "/agent") {
      const run = runs.start(body.instruction, { provider: body.provider, maxTurns: body.max_turns });
      return json(res, 200, { run_id: run.id });
    }
    if (url.pathname === "/agent/steer") {
      const run = runs.steer(body.run_id, body.text);
      return run ? json(res, 200, { run_id: run.id }) : json(res, 404, { error: "no such run" });
    }
    if (url.pathname === "/agent/stop") {
      const run = runs.stop(body.run_id);
      return run ? json(res, 200, { run_id: run.id, stopped: true }) : json(res, 404, { error: "no such run" });
    }
    if (url.pathname === "/agent/memory/reset") {
      runs.memory.reset();
      return json(res, 200, { reset: true });
    }
    if (url.pathname === "/agent/runs") {
      return json(res, 200, { runs: [...runs.runs.values()].map((r) => ({ run_id: r.id, instruction: r.instruction, result: r.result ?? null })) });
    }
  } catch (e) {
    return json(res, 400, { error: e.message });
  }
  return json(res, 404, { error: "not found" });
}

function events(req, res, url, runs) {
  res.writeHead(200, { "content-type": "text/event-stream", "cache-control": "no-cache", connection: "keep-alive", "x-accel-buffering": "no" });
  res.write(": openskydive events\n\n");
  const raw = req.headers["last-event-id"] ?? url.searchParams.get("after");
  const only = url.searchParams.get("run_id");
  let after = raw != null && raw !== "" ? Number(raw) : NaN;
  if (!Number.isFinite(after)) {
    const id = only ?? (runs.active && !runs.active.result ? runs.active.id : null);
    const first = id ? runs.events.find((e) => e.run_id === id) : null;
    after = first ? first.seq - 1 : runs.seq;
  }
  const send = (ev) => {
    if (only && ev.run_id !== only) return;
    const { seq, ...rest } = ev;
    res.write(`id: ${seq}\ndata: ${JSON.stringify(rest)}\n\n`);
  };
  const off = runs.subscribe(send, after);
  const beat = setInterval(() => res.write(": ping\n\n"), 15000);
  req.on("close", () => { clearInterval(beat); off(); });
}
