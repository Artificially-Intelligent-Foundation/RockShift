// Memory embeddings: an OpenAI-compatible /embeddings endpoint (the active provider, or an explicit
// agent.embedding), with the embedding model read from config or discovered from /models on first
// use. If none answers, memory falls back to keyword and time recall.
import { resolveApiKey } from "../config.js";

export function embeddingOptions(rt) {
  const cfg = rt?.cfg ?? {};
  const agent = cfg.agent ?? {};
  const explicit = agent.embedding;
  if (explicit && explicit.baseUrl) {
    return {
      baseUrl: String(explicit.baseUrl).replace(/\/+$/, ""),
      model: explicit.model || null,
      apiKey: explicit.apiKey ?? (explicit.apiKeyEnv ? process.env[explicit.apiKeyEnv] : undefined),
    };
  }
  const name = agent.embeddingProvider ?? agent.provider ?? cfg.provider?.name;
  const providers = Array.isArray(cfg.providers) ? cfg.providers : (cfg.provider ? [cfg.provider] : []);
  const p = providers.find((x) => x?.name === name)
    ?? providers.find((x) => x && x.format !== "fthrust" && x.format !== "anthropic")
    ?? cfg.provider;
  if (!p || p.format === "anthropic" || p.format === "fthrust") return null;
  const baseUrl = String(p.baseUrl ?? "").replace(/\/+$/, "");
  if (!baseUrl) return null;
  return {
    baseUrl,
    model: agent.embeddingModel ?? p.embeddingModel ?? null,
    apiKey: resolveApiKey(p),
  };
}

const normalize = (v) => {
  let sum = 0;
  for (const x of v) sum += x * x;
  const len = Math.sqrt(sum) || 1;
  return v.map((x) => x / len);
};

export const cosine = (a, b) => {
  if (!a || !b || a.length !== b.length) return 0;
  let dot = 0;
  for (let i = 0; i < a.length; i++) dot += a[i] * b[i];
  return dot;
};

export class EmbeddingClient {
  constructor(resolve, { fetch: f = fetch, timeoutMs = 2500 } = {}) {
    this.resolve = resolve;
    this.fetch = f;
    this.timeoutMs = timeoutMs;
    this.models = new Map();
    this.failedUntil = 0;
  }

  async model(opts) {
    if (opts.model) return opts.model;
    const key = `${opts.baseUrl}|${opts.apiKey ? "k" : ""}`;
    if (this.models.has(key)) return this.models.get(key);
    try {
      const res = await this.fetch(`${opts.baseUrl}/models`, {
        headers: opts.apiKey ? { authorization: `Bearer ${opts.apiKey}` } : {},
        signal: AbortSignal.timeout(this.timeoutMs),
      });
      if (!res.ok) return null;
      const ids = ((await res.json())?.data ?? []).map((m) => m?.id).filter((id) => typeof id === "string");
      const found = ids.find((id) => /embed|bge|e5-|gte-|nomic|jina|minilm|text-embedding/i.test(id)) ?? null;
      if (found) this.models.set(key, found);
      return found;
    } catch {
      return null;
    }
  }

  /** Embed texts; resolves { model, vectors } or null when no endpoint/model answers. */
  async embed(texts) {
    if (!Array.isArray(texts) || !texts.length || typeof this.resolve !== "function") return null;
    if (Date.now() < this.failedUntil) return null;
    const opts = this.resolve();
    if (!opts?.baseUrl) return null;
    try {
      const model = await this.model(opts);
      if (!model) { this.failedUntil = Date.now() + 30000; return null; }
      const res = await this.fetch(`${opts.baseUrl}/embeddings`, {
        method: "POST",
        headers: { "content-type": "application/json", ...(opts.apiKey ? { authorization: `Bearer ${opts.apiKey}` } : {}) },
        body: JSON.stringify({ model, input: texts }),
        signal: AbortSignal.timeout(this.timeoutMs),
      });
      if (!res.ok) { this.failedUntil = Date.now() + 30000; return null; }
      const json = await res.json();
      const data = Array.isArray(json?.data) ? [...json.data].sort((a, b) => (a?.index ?? 0) - (b?.index ?? 0)) : [];
      const vectors = data.map((d) => d?.embedding).filter(Array.isArray);
      if (vectors.length !== texts.length || !vectors.every((v) => v.length && v.every(Number.isFinite))) {
        this.failedUntil = Date.now() + 30000;
        return null;
      }
      return { model, vectors: vectors.map(normalize) };
    } catch {
      this.failedUntil = Date.now() + 30000;
      return null;
    }
  }
}
