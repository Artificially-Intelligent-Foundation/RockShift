// The voice worker: a child process of the service that loads the sherpa-onnx Node addon and one local
// model, and recognises every open stream. A crash in native code ends this process, never the service.
// Messages from the parent (process.send, advanced serialization so audio arrives as a Float32Array):
//   { type: "load", runtime, modelConfig, numThreads }   -> { type: "ready" } | { type: "error", message }
//   { type: "open", sid }  { type: "audio", sid, samples }  { type: "done", sid }  { type: "close", sid }
// Results, in the shape of sherpa-onnx's own websocket server:
//   { type: "result", sid, text, segment, is_final, is_eof }
// A segment ends at the model's endpoint (a pause): is_final true with that segment's text.
import { createRequire } from "node:module";
import { join } from "node:path";

const SAMPLE_RATE = 16000;
let recognizer = null;
const streams = new Map();

function send(msg) { process.send?.(msg); }

function load({ runtime, modelConfig, numThreads = 2 }) {
  const require = createRequire(join(runtime, "node_modules", "openskydive-voice.cjs"));
  const sherpa = require("sherpa-onnx-node");
  recognizer = new sherpa.OnlineRecognizer({
    featConfig: { sampleRate: SAMPLE_RATE, featureDim: 80 },
    modelConfig: { ...modelConfig, numThreads, provider: "cpu", debug: 0 },
    decodingMethod: "greedy_search",
    enableEndpoint: true,
    // A pause of 1 s after speech ends the utterance; 2.4 s of nothing at all ends an empty one.
    rule1MinTrailingSilence: 2.4,
    rule2MinTrailingSilence: 1.0,
    rule3MinUtteranceLength: 20,
  });
}

function step(sid, s, eof = false) {
  while (recognizer.isReady(s.stream)) recognizer.decode(s.stream);
  const text = recognizer.getResult(s.stream).text.trim();
  if (eof) {
    send({ type: "result", sid, text, segment: s.segment, is_final: true, is_eof: true });
    return;
  }
  if (recognizer.isEndpoint(s.stream)) {
    if (text) send({ type: "result", sid, text, segment: s.segment, is_final: true, is_eof: false });
    recognizer.reset(s.stream);
    if (text) s.segment += 1;
    s.last = "";
    return;
  }
  if (text !== s.last) {
    s.last = text;
    send({ type: "result", sid, text, segment: s.segment, is_final: false, is_eof: false });
  }
}

process.on("message", (m) => {
  try {
    switch (m.type) {
      case "load":
        load(m);
        send({ type: "ready" });
        break;
      case "open":
        streams.set(m.sid, { stream: recognizer.createStream(), segment: 0, last: "" });
        break;
      case "audio": {
        const s = streams.get(m.sid);
        if (!s) return;
        s.stream.acceptWaveform({ samples: m.samples, sampleRate: SAMPLE_RATE });
        step(m.sid, s);
        break;
      }
      case "done": {
        const s = streams.get(m.sid);
        if (!s) return;
        // Trailing silence lets the last chunk decode before the stream ends.
        s.stream.acceptWaveform({ samples: new Float32Array(SAMPLE_RATE / 2), sampleRate: SAMPLE_RATE });
        s.stream.inputFinished();
        step(m.sid, s, true);
        streams.delete(m.sid);
        break;
      }
      case "close":
        streams.delete(m.sid);
        break;
    }
  } catch (e) {
    send({ type: "error", sid: m.sid, message: e.message });
  }
});

process.on("disconnect", () => process.exit(0));
