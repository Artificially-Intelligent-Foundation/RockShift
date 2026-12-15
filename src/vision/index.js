// Vision: grounding (where is X?) and checks (is Y true?) on one frame, through a Provider.
import { Provider } from "./provider.js";
import { imageSize, locatePrompt, LOCATE_SYSTEM, parsePair, toPixels, parseYes } from "./grounding.js";

export class Vision {
  constructor(providerCfg) {
    this.provider = new Provider(providerCfg);
  }

  frame(buf) {
    const size = imageSize(buf);
    if (!size) throw new Error("frame is neither PNG nor JPEG");
    return { bytes: buf, mime: size.mime, size };
  }

  // Centre of the described element in frame pixels, or point null. Streaming providers stop
  // as soon as a labelled coordinate pair is complete.
  async locate(buf, description) {
    const image = this.frame(buf);
    const conv = this.provider.convention;
    const r = await this.provider.ask(image, locatePrompt(description, conv, image.size), {
      system: LOCATE_SYSTEM,
      done: (text) => parsePair(text, false) !== null,
    });
    const point = toPixels(parsePair(r.text, true), conv, image.size);
    return { point, raw: r.text, ms: r.ms, firstTokenMs: r.firstTokenMs, aborted: r.aborted };
  }

  // Several targets on the same frame, in parallel (the server can reuse the image prefix).
  locateMany(buf, descriptions) {
    return Promise.all(descriptions.map((d) => this.locate(buf, d)));
  }

  async check(buf, question) {
    const image = this.frame(buf);
    const r = await this.provider.ask(image, `${question}\nAnswer only "yes" or "no".`, {
      done: (text) => /\b(yes|no)\b|是|否/i.test(text),
    });
    return { yes: parseYes(r.text), raw: r.text, ms: r.ms };
  }
}
