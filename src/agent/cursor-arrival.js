import { randomUUID } from "node:crypto";

// Cursor arrival affects pacing only. Rendering failure must never hold an action
// indefinitely or let an acknowledgment from another run release a waiting step.
export class CursorArrival {
  constructor(timeoutMs = 520) {
    this.timeoutMs = timeoutMs;
    this.pending = new Map();
  }

  wait(runID, signal) {
    const id = randomUUID();
    const done = new Promise((resolve) => {
      const finish = () => {
        if (!this.pending.delete(id)) return;
        clearTimeout(timer);
        signal?.removeEventListener("abort", finish);
        resolve();
      };
      const timer = setTimeout(finish, this.timeoutMs);
      this.pending.set(id, { runID, finish });
      signal?.addEventListener("abort", finish, { once: true });
      if (signal?.aborted) finish();
    });
    return { id, done };
  }

  arrive(runID, id) {
    const pending = this.pending.get(id);
    if (pending?.runID !== runID || !pending) return false;
    pending.finish();
    return true;
  }
}
