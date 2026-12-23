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
| Any other planner (hosted, local, Claude, an attached MCP agent), or no run | The listener (`src/agent/listener.js`), a Gemini Live session for the whole voice session | It calls `start_task`, `steer_task` or `stop_task` on the run manager, or `not_for_me` for talk to other people, thinking aloud and filler, which changes nothing. It writes what it sends in the language spoken. |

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
- `{type:"ignored"}`: the last words were not for the agent (the bar shows them as not for it).
- `{type:"error", error, code?}`: with a code, one dispatch was refused (for example `permission`) and voice goes on.
  Without a code, the session ends.
- `{type:"end"}` after `"Done"`, once the last words are acted on.

## Measured (gemini-3.1-flash-live-preview)

Voice bench, 2026-12-19: 19 lines in 5 scenarios, 3 runs each. Two voices were used: macOS `say` and a neural TTS
voice (Breeze TTS 2). Each voice was used clean, and also played through a Studio Display XDR speaker and recorded
through its microphone. The room versions peak near -32 dBFS.

| Set | Correct | Language kept | Median, end of speech to dispatch | Max |
|---|---|---|---|---|
| say, clean | 57/57 | 30/30 | 1.18 s | 1.44 s |
| neural TTS, clean | 57/57 | 30/30 | 1.33 s | 2.20 s |
| say, room | 57/57 | 30/30 | 1.01 s | 1.79 s |
| neural TTS, room | 56/57 | 30/30 | 0.99 s | 1.31 s |

- **The miss:** a two-syllable "停一下" was heard as "线" in one run of three.
- **Gain:** before the service's automatic gain (`src/voice/gain.js`), the room sets scored 47/57 and 42/57. Live's
  voice activity detection never fired on most of the quiet lines, and some quiet Chinese was transcribed as
  Japanese or Korean.
- **Not for me:** before the `not_for_me` tool, the first remark of a session to another person was sometimes taken
  as a task.
- **Translation:** before the no-translation rule and its guard, 2 of 120 Chinese lines were sent in English.
- **End-of-speech pause:** set to 500 ms (`SILENCE_MS`). Live's default measured about 1.2 s.
- **Planner barge-in:** Live cancelled the running tool call 464 to 615 ms after the audio started, about 250 ms
  after the first word. The next turn read the answer to the speech at once.
- **End to end with Calculator:** a room recording of "Open Calculator and compute twelve times eight" started a run
  through the listener. A room recording of "Make it seven times eight instead", said while the run worked, went into
  the planner's own session, and the run answered 56.

## Test material and the voice bench

`bench/voice/` measures the listener on spoken scenarios (`corpus.json`: English and Chinese lines with the
action each should cause, talk to other people included):

1. `node bench/voice/make.js --out <dir>` speaks every line with macOS `say`. `--tts-cmd "<command> {text} {out}
   {lang}"` adds another TTS voice. `--record "<microphone name>"` plays each line through the speakers and records
   it through that microphone, so the set also has a version with a real room.
2. `node bench/voice/run.js <dir> [--reps 3]` streams each scenario in real time into `/agent/audio` on an
   in-process server with a fake run manager. Gemini Live decides, and nothing touches the desktop. It prints, per
   set, the lines handled right, whether dispatches kept the spoken language, and the latency from the end of
   speech to dispatch. It exits non-zero on any miss.

## Limits

- Live sessions end after about ten minutes, or on a network error. The listener opens a new one and gives up after
  three failures in a row. The planner's session lasts as long as its run.
- Live input transcription spaces Chinese out character by character; the service joins it again.
