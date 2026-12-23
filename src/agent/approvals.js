import { randomUUID } from 'node:crypto';
import { elementLine } from './tasks.js';

// Each input action requires a separate approval. A stopped or timed-out action is denied.
const READ_ONLY = new Set(['observe', 'wait_for', 'product_docs']);
export class Approvals {
  constructor({ timeoutMs = 120000 } = {}) { this.pending = new Map(); this.timeoutMs = timeoutMs; }

  async gate(run, name, args, signal) {
    if (READ_ONLY.has(name)) return null;
    if (signal?.aborted) return 'the task was stopped';
    const app = String(args.app ?? '').slice(0, 120);
    const target = args.description ?? args.option ?? args.key ?? args.text ?? elementLine(run.latest?.get(app), args.element)
      ?? (Number.isFinite(args.x) && Number.isFinite(args.y) ? `(${args.x}, ${args.y})` : '');
    const summary = typeof args.approval_summary === 'string' ? args.approval_summary.replace(/[\u0000-\u001f\u007f-\u009f\u202a-\u202e\u2066-\u2069]+/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 160) : '';
    const approval = { approval_id: randomUUID(), run_id: run.id, name, app, target: String(target).slice(0, 500), ...(summary && { summary }) };
    const result = await new Promise((resolve) => {
      let finished = false;
      const done = (allow) => {
        if (finished) return;
        finished = true;
        clearTimeout(timer);
        signal?.removeEventListener('abort', abort);
        this.pending.delete(approval.approval_id);
        resolve(allow);
      };
      const abort = () => done(false);
      const timer = setTimeout(() => done(false), this.timeoutMs);
      signal?.addEventListener('abort', abort, { once: true });
      this.pending.set(approval.approval_id, { approval, done });
      if (signal?.aborted) return done(false);
      run.emit({ type: 'approval', ...approval });
    });
    return result ? null : 'the action was not approved';
  }

  answer({ run_id, approval_id, allow }) {
    if (typeof allow !== 'boolean') throw new Error('allow must be true or false');
    const entry = this.pending.get(approval_id);
    if (!entry || entry.approval.run_id !== run_id) return null;
    entry.done(allow);
    return { run_id, approval_id, allow };
  }

  list(runId) { return [...this.pending.values()].map((p) => p.approval).filter((p) => p.run_id === runId); }
}
