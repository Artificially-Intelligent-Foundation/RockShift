// `openskydive claude`: start the interactive Claude Code session that decides the command bar's
// tasks. It loads only this project's channel bridge (no other MCP servers), allows its tools
// without prompts, and runs in its own folder so no project instructions slow its first turn.
// Claude Code asks once per start to confirm the development channel; answer it in the terminal.
// `openskydive claude --args` only writes the config and prints the flags, shell-quoted, for a
// launcher that picks the account itself:
//   limit-resume launch --cwd ~/.local/state/openskydive/claude --claude-args "$(openskydive claude --args)" --prompt ...
import { spawn } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { platform } from "../platform/index.js";

const BIN = resolve(fileURLToPath(new URL("../../bin/openskydive.js", import.meta.url)));
export const SERVER = "openskydive";
export const ALLOWED = ["observe", "act", "open_app", "reply"].map((t) => `mcp__${SERVER}__${t}`);

export function claudeArgs(configFile, extra = []) {
  return ["--mcp-config", configFile, "--strict-mcp-config", "--dangerously-load-development-channels", `server:${SERVER}`,
    "--allowedTools", ALLOWED.join(","), ...extra];
}

export const sessionDir = () => join(process.env.OPENSKYDIVE_LOG_DIR ?? platform.stateDir(), "claude");

// Writes <dir>/mcp.json (the bridge only) and returns its path.
export function writeConfig(dir = sessionDir()) {
  mkdirSync(dir, { recursive: true });
  const config = join(dir, "mcp.json");
  const env = process.env.OPENSKYDIVE_PORT ? { OPENSKYDIVE_PORT: process.env.OPENSKYDIVE_PORT } : undefined;
  writeFileSync(config, JSON.stringify({ mcpServers: { [SERVER]: { command: process.execPath, args: [BIN, "channel"], ...(env && { env }) } } }, null, 1));
  return config;
}

export const shellQuote = (w) => (/^[\w@%+=:,./-]+$/.test(w) ? w : `'${w.replace(/'/g, "'\\''")}'`);

export function printArgs(dir = sessionDir()) {
  console.log(claudeArgs(writeConfig(dir)).map(shellQuote).join(" "));
  return 0;
}

export function launchClaude(extra = [], { dir = sessionDir() } = {}) {
  const config = writeConfig(dir);
  return new Promise((ok) => {
    const child = spawn(process.env.CLAUDE_BIN ?? "claude", claudeArgs(config, extra), { cwd: dir, stdio: "inherit" });
    child.on("error", (e) => { console.error(`openskydive claude: ${e.message}`); ok(1); });
    child.on("exit", (code) => ok(code ?? 0));
  });
}
