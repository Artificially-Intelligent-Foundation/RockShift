# Realtime audio: the microphone straight to the agent

Route A of voice input. The usual voice path recognizes speech first (Apple, Doubao, Mars Voice or a local model),
asks `POST /agent/intent` whether the words are meant for the agent, then posts them as a task or a steer. Realtime
audio skips both steps. The microphone streams raw PCM to the service, and Gemini Live hears it directly and acts.

Turn it on in Settings > Voice > Realtime audio, or pick "Realtime audio · Gemini Live" in the command bar's Voice
menu. It uses the Gemini API key of Settings > Model > Live video: the `"realtime": "gemini-live"` provider in
config.json, else `GEMINI_API_KEY`. While voice input is on, the audio goes to Google.

## Where the audio goes

| The agent executing | Who hears the audio | What happens |
|---|---|---|
| The Gemini Live planner (Live video on), while a run works | The planner's own Live session (`RealtimeBrain.sendAudio`) | The planner hears the user and changes course in its next generation. Speech while its tool calls run makes Live cancel them; the steps still running are aborted and the answer to the speech becomes the next turn. |
| Any other planner (hosted, local, Claude, an attached MCP agent), or no run | The listener (`src/agent/listener.js`), a Gemini Live session for the whole voice session | It calls `start_task`, `steer_task` or `stop_task` on the run manager. Talk to other people and filler words call nothing. |

The target is picked when speech starts, never in mid-utterance. The words a planner heard join the run's words and
its thread (kind `voice`). The model does not get them again as text.

## Protocol

`WS /agent/audio[?ptt=1]` on the service port. Browsers are refused (any `Origin` header).

App to service:

- Binary frames: PCM16 LE, 16 kHz mono, 20 to 40 ms each. The app sends 40 ms.
- `{"type":"context","context":{...}}`: what was under the pointer, as for `POST /agent`.
- `"Done"`: the take ended.
- `ptt=1` (push-to-talk) tells the listener that everything said is meant for the agent.

Service to app:

- `{type:"ready"}` once the listener's session is up. Audio sent before that is buffered, up to 5 s.
- `{type:"route", route:"brain"|"listener"}`
- `{type:"transcript", text, final}`: Live's input transcription. It is for display only and nothing waits for it.
- `{type:"dispatch", action:"start"|"continue"|"steer"|"stop", text?, run_id?}`. A start or continue is followed by
  `{type:"started", run_id}`, so the command bar shows the run as if it had been typed.
- `{type:"error", error, code?}`: with a code, one dispatch was refused (for example `permission`) and voice goes on.
  Without a code, the session ends.
- `{type:"end"}` after `"Done"`, once the last words are acted on.

## Measured (2026-12-18, gemini-3.1-flash-live-preview, synthesized speech)

- Listener, end of speech to dispatch: 0.6 to 1.3 s, with the end-of-speech pause set to 500 ms (`SILENCE_MS`).
  Live's default pause measured about 1.2 s.
- In eight utterances, four English and four Chinese, every task, correction and stop was dispatched correctly. Both
  remarks to another person ("Hey honey…", "老婆，今天晚上…") called nothing.
- Planner barge-in: Live cancelled the running tool call 615 ms after the audio started, about 250 ms after the
  first word. The next turn read the answer to the speech at once.
- End to end on this service with Calculator: "Open Calculator and compute twelve times eight" started a run. Said
  while it worked, "Make it seven times eight instead" went into the planner's session, and the run typed `7*8=` and
  answered 56.

## Limits

- Live sessions end after about ten minutes, or on a network error. The listener opens a new one and gives up after
  three failures in a row. The planner's session lasts as long as its run.
- Live input transcription spaces Chinese out character by character; the service joins it again.
