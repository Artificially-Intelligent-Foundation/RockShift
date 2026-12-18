#!/usr/bin/env node
// The live-video benchmark on openskydive.bot: Gemini Live (video stream) vs Claude and DeepSeek
// (screenshot per observe) driving one OpenSkydive build.
//   node bench/site-live.js <brains-summary.json>
// Reads the summary brains-bench.js --summary wrote, writes bench/results/live-video.json and
// site/benchmarks/live-video.json (the same file: method, environment, commands, results, every run),
// and site/<dir>benchmarks-live-video.html in every site language. Each page borrows the head, nav and
// footer of that language's benchmarks.html; text lives in bench/site-strings-live.js.
import { readFileSync, writeFileSync } from "node:fs";
import { LIVE } from "./site-strings-live.js";

const ROOT = new URL("../", import.meta.url).pathname;
const SITE = `${ROOT}site/`;
const ORIGIN = "https://openskydive.bot";
const REPO = "https://github.com/Mars-CRM-Agent/OpenSkydive";
const PAGE = "benchmarks-live-video.html";
const JSON_URL = `${ORIGIN}/benchmarks/live-video.json`;
const esc = (s) => String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const code = (s) => esc(s).replace(/`([^`]+)`/g, "<code>$1</code>");
const secs = (ms) => (ms == null ? "–" : `${(ms / 1000).toFixed(1)} s`);
const BRAINS = ["live", "claude", "deepseek"];
const range = (r) => (r.min_ms == null ? "–" : `${(r.min_ms / 1000).toFixed(1)}–${secs(r.max_ms)}`);

export const MODELS = {
  live: "gemini-3.1-flash-live-preview (Gemini API, Live)",
  claude: "Claude Opus 5.5, low effort (Claude Code over MCP)",
  deepseek: "deepseek-v4.1-flash, thinking off (OpenAI-compatible API)",
};
export const VIDEOS = [
  { scenario: "calculator", file: "/assets/demo/live-video-calculator.mp4", poster: "/assets/demo/live-video-calculator.jpg" },
  { scenario: "dark-mode", file: "/assets/demo/live-video-dark-mode.mp4", poster: "/assets/demo/live-video-dark-mode.jpg" },
];
const COMMANDS = {
  setup: `git clone ${REPO} && cd OpenSkydive && npm install`,
  claude: "openskydive claude    # in another terminal: the Claude Code planner",
  run: "node bench/compare-video/brains-bench.js --reps 5 --out ~/osd-live-bench",
  summary: "node bench/compare-video/brains-bench.js --summary --out ~/osd-live-bench",
  site: "node bench/site-live.js ~/osd-live-bench/brains-summary.json",
};

export function dataset(sum, extra) {
  const runs = sum.runs;
  const date = runs.map((r) => r.started_at).sort().at(-1)?.slice(0, 10) ?? "";
  const reps = Math.min(...sum.results.map((r) => r.runs));
  const instructions = Object.fromEntries([...new Set(runs.map((r) => r.scenario))].map((s) => [s, runs.find((r) => r.scenario === s).instruction]));
  return {
    name: "OpenSkydive live-video benchmark: Gemini Live vs Claude vs DeepSeek",
    page: `${ORIGIN}/${PAGE}`, date, reps,
    compared: Object.fromEntries(BRAINS.map((b) => [b, { model: MODELS[b], sees_screen_by: LIVE.en.sees[b] }])),
    environment: { ...sum.environment, openskydive_service: runs[0]?.version ?? null },
    method: {
      instructions, success: Object.fromEntries(Object.entries(LIVE.en.checks).map(([k, v]) => [k, v.replace(/`/g, "")])),
      timeout_s: runs[0]?.timeout_s ?? null, readback_interval_ms: 250,
      time: "ms from sending the instruction (POST /agent) to the start of the first passing readback; failed runs are excluded from times",
      order: "rounds; every scenario once per planner per round; planner order rotated by one each round",
      screen_input: LIVE.en.fpsValue,
    },
    reproduce: { ...COMMANDS, scripts: `${REPO}/tree/${sum.environment?.scripts_commit ?? "main"}/bench/compare-video` },
    results: sum.results, videos: VIDEOS.map((v) => ({ ...v, file: ORIGIN + v.file, poster: ORIGIN + v.poster, note: "one earlier run of each planner, recorded the same day with the same scripts on the shared OpenSkydive service 0.1.3; an illustration, not part of the benchmark results" })),
    limits: LIVE.en.l, runs, ...extra,
  };
}

