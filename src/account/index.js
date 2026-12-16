// The optional MarsDataAI account (docs/account.md): sign-in through the website with a loopback
// PKCE callback, the device token, and the hosted model it unlocks. Signed out, every call here is a
// no-op and the service works exactly as before.
import { randomBytes, createHash } from "node:crypto";
import { hostname } from "node:os";
import { AccountStore } from "./store.js";
import { AccountApi, AccountApiError } from "./api.js";

export const CLOUD_PROVIDER = "openskydive-cloud";
const STATE_TTL_MS = 10 * 60_000;
const b64url = (buf) => buf.toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

export class Account {
  // cfg: the service config (cfg.account.{api,file}, cfg.providers); deps (tests): {fetch, now}.
  constructor({ cfg, port = 18790, log = () => {}, deps = {} }) {
    this.cfg = cfg;
    this.port = port;
    this.log = log;
    this.now = deps.now ?? Date.now;
    this.store = new AccountStore(cfg.account.file);
    this.api = new AccountApi(cfg.account.api, deps.fetch);
    this.pending = new Map(); // state -> {verifier, redirect, at}
    this.applyProvider();
  }

  get token() { return this.store.load().token ?? null; }
  redirectUri() { return `http://127.0.0.1:${this.port}/account/callback`; }

  status() {
    const s = this.store.load();
    const a = s.account ?? {};
    return {
      signed_in: !!s.token, email: a.email ?? null, plan: a.plan ?? null, plan_ends_at: a.plan_ends_at ?? null,
      credits: a.credits ?? null, hosted_model: a.gateway ? CLOUD_PROVIDER : null, use_hosted: s.use_hosted !== false,
      memory_sync: !!s.memory_sync, server: this.cfg.account.api,
    };
  }

  // The planner provider while a plan is active and the user keeps "Use hosted model" on (the
  // default once they pay); null otherwise, so the Model settings decide as before.
  hostedProvider() {
    const s = this.store.load();
    if (!s.token || s.use_hosted === false) return null;
    return this.cfg.providers?.some((p) => p.name === CLOUD_PROVIDER) ? CLOUD_PROVIDER : null;
  }

  setUseHosted(enabled) {
    this.store.update({ use_hosted: !!enabled });
    return this.status();
  }

  // Step 1-2 of the sign-in: a URL for the default browser.
  login() {
    for (const [k, v] of this.pending) if (this.now() - v.at > STATE_TTL_MS) this.pending.delete(k);
    const state = b64url(randomBytes(24));
    const verifier = b64url(randomBytes(32));
    const challenge = b64url(createHash("sha256").update(verifier).digest());
    this.pending.set(state, { verifier, redirect: this.redirectUri(), at: this.now() });
    const q = new URLSearchParams({
      state, code_challenge: challenge, code_challenge_method: "S256", redirect_uri: this.redirectUri(), device: hostname().slice(0, 60),
    });
    return { url: `${this.cfg.account.api}/openskydive/connect?${q}`, state };
  }

  // Step 4: the browser came back with ?code&state (or ?error).
  async callback(params) {
    const state = params.get("state");
    const p = state && this.pending.get(state);
    if (!p || this.now() - p.at > STATE_TTL_MS) throw new AccountApiError(400, "bad_state", "This sign-in link expired. Start again from OpenSkydive.");
    this.pending.delete(state);
    if (params.get("error")) throw new AccountApiError(400, params.get("error"), params.get("error_description") ?? "Sign-in was cancelled.");
    const code = params.get("code");
    if (!code) throw new AccountApiError(400, "no_code", "The website sent no sign-in code.");
    const r = await this.api.call("POST", "/api/openskydive/device/token", { body: { code, code_verifier: p.verifier, redirect_uri: p.redirect } });
    if (!r.token) throw new AccountApiError(502, "no_token", "The server answered without a token.");
    this.store.save({ ...this.store.load(), token: r.token, account: r.account ?? null, memory_sent: [] });
    this.applyProvider();
    this.log(`account: signed in as ${r.account?.email ?? "?"} (plan ${r.account?.plan ?? "none"})`);
    return this.status();
  }

  // Re-read the account (plan, credits, gateway). A refused token signs out.
  async refresh() {
    const token = this.token;
    if (!token) return this.status();
    try {
      const r = await this.api.call("GET", "/api/openskydive/me", { token });
      this.store.update({ account: r.account ?? null });
    } catch (e) {
      if (e.status === 401) { this.forget("token refused"); } else throw e;
    }
    this.applyProvider();
    return this.status();
  }

  async logout() {
    const token = this.token;
    if (token) await this.api.call("DELETE", "/api/openskydive/device/token", { token }).catch((e) => this.log(`account: revoke failed: ${e.message}`));
    this.forget("signed out");
    return this.status();
  }

  forget(why) {
    this.store.clear();
    this.applyProvider();
    this.log(`account: ${why}`);
  }

  // The hosted model of an active plan, as the provider "openskydive-cloud" (in memory only; the
  // token never reaches the config file). Removed again when the plan or the sign-in ends.
  applyProvider(cfg = this.cfg) {
    if (!Array.isArray(cfg.providers)) return;
    const s = this.store.load();
    const g = s.token ? s.account?.gateway : null;
    cfg.providers = cfg.providers.filter((p) => p.name !== CLOUD_PROVIDER);
    if (!g?.base_url || !g?.model) return;
    cfg.providers.push({
      name: CLOUD_PROVIDER, baseUrl: g.base_url, model: g.model, convention: g.convention ?? "norm1000", stream: true,
      apiKey: s.token, ...(g.context_tokens && { contextTokens: g.context_tokens }),
    });
  }
}
