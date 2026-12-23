// Report planner failures without changing providers.
import { isCloud } from '../legacy-provider.js';
import { LIVE_NAMES, isLocal } from '../status.js';
import { failureKind } from './failure.js';
export { failureKind, quotaGone } from './failure.js';

const label = (p) => String(LIVE_NAMES[p?.realtime] || p?.model || p?.name || 'model');

export class CloudFallback {
  constructor({ provider }) {
    this.provider = provider;
    this.failed = null;
    this.used = null;
  }

  take(error, run) {
    const p = this.provider;
    const reason = failureKind(error, [p?.name, p?.model], { local: !!p && isLocal(p) });
    this.failed = { reason, from: label(p), ...(isCloud(p?.name) && { hosted: true }) };
    run.code = 'model_failed';
    run.rt.log?.(`agent ${run.id} ${p?.name} failed (${reason})`);
    return false;
  }

  final() { return this.failed ? { fallback: this.failed } : {}; }
}
