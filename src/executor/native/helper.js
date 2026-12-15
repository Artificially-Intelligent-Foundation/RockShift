// Where the native helper app lives and how it starts. The helper is its own responsible process
// for TCC, so it is started through LaunchServices in the background (`open -g -j -a`), never
// spawned as the service's child. Candidates, first existing wins:
//   1. executor.nativeApp in the config / OPENSKYDIVE_NATIVE_APP
//   2. the OpenSkydive.app this service is bundled in: Contents/Helpers/OpenSkydiveNative.app
//   3. /Applications/OpenSkydive.app/Contents/Helpers/OpenSkydiveNative.app
//   4. /Applications/OpenSkydiveNative.app (native/build.sh --install)
//   5. the repository build: native/build/OpenSkydiveNative.app
import { execFile } from "node:child_process";
import { existsSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const HELPER = "OpenSkydiveNative.app";
export const DEFAULT_SOCKET = join(homedir(), ".local/state/openskydive/native.sock");

const here = dirname(fileURLToPath(import.meta.url));
// src/executor/native -> service root (repo root, or <App>/Contents/Resources/service)
const serviceRoot = resolve(here, "../../..");

export function helperCandidates(explicit) {
  if (explicit) return [explicit];
  const list = [];
  const m = /^(.*\.app)\/Contents\/Resources\/service$/.exec(serviceRoot);
  if (m) list.push(join(m[1], "Contents/Helpers", HELPER));
  list.push(join("/Applications/OpenSkydive.app/Contents/Helpers", HELPER));
  list.push(join("/Applications", HELPER));
  list.push(join(serviceRoot, "native/build", HELPER));
  return list;
}

// First candidate that exists, or null.
export function findHelper(explicit, exists = existsSync) {
  if (explicit) return exists(explicit) ? explicit : null;
  return helperCandidates().find((p) => exists(p)) ?? null;
}

// Start the helper hidden and without activating it; resolves when `open` returns.
export function launchHelper(path, run = execFile) {
  return new Promise((ok, fail) => {
    run("/usr/bin/open", ["-g", "-j", "-a", path], { timeout: 10000 }, (err, _out, stderr) => {
      if (err) fail(new Error(`could not launch ${path}: ${(stderr || err.message).toString().trim()}`));
      else ok();
    });
  });
}
