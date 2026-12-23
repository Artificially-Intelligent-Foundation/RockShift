// Marks in a composed clip for each moment Freefall asks a person to confirm a step.
//
// Freefall's safety gate asks before some steps (multi-line typing, Return where it may send, a
// high risk score). For the comparison its confirmations were turned off (`confirmations = false`,
// founder decision 2026-12-19), so the take runs on unattended; the row's `would_confirm` lists
// the steps that would have waited for a person ([{at_s, what, reason}], seconds after t0, from
// the gate's own verdicts). OpenSkydive asks for nothing, so its pane gets no mark.
import { join } from "node:path";
import { rect, text } from "./cards.js";

const ORANGE = "#f5a524", INK = "#0d0f14";
export const MARK_S = 3.5;

// " · asks to confirm 3×" for the pane's subtitle, or "".
export const confirmNote = (row) => (row?.would_confirm?.length ? ` · asks a person to confirm ${row.would_confirm.length}×` : "");

// One card per moment, the pane's width: {frames, cards: [{file, from, to}]}; from/to are pane
// seconds (0 = pre seconds before t0).
export function confirmCards(row, dir, paneW, pre, key) {
  const frames = [], cards = [];
  (row?.would_confirm ?? []).forEach((m, j) => {
    const file = join(dir, `confirm-${key}-${j}.png`);
    const what = m.what.length > 46 ? `${m.what.slice(0, 45)}…` : m.what;
    frames.push({ file, w: paneW, h: 170, items: [
      rect(24, 10, paneW - 48, 150, ORANGE, 30),
      text(`Needs a person's OK (#${j + 1})`, paneW / 2, 26, 46, INK, "bold", "center"),
      text(what, paneW / 2, 92, 34, INK, "mono", "center"),
    ] });
    cards.push({ file, from: pre + m.at_s, to: pre + m.at_s + MARK_S });
  });
  return { frames, cards };
}

// OpenSkydive's side of the contrast: when another pane asks for confirmations, its subtitle says it
// ran without asking (it has no confirmation step).
export const autonomyNote = (toolId, rows) => (toolId === "osd" && rows.some((r) => r?.would_confirm?.length) ? " · no confirmation needed" : "");
