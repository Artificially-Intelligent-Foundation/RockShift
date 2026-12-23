// Status messages for retries and provider changes.
export function retryStatus(r) {
  if (r.switched_to) return ["switching", r.switched_to];
  return ["retrying", `${Math.max(1, Math.round(r.wait_ms / 1000))} s`];
}
