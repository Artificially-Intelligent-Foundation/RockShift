// Task-class notes: a few lines added to the planner's system prompt when the request is of a class
// whose background route is not obvious from the screen. Each note names a class of task (a moment
// in a video, a copy from a source, a new document), never an app's task, and is added only when the
// request's words fit that class, so other runs read the prompt they always did.
//
// Why each exists (measured 2026-12-18 with Mars-1.8 Ember, low):
// - video: a planner turn takes 1.5-2 s, so a run that played a movie to stop on a short moment
//   clicked play/pause seven times and always overshot. Paused, a background Right/Left steps one
//   frame and the screenshot shows the paused frame, so the moment is reached by stepping.
// - copy: a run typed a made-up table into a spreadsheet without once looking at the PDF it named.
// - new document: a document app launched with no document opened on an Open panel; the run clicked
//   Cancel four times and never made a document, while cmd+n (File > New) makes one.

const VIDEO = /视频|影片|电影|帧|画面|\b(video|movie|clip|film|footage|frames?|playhead|timeline|scrub)\b/i;
const COPY = /复制|拷贝|抄|转录|导入|\b(copy|transfer|transcribe|import|extract|paste)\b/i;
const NEW_DOC = /新建|新的|\bnew\b(?:\s+[\w-]+){0,2}\s+(?:document|doc|sheet|spreadsheet|workbook|presentation|deck|file|page)s?\b|\bblank\b/i;

export const VIDEO_NOTE = `

Finding a moment in a video: a turn takes seconds, so never play the video to look for the moment, and never toggle play/pause: the moment passes before you see it.
- Keep it paused (pause it first if it plays). In the background, press_key Right steps one frame forward and Left one frame back; repeat steps several frames in one call (at 30 fps, 15 frames is half a second). The paused frame shows on observe's screenshot, with any timecode or frame number it has.
- To find where something first appears, scan forward in jumps shorter than the moment may last: press_key Right with repeat 15, then observe with screenshot; put several such jump-and-observe pairs in one turn. When a screenshot shows the moment, step back with press_key Left (repeat, then single frames) and observe, until the frame before it no longer shows it.
- End on the first frame that shows it, with the video paused.`;

export const COPY_NOTE = `

Copying from a source: observe the source the user names (the file's window, with screenshot true) before you write anything, and enter exactly the values it shows. When a window on the [Screen] line already shows that file, observe that app; open the file only when no window shows it, and never guess its path. Never make up or guess content. After entering a table, observe it and check that every row sits in one row, in the source's column order, under its header.`;

export const NEW_DOC_NOTE = `

Making a new document: a document app with no document open may show an Open panel or a template chooser instead. Press cmd+n for a new document (Cancel only closes the panel). In a template chooser, click a blank template's picture on the screenshot, then its Create button, and observe again: work in the new document's window.`;

// The notes for one request: the user's words of this run (instruction and recent user messages).
export function taskNotes(words, { mod = "cmd" } = {}) {
  const text = [].concat(words).filter((w) => typeof w === "string").join("\n");
  let out = "";
  if (VIDEO.test(text)) out += VIDEO_NOTE;
  if (COPY.test(text)) out += COPY_NOTE;
  if (NEW_DOC.test(text)) out += NEW_DOC_NOTE.replace("cmd+n", `${mod}+n`);
  return out;
}