function main(L, d) {
  const m = { version: d.environment.openskydive_service, live: "gemini-3.1-flash-live-preview", claude: "Claude Opus 5.5", deepseek: "deepseek-v4.1-flash",
    reps: d.reps, chip: d.environment.chip?.replace(/^Apple /, ""), macos: d.environment.macos, date: d.date, timeout: d.method.timeout_s };
  const scen = Object.keys(d.method.instructions);
  const row = (r) => `${L.brain[r.brain]} ${r.passes}/${r.runs} · ${secs(r.median_ms)} · ${range(r)}`;
  const harness = d.results.reduce((n, r) => n + (r.harness_errors ?? 0), 0);
  const med = (xs) => { const s = xs.filter((x) => x != null).sort((a, b) => a - b); return s.length ? s[s.length >> 1] : null; };
  const readback = scen.map((s) => `${L.tasks[s] ?? s} ${secs(med(d.runs.filter((r) => r.scenario === s && !r.harness_error).map((r) => r.readback_ms)))}`).join(", ");
  return `  <main id="top">
    <section class="wrap">
      <p class="eyebrow">${esc(L.eyebrow)}</p>
      <h1>${esc(L.title)}</h1>
      <p class="lede">${esc(L.lede)}</p>
      <h2 style="margin-top: 56px" id="summary">${esc(L.summary)}</h2>
      <p>${esc(L.sumCompared(m))}</p>
      <p>${esc(L.sumResult)}</p>
      <ul>
${scen.map((s) => `        <li>${esc(L.tasks[s] ?? s)}: ${esc(d.results.filter((r) => r.scenario === s).map(row).join("; "))}</li>`).join("\n")}
      </ul>
      <p>${esc(L.sumMethod(m))}</p>
      <p>${esc(L.sumSource)} <a href="/benchmarks/live-video.json">live-video.json</a> · <a href="${REPO}/tree/main/bench/compare-video">bench/compare-video</a></p>
      <p>${esc(L.sumRerun)} <a href="#reproduce">#reproduce</a></p>
      <h2 style="margin-top: 56px" id="results">${esc(L.results)}</h2>
      <p class="chart-sub">${esc(L.resultsSub(m))}</p>
      <div style="overflow-x: auto"><table class="chart-table" style="min-width: 760px"><thead><tr><th>${esc(L.thScenario)}</th><th>${esc(L.thBrain)}</th><th>${esc(L.thSees)}</th><th>${esc(L.thPass)}</th><th>${esc(L.thMedian)}</th><th>${esc(L.thRange)}</th><th>${esc(L.thCalls)}</th><th>${esc(L.thFrames)}</th></tr></thead><tbody>
${d.results.map((r) => `          <tr><th>${esc(L.tasks[r.scenario] ?? r.scenario)}</th><td>${esc(L.brain[r.brain])}</td><td>${esc(L.sees[r.brain])}</td><td>${r.passes}/${r.runs}</td><td>${secs(r.median_ms)}</td><td>${range(r)}</td><td>${r.median_tool_calls ?? "–"}</td><td>${r.median_video_frames ?? "–"}</td></tr>`).join("\n")}
      </tbody></table></div>
      <p class="note">${esc(L.resolution(readback))}${harness ? ` ${esc(L.harness(harness))}` : ""}</p>
      <h2 style="margin-top: 56px" id="videos">${esc(L.videos)}</h2>
      <p>${esc(L.videosSub)}</p>
${VIDEOS.map((v) => `      <figure id="video-${v.scenario}" style="margin: 24px 0">
        <video src="${v.file}" poster="${v.poster}" controls muted playsinline preload="metadata" style="display: block; width: 100%; height: auto; border-radius: 12px; border: 1px solid var(--line)"></video>
        <figcaption>${esc(L.tasks[v.scenario])} · ${esc(d.method.instructions[v.scenario])}</figcaption>
      </figure>`).join("\n")}
      <h2 style="margin-top: 56px" id="method">${esc(L.method)}</h2>
      <p>${esc(L.m1)}</p>
      <p>${esc(L.m2)}</p>
      <p>${esc(L.m3)}</p>
      <h3 id="instructions">${esc(L.instructions)}</h3>
      <ul>
${scen.map((s) => `        <li><b>${esc(L.tasks[s])}</b>: <code>${esc(d.method.instructions[s])}</code> — ${code(L.checks[s])}</li>`).join("\n")}
      </ul>
      <h2 style="margin-top: 56px" id="reproduce">${esc(L.reproduce)}</h2>
      <p>${esc(L.r1)}</p>
      <pre><code>${esc([COMMANDS.setup, COMMANDS.claude, COMMANDS.run].join("\n"))}</code></pre>
      <p>${esc(L.r2)}</p>
      <pre><code>${esc([COMMANDS.summary, COMMANDS.site].join("\n"))}</code></pre>
      <h2 style="margin-top: 56px" id="environment">${esc(L.environment)}</h2>
      <table class="chart-table"><tbody>
        <tr><th>${esc(L.envRows.date)}</th><td>${esc(d.date)}</td></tr>
        <tr><th>${esc(L.envRows.machine)}</th><td>${esc(`${d.environment.chip}, ${d.environment.memory_gb} GB`)}</td></tr>
        <tr><th>${esc(L.envRows.macos)}</th><td>${esc(`${d.environment.macos} (${d.environment.macos_build})`)}</td></tr>
        <tr><th>${esc(L.envRows.version)}</th><td>${esc(d.environment.openskydive_service)}</td></tr>
        <tr><th>${esc(L.envRows.commit)}</th><td><a href="${esc(d.reproduce.scripts)}"><code>${esc(d.environment.scripts_commit?.slice(0, 7))}</code></a></td></tr>
        <tr><th>${esc(L.envRows.models)}</th><td>${BRAINS.map((b) => `${esc(L.brain[b])}: <code>${esc(MODELS[b])}</code>`).join("<br>")}</td></tr>
        <tr><th>${esc(L.envRows.timeout)}</th><td>${esc(d.method.timeout_s)} s</td></tr>
        <tr><th>${esc(L.envRows.fps)}</th><td>${esc(L.fpsValue)}</td></tr>
      </tbody></table>
      <h2 style="margin-top: 56px" id="limits">${esc(L.limits)}</h2>
      <ul>
${L.l.map((x) => `        <li>${esc(x)}</li>`).join("\n")}
      </ul>
      <h2 style="margin-top: 56px" id="data">${esc(L.data)}</h2>
      <p>${esc(L.dataText)} <a href="/benchmarks/live-video.json">/benchmarks/live-video.json</a> · <a href="${REPO}/blob/main/bench/results/live-video.json">bench/results/live-video.json</a></p>
      <p><a href="/${L.dir}benchmarks.html">${esc(L.main)}</a></p>
    </section>
  </main>`;
}

