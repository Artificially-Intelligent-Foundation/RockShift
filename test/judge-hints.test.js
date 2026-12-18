// Code-checked facts for the verdict (src/agent/judge-hints.js): a request's date or time typed into a text.
import { test } from "node:test";
import assert from "node:assert/strict";
import { datePhrases, fieldHints } from "../src/agent/judge-hints.js";
import { judgeMessages } from "../src/agent/judge.js";

const SAID = ["Add a reminder 'Call the dentist' for tomorrow at 9 AM."];
// AX lines as observe printed them for Reminders on 2026-12-18.
const TITLE = "\t\t\t\t\t\t\t\t19 text field ID: _NS:31, Value: Call the dentist tomorrow at 9 AM, Secondary Actions: Show Menu";
const DATE = "\t\t\t\t\t\t\t\t\t24 text field ID: RemindersList.QuickBar.ID.Date, Value: Tomorrow, Secondary Actions: Show Menu";
const NAME = "\t\t\t\t\t\t\t\t19 text field ID: _NS:31, Value: Call the dentist, Secondary Actions: Show Menu";
const app = (state) => [{ app: "Reminders", now: { state } }];

test("datePhrases finds days, weekdays, months and clock times", () => {
  assert.deepEqual(datePhrases(SAID), ["tomorrow", "9 am"]);
  assert.deepEqual(datePhrases(["Meet next Friday at 14:30", "or Dec 3rd at noon"]), ["next friday", "14:30", "dec 3rd", "noon"]);
  assert.deepEqual(datePhrases(["Rename the five files to trip-1 to trip-5"]), []);
});

test("a title holding the request's date among other words gets a hint; a date field alone does not", () => {
  const [hint] = fieldHints(SAID, app([TITLE, DATE].join("\n")));
  assert.match(hint, /^Reminders: a text field holds "Call the dentist tomorrow at 9 AM"\. "tomorrow" is typed inside that text/);
  assert.equal(fieldHints(SAID, app([NAME, DATE].join("\n"))).length, 0, "name and date each in its own field");
  assert.equal(fieldHints(["Turn this pie chart into a bar chart."], app(TITLE)).length, 0, "no date in the request");
});

test("the hint reaches the verdict request, and the parts are asked for one per line", () => {
  const texts = judgeMessages(SAID, app(TITLE))[1].content.filter((c) => c.type === "text").map((c) => c.text);
  assert.ok(texts.some((t) => t.startsWith("Checked by code:\nReminders: a text field holds")));
  assert.match(texts.at(-1), /each part of the request on its own line \(each name, each date, each time/);
  assert.ok(!judgeMessages(SAID, app(NAME))[1].content.some((c) => /Checked by code/.test(c.text ?? "")));
});
