// Request lanes for the Runtime. Requests on one app (one lane key) run one after another;
// requests on different apps run at the same time. An exclusive request (key null: drawing with
// the real mouse, a backend whose calls cannot overlap, a request that names no app) waits until
// every lane is idle and holds later requests back until it ends.
// Order is first come, first served: a request never overtakes an earlier one it conflicts with.
export class Lanes {
  constructor() {
    this.waiting = [];
    this.keys = new Map(); // running key -> count (one per key, or the exclusive request's null)
  }

  // key: the lane (a string), or null for an exclusive request. Settles with fn's result.
  run(key, fn) {
    return new Promise((resolve, reject) => {
      this.waiting.push({ key: key ?? null, fn, resolve, reject });
      this.pump();
    });
  }

  // What runs and what waits, for status and tests.
  snapshot() { return { running: [...this.keys.keys()], waiting: this.waiting.map((e) => e.key) }; }

  pump() {
    const held = new Set(); // keys of earlier waiting requests: later ones on them keep their turn
    const keep = [];
    for (const e of this.waiting) {
      if (this.keys.has(null) || held.has(null)) { keep.push(e); continue; }
      const free = e.key === null ? this.keys.size === 0 : !this.keys.has(e.key) && !held.has(e.key);
      if (free) this.start(e);
      else { held.add(e.key); keep.push(e); }
    }
    this.waiting = keep;
  }

  // The lane is free again before the caller hears the result.
  start(e) {
    this.keys.set(e.key, (this.keys.get(e.key) ?? 0) + 1);
    const done = () => {
      const n = this.keys.get(e.key) - 1;
      if (n) this.keys.set(e.key, n);
      else this.keys.delete(e.key);
      this.pump();
    };
    Promise.resolve().then(e.fn).then((v) => { done(); e.resolve(v); }, (err) => { done(); e.reject(err); });
  }
}