function jsonld(L, d) {
  const url = `${ORIGIN}/${L.dir}${PAGE}`;
  const ds = { "@context": "https://schema.org", "@type": "Dataset", name: d.name, description: L.description(d.reps), url, inLanguage: L.lang,
    license: "https://opensource.org/licenses/MIT", dateModified: d.date, isAccessibleForFree: true,
    measurementTechnique: "Independent readback of app state after each run (accessibility tree, macOS defaults); reproducible with bench/compare-video/brains-bench.js",
    variableMeasured: ["pass rate", "median wall time (ms)", "tool calls", "video frames"],
    distribution: [{ "@type": "DataDownload", encodingFormat: "application/json", contentUrl: JSON_URL }],
    creator: { "@type": "Organization", name: "OpenSkydive", url: REPO } };
  const vids = VIDEOS.map((v) => ({ "@context": "https://schema.org", "@type": "VideoObject", name: `${L.tasks[v.scenario]} · Gemini Live / Claude / DeepSeek`,
    description: L.videosSub, contentUrl: ORIGIN + v.file, thumbnailUrl: ORIGIN + v.poster, uploadDate: d.date, inLanguage: L.lang }));
  return [ds, ...vids].map((x) => `  <script type="application/ld+json">${JSON.stringify(x)}</script>`).join("\n");
}

export function page(L, d) {
  const src = readFileSync(`${SITE}${L.dir}benchmarks.html`, "utf8");
  const head = src.slice(0, src.indexOf("  <main"));
  const tail = src.slice(src.indexOf("</main>") + "</main>".length);
  const self = (dir) => `${ORIGIN}/${dir}${PAGE}`;
  let h = head
    .replace(/<title>[^<]*<\/title>/, `<title>${esc(L.navTitle)}</title>`)
    .replace(/<meta name="description" content="[^"]*">/, `<meta name="description" content="${esc(L.description(d.reps))}">`)
    .replace(/<link rel="canonical" href="[^"]*">/, `<link rel="canonical" href="${self(L.dir)}">`)
    .replace(/(hreflang="en" href=")[^"]*/, `$1${self("")}`).replace(/(hreflang="zh-CN" href=")[^"]*/, `$1${self("zh-CN/")}`)
    .replace(/(hreflang="zh-TW" href=")[^"]*/, `$1${self("zh-TW/")}`).replace(/(hreflang="x-default" href=")[^"]*/, `$1${self("")}`)
    .replace(/  <script type="application\/ld\+json">.*<\/script>/, jsonld(L, d));
  // Language menu: each entry points at this page in its language.
  h = h.replace(/href="\/benchmarks\.html" hreflang/, `href="/${PAGE}" hreflang`)
    .replace(/href="\/zh-CN\/benchmarks\.html" hreflang/, `href="/zh-CN/${PAGE}" hreflang`)
    .replace(/href="\/zh-TW\/benchmarks\.html" hreflang/, `href="/zh-TW/${PAGE}" hreflang`);
  return h + main(L, d) + tail;
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const sum = JSON.parse(readFileSync(process.argv[2], "utf8"));
  const d = dataset(sum);
  const json = JSON.stringify(d, null, 2) + "\n";
  writeFileSync(`${ROOT}bench/results/live-video.json`, json);
  writeFileSync(`${SITE}benchmarks/live-video.json`, json);
  for (const L of Object.values(LIVE)) writeFileSync(`${SITE}${L.dir}${PAGE}`, page(L, d));
  console.log(`wrote bench/results/live-video.json, site/benchmarks/live-video.json, ${Object.values(LIVE).map((L) => `site/${L.dir}${PAGE}`).join(", ")}`);
}
