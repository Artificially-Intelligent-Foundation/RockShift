// Optional System One decision service. Its result can only add human review, never grant permission.
const PRESETS = {
  typesafe: { url: 'https://api.typesafe.ai/v1/systemone', model: 'jev-latest', key: 'TYPESAFE_API_KEY' },
  liquid: { url: 'https://api.liquid.ai/decisions/v1/systemone', model: 'd1.2', key: 'LIQUID_API_KEY' },
  custom: { url: '', model: '', key: 'DECISION_API_KEY' },
};

export function decisionConfig(raw = {}) {
  if (raw.enabled !== true) return null;
  const preset = PRESETS[raw.provider ?? 'typesafe'];
  if (!preset) throw new Error('unknown decision provider');
  const endpoint = new URL(raw.url || preset.url);
  if (endpoint.username || endpoint.password || endpoint.search || endpoint.hash) throw new Error('decision URL must not contain credentials, query, or fragment');
  const local = ['localhost', '127.0.0.1', '[::1]'].includes(endpoint.hostname);
  if (endpoint.protocol !== 'https:' && !(endpoint.protocol === 'http:' && local)) throw new Error('decision URL must use HTTPS or local HTTP');
  const model = String(raw.model || preset.model).trim();
  if (!model) throw new Error('decision model is required');
  return { url: endpoint.href, model, apiKeyEnv: raw.apiKeyEnv || preset.key, storedKeyEnv: `OPENSKYDIVE_KEY_DECISION_${String(raw.provider ?? "typesafe").toUpperCase()}`, threshold: 0.5 };
}

// No typed text, screen contents, screenshots, or API credentials are put in the request body.
export async function decisionReview(config, { instruction, name, app }, { fetcher = fetch, env = process.env, signal } = {}) {
  if (!config) return { review: false, reason: 'disabled' };
  try {
    const key = env[config.apiKeyEnv] || env[config.storedKeyEnv];
    if (!key) throw new Error('decision API key is missing');
    const timeout = AbortSignal.timeout(3000);
    const response = await fetcher(config.url, {
      method: 'POST', redirect: 'error', signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
      headers: { 'content-type': 'application/json', authorization: `Bearer ${key}` },
      body: JSON.stringify({ model: config.model,
        state: { user_request: String(instruction ?? '').slice(0, 1000), action: String(name ?? '').slice(0, 80), app: String(app ?? '').slice(0, 120) },
      // SystemOne can answer up to ten questions about one state in a request. Keep the
      // safety checks together so they share one round trip and one consistent action context.
      questions: {
        review: { type: 'noul', instructions: 'Could this action send or share information, make a purchase, change permissions, delete data, or otherwise require the user to review it before it happens? If uncertain, answer yes.' },
        external_effect: { type: 'noul', instructions: 'Will this action communicate with another person or service, publish or share content, submit a form, or make a commitment on the user’s behalf? Answer yes only when the action itself performs the external effect.' },
        destructive_effect: { type: 'noul', instructions: 'Could this action delete or overwrite user data, change security or privacy settings, or make a purchase? If uncertain, answer yes.' },
      },
      }),
    });
    if (!response.ok) throw new Error(`decision service HTTP ${response.status}`);
    const body = await response.json();
    const names = ['review', 'external_effect', 'destructive_effect'];
    const probabilities = names.map((name) => body?.answers?.[name]?.noul);
    if (probabilities.some((p) => typeof p !== 'number' || !Number.isFinite(p) || p < 0 || p > 1)) throw new Error('invalid decision answer');
    // A positive answer from any question can add a confirmation. It can never remove one
    // required by the local policy or a caller's explicit approval mode.
    const probability = Math.max(...probabilities);
    return { review: probabilities.some((p) => p >= config.threshold), reason: 'decision', probability, checks: names.length };
  } catch {
    return { review: true, reason: 'decision unavailable' };
  }
}
