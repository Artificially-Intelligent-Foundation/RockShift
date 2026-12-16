import { test } from "node:test";
import assert from "node:assert/strict";
import { fakeLLM, text, call, finish } from "./fake-llm.js";
import { ChatBrain, isThought } from "../src/agent/chat.js";

// The OpenSkydive gateway renames Google's extra_content.google to extra_content.mars: thought
// parts stay out of the answer, and a tool call's signature goes back unchanged on the next turn.
test("thought parts under any extra_content key stay out of the text; call signatures are kept", async () => {
  const sig = { mars: { thought_signature: "c2ln" } };
  const llm = await fakeLLM([[
    { choices: [{ delta: { content: "planning the click", extra_content: { mars: { thought: true } } } }] },
    text("Done."),
    call(0, { id: "c1", type: "function", extra_content: sig, function: { name: "click", arguments: "{}" } }),
    finish("tool_calls"),
  ]]);
  const thoughts = [];
  const r = await new ChatBrain({ name: "fake", baseUrl: llm.url, model: "m" }).turn({ messages: [], tools: [], onThought: (t) => thoughts.push(t) });
  assert.equal(r.text, "Done.");
  assert.deepEqual(thoughts, ["planning the click"]);
  assert.deepEqual(r.toolCalls[0].extra_content, sig);
  assert.equal(isThought({ google: { thought: true } }), true);
  assert.equal(isThought({ mars: { thought_signature: "x" } }), false);
  assert.equal(isThought(undefined), false);
  llm.close();
});
