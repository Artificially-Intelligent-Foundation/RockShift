// OpenAI Skydive in the ChatGPT app. Skydive's "Control computer" launcher takes typing only the
// first time it opens after the Skydive helper starts (measured 2026-12-17: later opens show a caret
// but keys go to the front app), so each take quits the helper, brings ChatGPT to the front and
// presses its Skydive button by accessibility, as the lead's first working run did. Skydive's
// panels expose no accessibility tree, so the field is checked by reading the screen (empty
// before typing, showing the end of the prompt before Return), and Skydive's own launcher history
// must hold the prompt after Return.
// Skydive's first-run onboarding must be finished beforehand (its window would cover the region).
// Skydive works in the foreground and moves the real pointer.
import { homedir } from "node:os";
import { join } from "node:path";
import { CHATGPT, SKYDIVE, appVersion, closeSkydive, setSkydive } from "./common.js";
import { screenText, showsTyped } from "../lib/ax.js";
import { RECT } from "../lib/clean.js";
import { activate, frontApp, isRunning, quit, setWindowFrame, windowFrame, windows } from "../lib/mac.js";
import { applescript, cliclick, run, sleep, until } from "../lib/sh.js";

const APP = join(homedir(), ".codex", "skydive", "Skydive.app");
// Skydive's recent prompts, newest first (its own defaults).
// The ChatGPT composer's text: typing that lands there instead of in Skydive's launcher would be
// sent to ChatGPT by Return (it was, twice, on 2026-12-17), so it is read before and after typing.
const composer = async () => {
  const found = JSON.parse(await run("agent-desktop", ["find", "--app", "ChatGPT", "--role", "textarea"], { timeout: 30000 }).catch(() => "{}"));
  return found?.data?.matches?.map((m) => m.value ?? "").join("|") ?? "";
};
const history = async () => {
  const out = await run("defaults", ["read", SKYDIVE, "skydive.launcherHistory"]).catch(() => "");
  return [...out.matchAll(/^\s*"?(.*?)"?,?$/gm)].map((m) => m[1]).filter((x) => x && x !== "(" && x !== ")");
};

export default {
  id: "skydive",
  name: "Skydive",
  // ChatGPT stays shown (its button is pressed by accessibility) but is moved out of the region.
  keep: [SKYDIVE, CHATGPT],

  async info() {
    const models = await run("defaults", ["read", SKYDIVE, "skydive.startupModels"]).catch(() => "");
    const model = /model = "([^"]+)"/.exec(models)?.[1];
    return { version: `${await appVersion(APP)} (ChatGPT ${await appVersion("/Applications/ChatGPT.app")})`, model: model ? `${model} (Default)` : "OpenAI default" };
  },

  async arm() {
    this.chatFrame = await windowFrame(CHATGPT);
    if (this.chatFrame) await setWindowFrame(CHATGPT, { ...this.chatFrame, x: RECT.x + RECT.w + 40, y: 300 });
  },

  async start(instruction, { submit = true } = {}) {
    await closeSkydive().catch(() => null);
    if (await isRunning(SKYDIVE)) await quit(SKYDIVE, 10000);
    await activate(CHATGPT);
    await sleep(800);
    const w = await setSkydive(true);
    const setup = await until(async () => (await windows()).find((x) => x.owner === "Skydive" && x.name === "Set Up Skydive"), { timeout: 3000 });
    // Closing it takes the launcher's keyboard focus away, so the take stops instead: finish
    // Skydive's onboarding once (it ends with skydive.onboardingStep = complete).
    if (setup) throw new Error('Skydive opened its "Set Up Skydive" window: finish its onboarding first');
    await sleep(2000);
    const front = await frontApp();
    if (front !== CHATGPT && front !== SKYDIVE) throw new Error(`unexpected front app before typing: ${front}`);
    const field = { x: w.x, y: w.y, w: w.w, h: w.h };
    const composerBefore = await composer();
    const before = await screenText(field);
    if (!/control computer/i.test(before)) throw new Error(`Skydive field is not empty before typing: ${before.slice(0, 80)}`);
    await cliclick(`t:${instruction}`);
    await sleep(300);
    if ((await composer()) !== composerBefore) {
      // The keys went to ChatGPT: take the text out of its composer and stop before any Return.
      await cliclick("kd:cmd", "t:a", "ku:cmd", "kp:delete");
      throw new Error("the prompt went into ChatGPT's composer, not Skydive's launcher (cleared, nothing sent)");
    }
    const typed = await screenText(field);
    if (!showsTyped(typed, instruction)) throw new Error(`typed text not seen in the Skydive field: ${typed.slice(0, 120)}`);
    if (!submit) {
      await cliclick("kd:cmd", "t:a", "ku:cmd", "kp:delete");
      return null;
    }
    // Return through System Events, as for Freefall (cliclick's Return was not taken).
    const t0 = Date.now();
    await applescript('tell application "System Events" to key code 36');
    const norm = (x) => String(x).toLowerCase().replace(/[^a-z0-9]/g, "");
    const taken = await until(async () => norm((await history())[0] ?? "") === norm(instruction), { timeout: 3000 });
    if (!taken) throw new Error("Skydive did not take the prompt on Return (not in its launcher history)");
    return t0;
  },

  async status() { return null; },

  // Esc twice stops a Skydive task.
  async stop() {
    await cliclick("kp:esc", "w:150", "kp:esc");
  },

  async disarm() {
    await closeSkydive();
    if (this.chatFrame) await setWindowFrame(CHATGPT, this.chatFrame);
  },
};
