// Windows app names as people say them ("剪映", "画图", "Paint"): the Start menu knows them, the helper
// does not (it launches only an image name Windows can find, a path or an AppUserModelID). The Start
// menu entry whose name equals the words, else the first that contains them (never an uninstaller),
// gives an AUMID (Store apps) or, through its shortcut, the program's path.
import { execFile } from "node:child_process";

const PS = `$n = $args[0]
$all = @(Get-StartApps | Where-Object { $_.Name -notmatch '^(卸载|Uninstall)' })
$a = $all | Where-Object { $_.Name -eq $n } | Select-Object -First 1
if (-not $a) { $a = $all | Where-Object { $_.Name -like "*$n*" } | Select-Object -First 1 }
if (-not $a) { return }
if ($a.AppID -match '!') { $a.AppID; return }
$dirs = "$env:APPDATA\\Microsoft\\Windows\\Start Menu\\Programs", "$env:ProgramData\\Microsoft\\Windows\\Start Menu\\Programs"
$lnk = Get-ChildItem $dirs -Recurse -Filter "$($a.Name).lnk" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($lnk) { $t = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk.FullName).TargetPath; if ($t -match '\\.exe$') { $t; return } }
if ($a.AppID -match '^[A-Za-z]:\\\\.*\\.exe$') { $a.AppID }`;

// The AUMID or .exe path of the Start menu app called `name`, or null.
export function findStartApp(name, { run = execFile } = {}) {
  const n = String(name).trim();
  if (!n || /[\\/]|!|\.exe$/i.test(n)) return Promise.resolve(null);
  return new Promise((ok) => run("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", `& { ${PS} } '${n.replaceAll("'", "''")}'`],
    { timeout: 15000, windowsHide: true }, (e, out) => ok(e ? null : String(out).trim().split(/\r?\n/).filter(Boolean).at(-1) ?? null)));
}
