import { tokens } from './projection.js';

export const COMPACTION_PROMPT = `Summarize the conversation for an assistant continuing the same task. Use these sections:
Goal and instructions
Completed work and results
Current state and exact values
Decisions, constraints, and user preferences
Remaining work and next step
Preserve exact names, paths, numbers, errors, and unresolved questions. Do not invent details. Be concise.`;

// Keep the newest complete assistant/tool exchange. Do not drop history unless a summary succeeds.
export async function compactContext(thread, brain, system, limits, signal) {
  if (thread.observing || thread.pending) return false;
  if (thread.unobservedTokens() + tokens(system + thread.memoryBlock()) < limits.context * 0.8) return false;
  const from = thread.observedUntil;
  let cut = -1;
  for (let i = thread.log.length - 1; i > from; i--) {
    const m = thread.log[i];
    if (m.role === 'assistant' && m.tool_calls?.length) { cut = i; break; }
    if (m.role === 'user' && typeof m.content === 'string') { cut = i; break; }
  }
  if (cut <= from) return false;
  const base = thread.observations;
  const transcript = thread.log.slice(from, cut).map(m => JSON.stringify({ role: m.role, content: typeof m.content === 'string' ? m.content : '[image omitted]', ...(m.tool_calls ? { tool_calls: m.tool_calls } : {}), ...(m.tool_call_id ? { tool_call_id: m.tool_call_id } : {}) })).join('\n');
  const result = await brain.turn({ messages: [{ role: 'system', content: COMPACTION_PROMPT }, { role: 'user', content: `Existing summary:\n${base || '(none)'}\n\nConversation:\n${transcript}` }], tools: [], toolChoice: 'none', signal });
  const summary = result?.text?.trim();
  if (!summary || !/goal and instructions/i.test(summary) || !/remaining work and next step/i.test(summary) || signal?.aborted || thread.observedUntil !== from || thread.observations !== base) return false;
  thread.pending = { from, cut, base, observations: summary, currentTask: '' };
  return thread.activate();
}
