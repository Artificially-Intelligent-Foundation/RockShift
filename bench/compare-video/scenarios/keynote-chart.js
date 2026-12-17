// keynote-chart: fixtures/sales-chart.key (generated: one slide, a 2D pie chart of four regions with
// its legend on top) opens as osd-compare/chart.key. Readback: Keynote exports the open document
// (unsaved edits included) to a temporary .pptx, and the chart XML must hold a bar chart (column or
// bar, <c:barChart>), no pie chart, and a legend whose top edge sits at or below 90 % of the plot
// area's height, or legendPos "b" when no manual layout is given. An export takes 1-3 s and blocks
// while Keynote is mid-gesture: a timeout reads as "not yet", so poll this readback every 2 s or more.
import { copyFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { solveKeynote } from "./keynote-solve.js";
import { FIXTURES, ROOT, applescript, asq, clearState, ensureRoot, fail, isRunning, loadState, pass, quitIfNew, saveState, sh, until } from "./lib.js";

const ID = "keynote-chart";
const KN = "com.apple.Keynote";
export const NAME = "chart.key";
const FILE = join(ROOT, NAME);
const closeDoc = () => applescript(`tell application id ${asq(KN)} to close (every document whose name is ${asq(NAME)}) saving no`).catch(() => {});
const num = (xml, tag) => Number(xml.match(new RegExp(`<c:${tag} val="([-\\d.eE]+)"`))?.[1]);

// Chart facts from one exported chart XML.
export function chartFacts(xml) {
  const legend = xml.match(/<c:legend>([\s\S]*?)<\/c:legend>/)?.[1] ?? null;
  const plot = xml.match(/<c:plotArea><c:layout>([\s\S]*?)<\/c:layout>/)?.[1] ?? "";
  const f = { bar: /<c:bar3?DChart>|<c:barChart>/.test(xml), pie: /<c:(pie|pie3D|doughnut|ofPie)Chart>/.test(xml), legend: !!legend };
  if (legend) {
    f.legendPos = legend.match(/<c:legendPos val="(\w+)"/)?.[1] ?? null;
    f.legendY = num(legend, "y");
    f.legendH = num(legend, "h");
  }
  f.plotY = num(plot, "y");
  f.plotH = num(plot, "h");
  f.legendBelow = !!legend && (Number.isFinite(f.legendY) && Number.isFinite(f.plotY)
    ? f.legendY >= f.plotY + f.plotH * 0.9
    : f.legendPos === "b");
  return f;
}

export async function exportCharts(timeoutS = 20) {
  const dir = mkdtempSync(join(tmpdir(), "osd-keynote-"));
  try {
    const out = join(dir, "readback.pptx");
    await applescript(`tell application id ${asq(KN)}
      with timeout of ${timeoutS} seconds
        export (first document whose name is ${asq(NAME)}) to POSIX file ${asq(out)} as Microsoft PowerPoint
      end timeout
    end tell`, (timeoutS + 5) * 1000);
    const names = (await sh("unzip", ["-Z1", out])).split("\n").filter((n) => /^ppt\/charts\/chart\d+\.xml$/.test(n));
    return Promise.all(names.map((n) => sh("unzip", ["-p", out, n])));
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

export default {
  id: ID,
  apps: [KN],
  instruction: "Turn this chart into a bar chart and move the legend below it.",
  async setup() {
    ensureRoot();
    saveState(ID, { running: await isRunning(KN) });
    await closeDoc();
    copyFileSync(join(FIXTURES, "sales-chart.key"), FILE);
    await sh("open", ["-g", "-b", KN, FILE]);
    const ok = await until(() => applescript(`tell application id ${asq(KN)} to exists (first document whose name is ${asq(NAME)})`).then((v) => v === "true"), 20000, 400);
    if (!ok) throw new Error("Keynote did not open chart.key");
  },
  async readback() {
    let charts;
    try { charts = await exportCharts(); } catch (e) { return fail(/timed out|-1712/.test(e.message) ? "export timed out (Keynote busy): not yet" : `chart.key not readable: ${e.message.slice(0, 100)}`); }
    if (!charts.length) return fail("no chart on the slide");
    const facts = charts.map(chartFacts);
    const f = facts.find((x) => x.bar) ?? facts[0];
    const detail = `bar=${f.bar} pie=${facts.some((x) => x.pie)} legend=${f.legend ? `${f.legendPos} y=${f.legendY} (plot ${f.plotY}+${f.plotH})` : "hidden"}`;
    return f.bar && !facts.some((x) => x.pie) && f.legendBelow ? pass(detail) : fail(detail);
  },
  async reset() {
    await closeDoc();
    copyFileSync(join(FIXTURES, "sales-chart.key"), FILE);
    await quitIfNew(KN, loadState(ID)?.running ?? true);
    clearState(ID);
  },
  solve: () => solveKeynote(),
};
