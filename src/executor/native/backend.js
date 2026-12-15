// The executor backend switch: `executor.backend` in the config or OPENSKYDIVE_EXECUTOR.
//   chatgpt  drives the ChatGPT desktop app's computer-use runtime (openskydive.js), the default
//   native   OpenSkydive's own helper app (native.js)
// The default stays chatgpt until the comparison (docs/native-executor.md) says native is at
// least as good on every app.
import { OpenSkydiveExecutor } from "../openskydive.js";
import { NativeExecutor } from "../native.js";

export const BACKENDS = ["chatgpt", "native"];
export const DEFAULT_BACKEND = "chatgpt";

export function createExecutor(cfg = {}, log = () => {}) {
  const backend = cfg.backend ?? DEFAULT_BACKEND;
  log(`executor: backend ${backend}`);
  if (backend === "native") return new NativeExecutor(cfg, log);
  if (backend === "chatgpt") return new OpenSkydiveExecutor(cfg, log);
  throw new Error(`executor backend must be one of ${BACKENDS.join(", ")}, not "${backend}"`);
}
