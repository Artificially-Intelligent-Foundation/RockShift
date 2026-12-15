// Concept G "Split Ring": a thick ring cut into two half rings on a black tile, each half running
// white, peach, orange and a red glow on its inner edge. The centre is a white disc with a dark check
// (founder 2026-12-16); older references had a white rounded pointer there.
// Vector redraw of the founder's raster reference (2026-12-15); the geometry and colours come from
// ring-data.js, which fit-ring.js measures from design/reference/g-split-ring.png.
import { f } from './mark.js';
import { TILE_W, R, GAP, INNER, COLOURS, POINTER, CHECK } from './ring-data.js';

/** Mark scale that puts the reference tile on the 824 px icon tile (iconSvg multiplies by 0.86). */
export const SPLIT_RING_SCALE = 824 / TILE_W / 0.86;

const xy = (r, deg) => [r * Math.cos((deg * Math.PI) / 180), r * Math.sin((deg * Math.PI) / 180)];
const inner = (deg) => INNER[Math.round(((deg % 180) + 180) % 180) % 180];

/** Closed Catmull-Rom spline through `pts` as cubic Béziers. */
function spline(pts) {
  const n = pts.length;
  let d = `M${f(pts[0][0])} ${f(pts[0][1])}`;
  for (let i = 0; i < n; i++) {
    const [p0, p1, p2, p3] = [pts[(i + n - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]];
    const c1 = [p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6];
    const c2 = [p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6];
    d += ` C${f(c1[0])} ${f(c1[1])} ${f(c2[0])} ${f(c2[1])} ${f(p2[0])} ${f(p2[1])}`;
  }
  return `${d} Z`;
}

/** The ring outline (outer circle and inner contour) for an even-odd fill. */
function ringPath() {
  const circle = `M${R} 0 A${R} ${R} 0 1 1 ${-R} 0 A${R} ${R} 0 1 1 ${R} 0 Z`;
  const pts = [];
  for (let a = 0; a < 360; a++) pts.push(xy(inner(a), a));
  return `${circle} ${spline(pts)}`;
}

/** The two cuts as stroked lines, the second the first turned by 180 degrees. */
function cuts(width) {
  const [[x0, y0], [x1, y1]] = GAP.line;
  const len = Math.hypot(x1 - x0, y1 - y0), ux = (x1 - x0) / len, uy = (y1 - y0) / len;
  const a = [x0 - ux * 140, y0 - uy * 140], b = [x1 + ux * 140, y1 + uy * 140];
  const line = (s) => `<line x1="${f(s * a[0])}" y1="${f(s * a[1])}" x2="${f(s * b[0])}" y2="${f(s * b[1])}"/>`;
  return `<g stroke="#000" stroke-width="${f(width)}">${line(1)}${line(-1)}</g>`;
}

/** Ring mask: white ring, black cuts. */
function ringMask(id, gapWidth) {
  return `<mask id="${id}" maskUnits="userSpaceOnUse" x="-500" y="-500" width="1000" height="1000">`
    + `<path d="${ringPath()}" fill="#fff" fill-rule="evenodd"/>${cuts(gapWidth)}</mask>`;
}

/** Annular sector from `a0` to `a1` degrees between radii `r0` and `r1`, as a polygon. */
function sector(a0, a1, r0, r1) {
  const p = [xy(r0, a0), xy(r1, a0), xy(r1, a1), xy(r0, a1)];
  return `M${p.map(([x, y]) => `${f(x)} ${f(y)}`).join(' L')} Z`;
}

/** One half ring of colour: three radial bands of 2 degree wedges, blurred together later. */
function colourHalf() {
  const out = [];
  COLOURS.forEach((entry, i) => {
    const a = i * 2, ri = inner(a), t = R - ri, [ci, cm, co] = entry.split(' ');
    const edges = [ri - 60, ri + t / 3, ri + (2 * t) / 3, R + 60];
    [ci, cm, co].forEach((c, j) => out.push(`<path d="${sector(a - 1.3, a + 1.3, edges[j], edges[j + 1])}" fill="${c}"/>`));
  });
  return out.join('');
}

/** The pointer contour of older references, centred where the reference puts it. */
export function splitRingPointer() {
  const [px, py] = POINTER.at;
  return spline(POINTER.r.map((r, i) => { const [x, y] = xy(r, i * 3); return [px + x, py + y]; }));
}

/** The check chevron as a round-capped polyline. */
function checkLine(stroke, width = CHECK.width) {
  const pts = CHECK.points.map(([x, y]) => `${f(x)},${f(y)}`).join(' ');
  return `<polyline points="${pts}" fill="none" stroke="${stroke}" stroke-width="${f(width)}"`
    + ' stroke-linecap="round" stroke-linejoin="round"/>';
}

/** The centre mark in `fill`: a disc with the check in `ink`, or the pointer of older references. */
function centre(fill, ink) {
  if (!CHECK) return `<path d="${splitRingPointer()}" fill="${fill}"/>`;
  const [x, y, r] = CHECK.disc;
  return `<circle cx="${f(x)}" cy="${f(y)}" r="${f(r)}" fill="${fill}"/>${checkLine(ink)}`;
}

/** The G mark at unit scale (ring 2R units across), centred on (0,0). */
export function splitRingMark(idp) {
  const id = (s) => `${idp}-${s}`;
  const defs = ringMask(id('m'), GAP.width)
    + `<filter id="${id('blur')}" filterUnits="userSpaceOnUse" x="-500" y="-500" width="1000" height="1000">`
    + '<feGaussianBlur stdDeviation="7"/></filter>';
  const body = `<g mask="url(#${id('m')})"><g filter="url(#${id('blur')})">`
    + `<g id="${id('half')}">${colourHalf()}</g><use href="#${id('half')}" transform="rotate(180)"/></g></g>`
    + centre('#fff', CHECK?.colour);
  return { defs, body };
}

/** Disc with the check cut out, for the monochrome template. */
function centreMask(id, minWidth) {
  if (!CHECK) return '';
  const [x, y, r] = CHECK.disc;
  return `<mask id="${id}" maskUnits="userSpaceOnUse" x="-500" y="-500" width="1000" height="1000">`
    + `<circle cx="${f(x)}" cy="${f(y)}" r="${f(r)}" fill="#fff"/>${checkLine('#000', Math.max(CHECK.width, minWidth))}</mask>`;
}

/** Menu-bar template for G: the split ring with wider cuts and the centre mark, black on transparent; the
 * check is knocked out of the disc with a thicker stroke so it still reads at 18 pt. */
export function splitRingMenubar(px) {
  const s = 16.4 / R;
  const full = (mask) => `<rect x="-500" y="-500" width="1000" height="1000" fill="#000" mask="url(#${mask})"/>`;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="0 0 36 36">`
    + `<defs>${ringMask('mb', 2.6 / s)}${centreMask('mbc', 2.4 / s)}</defs>`
    + `<g transform="translate(18 18) scale(${f(s * 1000) / 1000})">${full('mb')}`
    + `${CHECK ? full('mbc') : centre('#000')}</g></svg>`;
}
