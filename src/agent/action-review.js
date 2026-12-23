import { elementLine } from "./tasks.js";

const COMMUNICATION_APP = /(?:^|[.\s])(?:messages|ichat|imessage|mail|outlook|slack|teams|discord|telegram|whatsapp|wechat|qq|signal)(?:$|[.\s])|微信|邮件|郵件/i;
const IMPACT_INTENT = /\b(?:send|email|message|reply|forward|publish|post|share|invite|submit|upload|buy|purchase|pay|transfer|delete|trash)\b|发送|傳送|發送|发布|發布|分享|付款|提交|删除|刪除/i;
const IMPACT_LABEL = /^(?:(?:\d+\s+)?(?:button|link|menu item|checkbox|unknown|image)\s*[:—-]?\s*)?["“']?(?:send(?: now| message| email| invitation)?|reply all|publish|post|share|invite|submit|upload|buy(?: now)?|place order|confirm (?:purchase|payment)|pay(?: now)?|transfer)(?=$|["”'\s:,(])/i;
const IMPACT_ZH = /发送|傳送|發送|发布|發布|分享|付款|提交|下单|下單/;
const DOWNLOAD = /^(?:\d+\s+)?(?:button\s+|link\s+)?["“']?(?:download\b|save (?:file|as)\b|下載|下载)/i;
const SUBMIT_KEY = /(?:^|[+\s])(?:return|enter)(?:$|[+\s])/i;

// Approval applies to the action that commits a change. Drafting and downloading stay local.
export function actionReview(name, args, { latest, instructions = [] } = {}) {
  if (!["click", "drag", "press_key", "type_text"].includes(name)) return "allow";
  const app = String(args.app ?? "");
  const state = latest?.get(app);
  const intent = instructions.some((text) => IMPACT_INTENT.test(text));
  const communication = COMMUNICATION_APP.test(app);
  if (name === "drag") return communication || intent ? "confirm" : "allow";
  if (name === "click") {
    const target = String(elementLine(state, args.element) ?? args.option ?? args.description ?? "").trim();
    if (DOWNLOAD.test(target)) return "allow";
    if (IMPACT_LABEL.test(target) || IMPACT_ZH.test(target)) return "confirm";
    if (!target && (communication || intent)) return "confirm";
    return intent ? "review" : "allow";
  }
  const commits = name === "press_key" ? SUBMIT_KEY.test(args.key ?? "") : /[\r\n]/.test(args.text ?? "");
  if (commits && (communication || intent)) return "confirm";
  return "allow";
}
