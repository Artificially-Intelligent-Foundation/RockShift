// Local voice input models: the sherpa-onnx runtime that runs them (its Node addon, from npm: the JS
// wrapper plus this platform's native package) and the built-in model catalog. Every archive is pinned
// by URL and checksum. The runtime runs inside the service's voice worker, so recognition stays on
// 127.0.0.1 and nothing listens on the network. A model folder is recognised by its files, so a user's
// own sherpa-onnx streaming model works too.
import { readdirSync, statSync } from "node:fs";
import { join } from "node:path";

const RELEASE = "https://github.com/k2-fsa/sherpa-onnx/releases/download";
const NPM = "https://registry.npmjs.org";
export const RUNTIME_VERSION = "2.0.4";

const PACKAGES = {
  "sherpa-onnx-node": { size: 75280, sha512: "VAwp1vsgjFH7k9OyLiAldKujzEGW7fUqXxBLgYfxIA4nQoJL5sHbpuMA+xfT0bo6XIIlOMPQUMTHaVR96++BhA==" },
  "sherpa-onnx-darwin-arm64": { size: 36968201, sha512: "s4NckU2HXB+cdWVELMnSGcTEzPUXB4lHGipESIuCWnUdsLWE68YmGuxczykgaWqci5uHFp2Szd19YRcjsSAv4Q==" },
  "sherpa-onnx-darwin-x64": { size: 40578989, sha512: "5xy7EAeHETMxumpvH9XVNCu6ObK9SuSdqgYUoU73Ov3POAh7VM0axUGjPrfenRrdfkoomcs2jaTg48NvHama1Q==" },
  "sherpa-onnx-win-x64": { size: 24531005, sha512: "Lf1A2KpglbuiGpGDZYmZmsCmo52VzpKJD/3UU2ZGbva1vx2SdrOy6regSTJEJ5+qLS+eyJTYZ6O78gwWNFPR3g==" },
};

/** The npm packages that make up the runtime here (wrapper first), or null on a platform without one. */
export function runtimeFor(platform = process.platform, arch = process.arch) {
  const native = `sherpa-onnx-${platform === "win32" ? "win" : platform}-${arch}`;
  if (!PACKAGES[native]) return null;
  const pkgs = ["sherpa-onnx-node", native].map((name) => ({ name, url: `${NPM}/${name}/-/${name}-${RUNTIME_VERSION}.tgz`, ...PACKAGES[name] }));
  return { id: `sherpa-onnx-${RUNTIME_VERSION}`, packages: pkgs, size: pkgs.reduce((n, p) => n + p.size, 0) };
}

/** Built-in models: streaming, so the field fills in while the user talks. `detail` may bold words with **…** (both apps render it); `brand` names the maker's mark the apps show (app resources Brands/<brand>.png). */
export const MODELS = [
  { id: "x-asr-zh-en", name: "X-ASR Chinese–English", languages: ["zh", "en"], punctuation: true, recommended: true, accuracy: 4, speed: 5, brand: "k2-fsa",
    detail: "**Streams as you talk** in Chinese and English mixed, **with punctuation**; int8, 160 ms chunks",
    url: `${RELEASE}/asr-models/sherpa-onnx-x-asr-160ms-streaming-zipformer-transducer-zh-en-punct-int8-2026-06-05.tar.bz2`,
    size: 133898007, sha256: "8a6fca056e1a342546edd78be4d50274e2c01898e7b8ae8fc336f6410319c399" },
  { id: "zipformer-zh-14m", name: "Zipformer Chinese 14M", languages: ["zh"], punctuation: false, accuracy: 3, speed: 5, brand: "k2-fsa",
    detail: "**Small and fast**, for slower Macs and PCs; Chinese only",
    url: `${RELEASE}/asr-models/sherpa-onnx-streaming-zipformer-zh-14M-2023-02-23.tar.bz2`,
    size: 74004050, sha256: "2cbd71b640d9c37d3784f29367333a4577b0398b62e9deeed418170b081cba8b" },
];

/** Files under `dir` (and its subfolders, two levels down), as full paths. */
function files(dir, depth = 2) {
  let out = [];
  let names = [];
  try { names = readdirSync(dir); } catch { return out; }
  for (const n of names) {
    const p = join(dir, n);
    let s;
    try { s = statSync(p); } catch { continue; }
    if (s.isDirectory()) { if (depth > 0 && n !== "test_wavs") out = out.concat(files(p, depth - 1)); } else out.push(p);
  }
  return out;
}

/** The int8 file when there is one (smaller, as accurate for streaming), else the float file. */
function pick(all, part) {
  const hits = all.filter((f) => new RegExp(`(^|[\\\\/])${part}[^\\\\/]*\\.onnx$`).test(f));
  return hits.find((f) => /int8/.test(f)) ?? hits[0] ?? null;
}

/**
 * The recognizer's modelConfig for the model in `dir`: a transducer (encoder, decoder, joiner), a
 * streaming paraformer (encoder, decoder) or a zipformer2 CTC model (model.onnx), each with tokens.txt.
 * Null when the folder holds none of these.
 */
export function detectModel(dir) {
  const all = files(dir);
  const tokens = all.find((f) => /(^|[\\/])tokens\.txt$/.test(f));
  if (!tokens) return null;
  const encoder = pick(all, "encoder"), decoder = pick(all, "decoder"), joiner = pick(all, "joiner");
  if (encoder && decoder && joiner) return { kind: "transducer", modelConfig: { transducer: { encoder, decoder, joiner }, tokens } };
  if (encoder && decoder) return { kind: "paraformer", modelConfig: { paraformer: { encoder, decoder }, tokens } };
  const model = pick(all, "model");
  if (model) return { kind: "ctc", modelConfig: { zipformer2Ctc: { model }, tokens } };
  return null;
}
