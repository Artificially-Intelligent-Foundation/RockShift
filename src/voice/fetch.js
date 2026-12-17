// Downloads an archive with progress and a sha256 check, then unpacks it with the system tar (bsdtar on
// macOS and on Windows 10 and later, both read .tar.bz2, .tar.gz and .zip). A download goes to a .part
// file first, so an interrupted one never looks installed.
import { createHash } from "node:crypto";
import { createWriteStream, mkdirSync, renameSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { spawn } from "node:child_process";

/**
 * Saves `url` to `dest`. onProgress(received, total) as bytes arrive. `sha256` (hex) or `sha512`
 * (base64, as npm's integrity) is checked; a mismatch rejects and leaves nothing behind.
 */
export async function download(url, dest, { sha256, sha512, onProgress = () => {}, signal } = {}) {
  mkdirSync(dirname(dest), { recursive: true });
  const part = `${dest}.part`;
  const res = await fetch(url, { signal, redirect: "follow" });
  if (!res.ok || !res.body) throw new Error(`download failed: HTTP ${res.status}`);
  const total = Number(res.headers.get("content-length")) || 0;
  const hash = createHash(sha512 ? "sha512" : "sha256");
  const out = createWriteStream(part);
  let received = 0;
  try {
    for await (const chunk of res.body) {
      hash.update(chunk);
      received += chunk.length;
      if (!out.write(chunk)) await new Promise((r) => out.once("drain", r));
      onProgress(received, total);
    }
    await new Promise((resolve, reject) => out.end((e) => (e ? reject(e) : resolve())));
  } catch (e) {
    out.destroy();
    rmSync(part, { force: true });
    throw e;
  }
  const digest = sha512 ? hash.digest("base64") : hash.digest("hex");
  const want = sha512 ?? sha256?.toLowerCase();
  if (want && digest !== want) {
    rmSync(part, { force: true });
    throw new Error(`checksum mismatch: expected ${want}, got ${digest}`);
  }
  renameSync(part, dest);
  return { bytes: received, sha256: digest };
}

/** Unpacks `archive` into `dir` (created); `strip` drops that many leading folders (npm's "package/"). */
export function extract(archive, dir, strip = 0) {
  mkdirSync(dir, { recursive: true });
  return new Promise((resolve, reject) => {
    // Windows: its own bsdtar, not a GNU tar from Git that reads "C:" as a remote host.
    const tar = process.platform === "win32" ? join(process.env.SystemRoot || "C:\\Windows", "System32", "tar.exe") : "tar";
    const p = spawn(tar, ["-xf", archive, "-C", dir, ...(strip ? [`--strip-components=${strip}`] : [])], { stdio: ["ignore", "ignore", "pipe"], windowsHide: true });
    let err = "";
    p.stderr.on("data", (d) => { err += d; });
    p.on("error", reject);
    p.on("close", (code) => (code === 0 ? resolve() : reject(new Error(`unpacking failed: ${err.trim() || `tar exited ${code}`}`))));
  });
}
