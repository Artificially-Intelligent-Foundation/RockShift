// Concept F "Swirl Orb": a glowing cyan-blue orb of spiralling translucent bands on a deep red tile,
// with a deep red rounded pointer in the bright centre. Vector redraw of the founder's raster
// reference (2026-12-15), with the reference's deep navy changed to deep red.
import { f } from './mark.js';

const R = 360; // orb radius in mark units

/** Rounded pointer, tip up-left, broad top edge, concave lower-right edge; centred near (0,0). */
const POINTER = 'M-78 -90 Q-8 -62 96 -14 Q38 30 0 94 Q-38 -4 -78 -90 Z';

/** One spiral band from the rim toward the centre, starting at angle `a0` (deg). */
function band(a0, turn = 150, r0 = R - 26, r1 = 150) {
  const pts = [];
  for (let i = 0; i <= 40; i++) {
    const t = i / 40;
    const r = r0 - (r0 - r1) * t;
    const a = ((a0 + turn * t) * Math.PI) / 180;
    pts.push(`${f(r * Math.cos(a))} ${f(r * Math.sin(a))}`);
  }
  return `M${pts.join(' L')}`;
}

/** Spiral sheet between two bands `width` degrees apart: a translucent crescent ribbon. */
function sheet(a0, width = 34, turn = 190) {
  const lead = band(a0, turn, R + 4, 70);
  const tail = band(a0 + width, turn, R + 4, 110).slice(1).split(' L').reverse().join(' L');
  return `${lead} L${tail} Z`;
}

/** The F mark at unit scale (orb about 720 units across, glow beyond it), centred on (0,0). */
export function swirlOrbMark(idp) {
  const id = (s) => `${idp}-${s}`;
  const defs = `<clipPath id="${id('clip')}"><circle r="${R}"/></clipPath>`
    + `<filter id="${id('b40')}" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="40"/></filter>`
    + `<filter id="${id('b70')}" x="-80%" y="-80%" width="260%" height="260%"><feGaussianBlur stdDeviation="70"/></filter>`
    + `<filter id="${id('b8')}" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="8"/></filter>`
    + `<filter id="${id('b3')}" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="3"/></filter>`
    + `<radialGradient id="${id('core')}"><stop offset="0" stop-color="#8fe9fb"/><stop offset="0.45" stop-color="#5fc8f4"/>`
    + '<stop offset="1" stop-color="#5fc8f4" stop-opacity="0"/></radialGradient>'
    + `<radialGradient id="${id('rim')}"><stop offset="0.8" stop-color="#ffffff" stop-opacity="0"/>`
    + '<stop offset="0.97" stop-color="#e9fbff" stop-opacity="0.55"/><stop offset="1" stop-color="#ffffff" stop-opacity="0.2"/></radialGradient>'
    + `<linearGradient id="${id('ptr')}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#7a1626"/>`
    + '<stop offset="1" stop-color="#3a0510"/></linearGradient>';
  // Colour field: white upper left, teal upper right, blue below, cyan centre; all heavily blurred.
  const field = `<g clip-path="url(#${id('clip')})"><circle r="${R}" fill="#4aa8f2"/>`
    + `<g filter="url(#${id('b70')})"><circle cx="-170" cy="-110" r="200" fill="#f1fbff"/>`
    + '<circle cx="180" cy="-170" r="190" fill="#2fe0dc"/><circle cx="150" cy="170" r="190" fill="#2f86f0"/>'
    + '<circle cx="-150" cy="200" r="170" fill="#7ad6ff"/></g>'
    + `<circle r="230" fill="url(#${id('core')})"/>`
    + `<g filter="url(#${id('b3')})">`
    + [0, 72, 144, 216, 288].map((a, i) => `<path d="${sheet(a)}" fill="#ffffff" fill-opacity="${[0.3, 0.14, 0.22, 0.12, 0.26][i]}"`
      + ' stroke="#ffffff" stroke-opacity="0.45" stroke-width="2.5"/>').join('')
    + `</g><circle r="${R}" fill="url(#${id('rim')})"/></g>`;
  const glow = `<circle r="${R + 6}" fill="#38b6ff" opacity="0.55" filter="url(#${id('b40')})"/>`;
  const ptr = `<path d="${POINTER}" fill="url(#${id('ptr')})" stroke="url(#${id('ptr')})" stroke-width="76"`
    + ' stroke-linejoin="round"/>';
  return { defs, body: glow + field + ptr };
}

/** Menu-bar template for F: an orb ring with a solid rounded pointer, black on transparent. */
export function swirlOrbMenubar(px) {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${px}" height="${px}" viewBox="0 0 36 36">`
    + '<g transform="translate(18 18)"><circle r="14.6" fill="none" stroke="#000" stroke-width="2.6"/>'
    + `<path d="${POINTER}" transform="scale(0.066)" fill="#000" stroke="#000" stroke-width="40" stroke-linejoin="round"/>`
    + '</g></svg>';
}
