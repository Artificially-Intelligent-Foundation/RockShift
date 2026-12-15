// Builds the README comparison charts as static SVG, one per language.
// Run: node docs/charts/build.js   (writes docs/charts/<chart>.<lang>.svg)
//
// Sources (keep in step when they change):
// - kernel: docs/native-executor-results.md, run of 2026-12-15 (3 reps, median wall ms per task),
//   only the tasks both backends passed 3/3.
// - loop: README "Measured" table, headless Claude A/B of 2026-12-15 (4 runs each, medians):
//   OpenSkydive one call per intent vs step-by-step screenshot computer use.
import { writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const OUT = dirname(fileURLToPath(import.meta.url));
const C = { ours: "#257de0", base: "#f47230", ink: "#1f1f1f", muted: "#6b6b6b", grid: "#e7e7e7", bg: "#ffffff" };
const FONT = `-apple-system, BlinkMacSystemFont, "Segoe UI", "PingFang SC", "PingFang TC", "Microsoft YaHei", sans-serif`;

const KERNEL = [
  ["calculator-ax-clicks", 695, 87],
  ["textedit-unicode", 1117, 86],
  ["settings-read-pane", 671, 141],
  ["preview-zoom", 797, 126],
  ["finder-scroll-list", 3715, 722],
  ["stocks-catalyst-click", 878, 454],
  ["calculator-keys", 450, 369],
];
const LOOP = [["turns", 7, 3, (v) => `${v}`], ["seconds", 22.9, 19.6, (v) => `${v} s`], ["cost", 0.43, 0.17, (v) => `$${v.toFixed(2)}`]];

const T = {
  en: {
    kTitle: "Same background task, two computer-use kernels",
    kSub: "Median wall time per task, 3 runs each, macOS 27 on M5 Ultra (2026-12-15). Shorter is faster.",
    ours: "OpenSkydive kernel (self-developed)", base: "ChatGPT app computer-use runtime", faster: "faster", ms: "ms",
    tasks: {
      "calculator-ax-clicks": "Calculator: click buttons", "textedit-unicode": "TextEdit: type Chinese + emoji",
      "settings-read-pane": "System Settings: read a pane", "preview-zoom": "Preview: zoom an image",
      "finder-scroll-list": "Finder: scroll a long list", "stocks-catalyst-click": "Stocks: click a list item",
      "calculator-keys": "Calculator: type a formula",
    },
    lTitle: "One call per intent vs a model turn per click",
    lSub: "Headless Claude, same pixel-only Calculator task, median of 4 runs each (2026-12-15). Lower is better.",
    lOurs: "OpenSkydive (one call per intent)", lBase: "Step-by-step computer use (screenshot → model → click)",
    metrics: { turns: "Model turns", seconds: "Task time", cost: "Cost per task" },
  },
  "zh-CN": {
    kTitle: "同一个后台任务，两种 computer use 内核",
    kSub: "每个任务各跑 3 次取耗时中位数，macOS 27，M5 Ultra（2026-12-15）。越短越快。",
    ours: "OpenSkydive 自研内核", base: "ChatGPT 应用的 computer-use 运行时", faster: "更快", ms: "毫秒",
    tasks: {
      "calculator-ax-clicks": "计算器：点击按钮", "textedit-unicode": "文本编辑：输入中文和表情",
      "settings-read-pane": "系统设置：读取面板", "preview-zoom": "预览：放大图片",
      "finder-scroll-list": "访达：滚动长列表", "stocks-catalyst-click": "股市：点击列表项",
      "calculator-keys": "计算器：键入算式",
    },
    lTitle: "一个意图一次调用 vs 每次点击一轮模型",
    lSub: "无界面 Claude，同一个纯像素计算器任务，各 4 次取中位数（2026-12-15）。越低越好。",
    lOurs: "OpenSkydive（一个意图一次调用）", lBase: "逐步 computer use（截图 → 模型 → 点击）",
    metrics: { turns: "模型轮次", seconds: "任务耗时", cost: "单次费用" },
  },
  "zh-TW": {
    kTitle: "同一個背景任務，兩種 computer use 核心",
    kSub: "每個任務各跑 3 次取耗時中位數，macOS 27，M5 Ultra（2026-12-15）。越短越快。",
    ours: "OpenSkydive 自研核心", base: "ChatGPT 應用程式的 computer-use 執行環境", faster: "更快", ms: "毫秒",
    tasks: {
      "calculator-ax-clicks": "計算機：點擊按鈕", "textedit-unicode": "文字編輯：輸入中文和表情符號",
      "settings-read-pane": "系統設定：讀取面板", "preview-zoom": "預覽程式：放大影像",
      "finder-scroll-list": "Finder：捲動長列表", "stocks-catalyst-click": "股市：點擊列表項目",
      "calculator-keys": "計算機：鍵入算式",
    },
    lTitle: "一個意圖一次呼叫 vs 每次點擊一輪模型",
    lSub: "無介面 Claude，同一個純像素計算機任務，各 4 次取中位數（2026-12-15）。越低越好。",
    lOurs: "OpenSkydive（一個意圖一次呼叫）", lBase: "逐步 computer use（截圖 → 模型 → 點擊）",
    metrics: { turns: "模型輪次", seconds: "任務耗時", cost: "單次費用" },
  },
};

const esc = (s) => String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;");
const text = (x, y, s, o = {}) =>
  `<text x="${x}" y="${y}" font-size="${o.size || 13}" fill="${o.fill || C.ink}"${o.weight ? ` font-weight="${o.weight}"` : ""}${o.anchor ? ` text-anchor="${o.anchor}"` : ""}>${esc(s)}</text>`;
// A horizontal bar with its data end rounded (4 px) and the baseline end square.
const bar = (x, y, w, h, fill) => {
  const r = Math.min(4, w / 2, h / 2);
  return `<path d="M${x},${y}H${x + w - r}Q${x + w},${y} ${x + w},${y + r}V${y + h - r}Q${x + w},${y + h} ${x + w - r},${y + h}H${x}Z" fill="${fill}"/>`;
};
// Rough text width: CJK glyphs are about one em wide, Latin about 0.56 em.
const textWidth = (s, size) => [...s].reduce((w, ch) => w + (/[\u2e80-\uffff]/.test(ch) ? size : size * 0.56), 0);
const legend = (x, y, items) => {
  let out = "", cx = x;
  for (const [label, fill] of items) {
    out += `<rect x="${cx}" y="${y - 10}" width="12" height="12" rx="3" fill="${fill}"/>` + text(cx + 18, y, label, { size: 12 });
    cx += 40 + textWidth(label, 12);
  }
  return out;
};
const svg = (w, h, body) =>
  `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" font-family='${FONT}'>` +
  `<rect width="${w}" height="${h}" rx="12" fill="${C.bg}"/>${body}</svg>\n`;

function kernelChart(t) {
  const W = 900, L = 250, R = 110, top = 104, row = 46, max = 4000, plot = W - L - R;
  const sx = (v) => (v / max) * plot;
  let b = text(24, 36, t.kTitle, { size: 18, weight: 600 }) + text(24, 58, t.kSub, { size: 12, fill: C.muted });
  b += legend(24, 84, [[t.ours, C.ours], [t.base, C.base]]);
  for (const v of [0, 1000, 2000, 3000, 4000]) {
    const x = L + sx(v);
    b += `<line x1="${x}" y1="${top - 6}" x2="${x}" y2="${top + KERNEL.length * row}" stroke="${C.grid}"/>`;
    b += text(x, top + KERNEL.length * row + 16, `${v} ${t.ms}`, { size: 11, fill: C.muted, anchor: "middle" });
  }
  KERNEL.forEach(([id, base, ours], i) => {
    const y = top + i * row;
    b += text(L - 12, y + 21, t.tasks[id], { anchor: "end" });
    b += bar(L, y + 4, sx(ours), 14, C.ours) + text(L + sx(ours) + 6, y + 15, `${ours}`, { size: 11 });
    b += bar(L, y + 20, sx(base), 14, C.base) + text(L + sx(base) + 6, y + 31, `${base}`, { size: 11, fill: C.muted });
    b += text(W - 20, y + 23, `${(base / ours).toFixed(1)}× ${t.faster}`, { size: 13, weight: 600, anchor: "end" });
  });
  return svg(W, top + KERNEL.length * row + 34, b);
}

function loopChart(t) {
  const W = 900, top = 108, panelW = 284, gap = 24, plot = 200;
  let b = text(24, 36, t.lTitle, { size: 18, weight: 600 }) + text(24, 58, t.lSub, { size: 12, fill: C.muted });
  b += legend(24, 84, [[t.lOurs, C.ours], [t.lBase, C.base]]);
  LOOP.forEach(([id, base, ours, fmt], i) => {
    const x = 24 + i * (panelW + gap), sx = (v) => (v / base) * plot;
    b += text(x, top + 4, t.metrics[id], { weight: 600 });
    b += `<line x1="${x}" y1="${top + 14}" x2="${x}" y2="${top + 76}" stroke="${C.grid}"/>`;
    b += bar(x, top + 20, sx(ours), 22, C.ours) + text(x + sx(ours) + 8, top + 36, fmt(ours), { weight: 600 });
    b += bar(x, top + 48, sx(base), 22, C.base) + text(x + sx(base) + 8, top + 64, fmt(base), { fill: C.muted });
  });
  return svg(W, top + 96, b);
}

for (const [lang, t] of Object.entries(T)) {
  writeFileSync(join(OUT, `kernel-speed.${lang}.svg`), kernelChart(t));
  writeFileSync(join(OUT, `agent-loop.${lang}.svg`), loopChart(t));
}
console.log(`wrote ${Object.keys(T).length * 2} charts to ${OUT}`);
