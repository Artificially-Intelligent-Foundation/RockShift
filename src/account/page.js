// The page the browser shows on its return from the website's sign-in (GET /account/callback).
// It follows the website's connect card (marsdata.ai/openskydive/connect): a 430 px column, the app icon,
// a 24 px rounded card, a pill for the account and a 48 px pill button. English, Simplified or Traditional
// Chinese from the browser's Accept-Language.
import { ICON_PNG } from "./icon.js";

const COPY = {
  en: {
    okTitle: "OpenSkydive is connected", failTitle: "Sign-in did not finish",
    okBody: "You can close this tab and return to OpenSkydive.", failBody: "Return to OpenSkydive and try again.",
    signedIn: "Signed in as", button: "Open OpenSkydive",
  },
  "zh-Hans": {
    okTitle: "OpenSkydive 已连接", failTitle: "登录未完成",
    okBody: "可以关闭此页，回到 OpenSkydive。", failBody: "请回到 OpenSkydive 重试。",
    signedIn: "已登录", button: "打开 OpenSkydive",
  },
  "zh-Hant": {
    okTitle: "OpenSkydive 已連線", failTitle: "登入未完成",
    okBody: "可以關閉此頁，回到 OpenSkydive。", failBody: "請回到 OpenSkydive 重試。",
    signedIn: "已登入", button: "開啟 OpenSkydive",
  },
};

export function pageLanguage(acceptLanguage = "") {
  const first = String(acceptLanguage).split(",")[0].trim().toLowerCase();
  if (!first.startsWith("zh")) return "en";
  return /hant|-tw|-hk|-mo/.test(first) ? "zh-Hant" : "zh-Hans";
}

const escape = (s) => String(s).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);

const STYLE = `:root{--canvas:#fff;--control:#f2f2f7;--pill:#fff;--text:#171719;--muted:#6e6e73;--ok:#34c759;--fail:#ff3b30}
@media(prefers-color-scheme:dark){:root{--canvas:#000;--control:#1c1c1e;--pill:#2c2c2e;--text:#f2f2f7;--muted:#aeaeb2;--ok:#30d158;--fail:#ff453a}}
*{box-sizing:border-box}body{margin:0;background:var(--canvas);color:var(--text);
font:16px/23px -apple-system,BlinkMacSystemFont,"SF Pro Text","PingFang SC","PingFang TC",system-ui,sans-serif;-webkit-font-smoothing:antialiased}
main{max-width:430px;min-height:100dvh;margin:0 auto;padding:24px;display:flex;flex-direction:column;justify-content:center;gap:24px}
.brand{display:flex;align-items:center;gap:14px}
.brand img{width:56px;height:56px;border-radius:13px;box-shadow:0 4px 14px rgba(0,0,0,.18)}
.brand span{font-size:14px;font-weight:600;letter-spacing:.04em;text-transform:uppercase;color:var(--muted)}
.card{display:flex;flex-direction:column;gap:16px;padding:24px;border-radius:24px;background:var(--control)}
h1{margin:0;font-size:24px;line-height:32px;font-weight:700}
p{margin:0;color:var(--muted)}
.pill{align-self:flex-start;display:inline-flex;align-items:center;gap:8px;max-width:100%;min-height:36px;padding:6px 14px;
border-radius:999px;background:var(--pill);font-size:14px;line-height:20px;color:var(--text);overflow-wrap:anywhere}
.pill i{flex:none;width:8px;height:8px;border-radius:50%;background:var(--ok)}.pill.fail{border-radius:18px}.pill.fail i{background:var(--fail)}
.button{display:flex;align-items:center;justify-content:center;min-height:48px;margin-top:8px;padding:0 20px;border-radius:999px;
background:var(--text);color:var(--canvas);font-size:16px;font-weight:600;text-decoration:none}
.button:active{opacity:.8}`;

/** The callback page: `ok` after a finished sign-in, with `email` when the account has one; else `message`. */
export function callbackPage({ ok, email = "", message = "", acceptLanguage = "" }) {
  const lang = pageLanguage(acceptLanguage);
  const c = COPY[lang];
  const pill = ok
    ? `<span class="pill"><i></i>${email ? `${c.signedIn} ${escape(email)}` : c.signedIn}</span>`
    : message ? `<span class="pill fail"><i></i>${escape(message)}</span>` : "";
  return `<!DOCTYPE html><html lang="${lang}"><head><meta charset="utf-8"><title>OpenSkydive</title>
<meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light dark">
<link rel="icon" href="${ICON_PNG}"><style>${STYLE}</style></head><body><main>
<div class="brand"><img src="${ICON_PNG}" alt="" width="56" height="56"><span>OpenSkydive</span></div>
<section class="card"><h1>${ok ? c.okTitle : c.failTitle}</h1>${pill}<p>${ok ? c.okBody : c.failBody}</p>
<a class="button" href="openskydive://settings">${c.button}</a></section>
</main></body></html>`;
}
