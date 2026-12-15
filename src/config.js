// Configuration: a JSON file (OPENSKYDIVE_CONFIG, default ~/.config/openskydive/config.json)
// plus environment overrides for the active vision provider. Any OpenAI-compatible endpoint
// works: a local server, an open-model gateway, or a hosted API.
import { readFileSync, existsSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { CONVENTIONS } from "./vision/grounding.js";

// Default: Qwen4 served locally by oMLX with reasoning off (fast grounding).
export const DEFAULT_PROVIDER = {
  name: "local-qwen4",
  baseUrl: "http://127.0.0.1:8130/v1",
  model: "qwen4",
  convention: "norm1000",
  stream: true,
  extraBody: { chat_template_kwargs: { reasoning_effort: "off" } },
};

export function loadConfig(env = process.env) {
  const file = env.OPENSKYDIVE_CONFIG || join(homedir(), ".config/openskydive/config.json");
  const fromFile = existsSync(file) ? JSON.parse(readFileSync(file, "utf8")) : {};
  const providers = fromFile.providers ?? [DEFAULT_PROVIDER];
  const wanted = env.OPENSKYDIVE_PROVIDER ?? fromFile.provider ?? providers[0].name;
  const base = providers.find((p) => p.name === wanted);
  if (!base) throw new Error(`provider "${wanted}" not in ${file}`);
  const provider = {
    ...base,
    ...(env.OPENSKYDIVE_BASE_URL && { baseUrl: env.OPENSKYDIVE_BASE_URL }),
    ...(env.OPENSKYDIVE_MODEL && { model: env.OPENSKYDIVE_MODEL }),
    ...(env.OPENSKYDIVE_API_KEY_ENV && { apiKeyEnv: env.OPENSKYDIVE_API_KEY_ENV }),
    ...(env.OPENSKYDIVE_CONVENTION && { convention: env.OPENSKYDIVE_CONVENTION }),
    ...(env.OPENSKYDIVE_STREAM && { stream: env.OPENSKYDIVE_STREAM !== "0" }),
  };
  if (!CONVENTIONS.includes(provider.convention ?? "norm1000")) {
    throw new Error(`convention must be one of ${CONVENTIONS.join(", ")}`);
  }
  return {
    provider,
    executor: { lcuHome: env.LCU_HOME || fromFile.lcuHome || join(homedir(), ".local/share/lcu/current") },
    pollMs: Number(env.OPENSKYDIVE_POLL_MS || fromFile.pollMs || 250),
    logDir: env.OPENSKYDIVE_LOG_DIR || join(homedir(), ".local/state/openskydive"),
  };
}
