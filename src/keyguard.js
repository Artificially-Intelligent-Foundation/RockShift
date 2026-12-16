// Apps whose account is logged out when they receive synthesized keyboard input. On 2026-12-16 Mac
// WeChat 4.2 forced a "For account security, log in again." logout 0.65 s after the native helper
// posted "你好" and a background Return into the File Transfer chat (unified log: notifications
// cleared at 14:12:39.316, Return posted at 14:12:38.666); the process itself kept running. Getting
// back in needs a confirmation on the phone, so OpenSkydive never types or presses keys in these
// apps. Clicks, scrolls and observe stay allowed: they ran for days without a logout.
const GUARDED = [
  {
    label: "WeChat",
    ids: ["com.tencent.xinwechat"],
    names: ["wechat", "weixin", "微信"],
  },
];

function nameOf(app) {
  const s = String(app ?? "").trim().toLowerCase();
  // "/Applications/WeChat.app" or "WeChat.app" -> "wechat"
  const base = s.split(/[\\/]/).filter(Boolean).pop() ?? "";
  return { raw: s, base: base.replace(/\.(app|exe)$/, "") };
}

// The guarded app `app` names (bundle id, app name or .app path), or null.
export function guardedApp(app) {
  const { raw, base } = nameOf(app);
  return GUARDED.find((g) => g.ids.includes(raw) || g.names.includes(raw) || g.names.includes(base))?.label ?? null;
}

// Steps that post keyboard input: type, and key (which also covers paste shortcuts such as cmd+v).
const isKeyboardStep = (step) => step && typeof step === "object" && ("type" in step || "key" in step);

// Why a plan must not run in `app`, as {i, error}, or null. Checked before any step runs, so a
// refused plan leaves the app exactly as it was.
export function keyboardRefusal(app, steps = []) {
  const label = guardedApp(app);
  if (!label) return null;
  const i = steps.findIndex(isKeyboardStep);
  if (i < 0) return null;
  return {
    i,
    error: `${label} logs the account out when it receives synthesized keyboard input, so OpenSkydive does not ` +
      `type or press keys in ${label} (nothing in this plan ran). Clicks, scrolls and observe still work; ` +
      `ask the user to type and send the text in ${label} themselves.`,
  };
}
