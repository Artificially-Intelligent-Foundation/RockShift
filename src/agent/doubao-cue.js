// The spoken start signal of a Doubao realtime turn (doubao.js). Seed-Realtime starts a reply only on speech:
// a user text item (conversation.item.create) is kept as history but answers nothing, and the API has no
// response.create (it is refused as an unknown event; both measured 2026-12-20). So the task travels as text in
// the session instructions, and a short phrase spoken by the system voice starts the reply. The clip is made
// once per process with the platform's own speech synthesizer (no recording ships with OpenSkydive):
//   macOS    `say` (Tingting when installed, else the default voice) and `afconvert` to 16 kHz mono s16le
//   Windows  System.Speech through PowerShell, written straight as 16 kHz mono 16-bit WAV
// A provider may name its own clip instead: `"cue": "/path/to/clip.wav"` (16 kHz mono 16-bit PCM WAV).
import { execFile } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { promisify } from "node:util";

const run = promisify(execFile);
export const CUE_ZH = "请继续。";
export const CUE_EN = "Please continue.";
let cached = null;

// The PCM samples of a RIFF WAV file (the bytes after its data chunk header).
export function wavPcm(buf) {
  for (let i = 12; i + 8 <= buf.length;) {
    const id = buf.toString("ascii", i, i + 4);
    const size = buf.readUInt32LE(i + 4);
    if (id === "data") return buf.subarray(i + 8, i + 8 + size);
    i += 8 + size + (size & 1);
  }
  throw new Error("not a WAV file: no data chunk");
}

async function synthesize(platform) {
  const dir = mkdtempSync(join(tmpdir(), "osd-cue-"));
  const wav = join(dir, "cue.wav");
  try {
    if (platform === "darwin") {
      const aiff = join(dir, "cue.aiff");
      await run("say", ["-v", "Tingting", "-o", aiff, CUE_ZH]).catch(() => run("say", ["-o", aiff, CUE_EN]));
      await run("afconvert", ["-f", "WAVE", "-d", "LEI16@16000", "-c", "1", aiff, wav]);
    } else if (platform === "win32") {
      const ps = "Add-Type -AssemblyName System.Speech; $s = New-Object System.Speech.Synthesis.SpeechSynthesizer; " +
        "$f = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(16000, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono); " +
        `$t = '${CUE_EN}'; try { $s.SelectVoiceByHints('NotSet', 'NotSet', 0, [Globalization.CultureInfo]'zh-CN'); if ($s.Voice.Culture.Name -eq 'zh-CN') { $t = '${CUE_ZH}' } } catch {}; ` +
        `$s.SetOutputToWaveFile('${wav}', $f); $s.Speak($t); $s.Dispose()`;
      await run("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", ps], { windowsHide: true });
    } else {
      throw new Error(`no speech synthesizer on ${platform}; set "cue" on the provider to a 16 kHz mono WAV`);
    }
    return wavPcm(readFileSync(wav));
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

// 16 kHz mono s16le samples of the start signal: the provider's own clip, else one made by the system voice.
export function cuePcm({ file, platform = process.platform } = {}) {
  if (file) return Promise.resolve().then(() => wavPcm(readFileSync(file)));
  cached ??= synthesize(platform).catch((e) => { cached = null; throw new Error(`doubao: no start signal: ${e.message}`); });
  return cached;
}
