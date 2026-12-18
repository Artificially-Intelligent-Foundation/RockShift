// Fixture: an Electron window whose page reports clicks, text and keys to a state file.
const { app, BrowserWindow, ipcMain } = require("electron");
const fs = require("node:fs");
const path = require("node:path");
const out = process.env.FIXTURE_STATE || path.join(__dirname, "state.json");
let state = { clicks: 0, dblclicks: 0, text: "", keys: [], focusEvents: [], canvas: [] };
const save = () => fs.writeFileSync(out, JSON.stringify(state));
app.whenReady().then(() => {
  const win = new BrowserWindow({ width: 640, height: 420, x: 60, y: 120, show: false, title: "OSD Electron Fixture",
    webPreferences: { preload: path.join(__dirname, "preload.js") } });
  win.loadFile("index.html");
  win.once("ready-to-show", () => win.showInactive());
  ipcMain.on("ev", (_e, ev) => {
    if (ev.kind === "reset") state = { clicks: 0, dblclicks: 0, text: "", keys: [], focusEvents: [], canvas: [] };
    if (ev.kind === "click") state.clicks++;
    if (ev.kind === "dblclick") state.dblclicks++;
    if (ev.kind === "text") state.text = ev.value;
    if (ev.kind === "key") state.keys.push(ev.value);
    if (ev.kind === "canvas") state.canvas.push(ev.value);
    if (ev.kind === "focus") state.focusEvents.push(ev.value);
    save();
  });
  save();
});
