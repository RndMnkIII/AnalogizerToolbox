#!/usr/bin/env node
/* Exports the frames of Analogizer Jr. as pixel grids (tools/jr/jr_frames.json).
 *
 * jr.js is the mascot's engine from the Analogizer website (copy kept here, see
 * README.md in this folder). It draws a pose by stacking layers of pixels; this script
 * loads it, composes every pose the way the website does and writes the result as
 * rows of palette letters ('.' = transparent):
 *
 *   base  one grid per {pose, arm frame, blink, mouth frame}: body, arms, brows,
 *         eyes, mouth and props.
 *   fx    one grid per {pose, phase 0..7}: sparks, dots, hearts, "z"s, "?"...
 *
 * Needs Node >= 16. Run:  node tools/jr/export_frames.js
 * The generated JSON is committed, so Node is only needed when the art changes.
 */
'use strict';
const fs = require('fs'), path = require('path'), vm = require('vm');

const src = fs.readFileSync(path.join(__dirname, 'jr.js'), 'utf8');
const hook = 'window.Jr = { create, markup, POSES, ORDER, PAL, W, H };';
if (!src.includes(hook)) throw new Error('jr.js changed: export hook not found');
const patched = src.replace(hook, hook + '\n  window.__JR = { compile, POSES, ORDER, PAL, W, H, OX, OY, BODY, TALK, eyesSvg, mouthSvg, browsSvg,' +
  ' eyeKinds, framesOf, armOf, svgOf, PROPS, FX };');

const mm = () => ({ matches: true });                              // "reduced motion": no listeners
const win = { matchMedia: mm };
vm.runInNewContext(patched, { window: win, matchMedia: mm, document: { addEventListener() {} }, Date, Math, console, setTimeout, clearTimeout, setInterval, clearInterval });
const J = win.__JR;
const { W, H } = J;

/* ----- tiny SVG rasteriser: only <rect>, <g class> and transform="translate()" are used ----- */
const byColour = {};
Object.keys(J.PAL).forEach(k => { byColour[J.PAL[k].toLowerCase()] = k; });
function newGrid() { return Array.from({ length: H }, () => Array(W).fill('.')); }
function paint(grid, svg, dx, dy) {
  const re = /<rect x="(-?\d+)" y="(-?\d+)" width="(\d+)" height="(\d+)" fill="(#[0-9a-fA-F]+)"\/>/g;
  let m;
  while ((m = re.exec(svg))) {
    const letter = byColour[m[5].toLowerCase()];
    if (!letter) throw new Error('colour outside the palette: ' + m[5]);
    for (let j = 0; j < +m[4]; j++) for (let i = 0; i < +m[3]; i++) {
      const x = +m[1] + i + dx, y = +m[2] + j + dy;
      if (x >= 0 && x < W && y >= 0 && y < H) grid[y][x] = letter;
    }
  }
}
function rowsOf(grid) { return grid.map(r => r.join('')); }

/* ----- base frames ----- */
function armLayers(p, f, part) {
  const frame = J.framesOf(p)[f];
  return ['L', 'R'].map(side => J.svgOf(J.armOf(frame[side], side)[part])).join('');
}
function baseGrid(name, p, af, blink, talkIdx) {
  const g = newGrid();
  paint(g, armLayers(p, af, 'B'), 0, 0);                        // arms behind the body
  paint(g, J.BODY, 0, 0);
  paint(g, J.browsSvg(p), 0, 0);
  const look = p.look || [0, 0];
  const eyes = blink ? J.eyesSvg(p, ['blink', 'blink']) : J.eyesSvg(p);
  paint(g, eyes, look[0], look[1]);
  const talk = J.TALK[p.mouth] || [p.mouth];
  paint(g, J.mouthSvg(talk[talkIdx % talk.length], p.noDash), 0, 0);
  paint(g, armLayers(p, af, 'F'), 0, 0);                        // arms in front
  if (p.prop) paint(g, J.svgOf(J.PROPS[p.prop]()), 0, 0);
  return g;
}

/* ----- effects: time-dependent groups, in 8 phases (see tools/gen_jr.py for the timing) ----- */
function fxGroups(svg) {                                         // [{cls, svg}] in drawing order
  const out = [], re = /<g class="([^"]+)">(.*?)<\/g>|(<rect [^>]*\/>)/g;
  let m;
  while ((m = re.exec(svg))) out.push(m[1] ? { cls: m[1], svg: m[2] } : { cls: '', svg: m[3] });
  return out;
}
function fxState(cls, ph) {                                      // -> { vis, dy }
  const q = ph & 3;
  switch (cls) {
    case 'fx-bob': return { vis: true, dy: -((ph >> 1) & 1) };
    case 'tw1': case 'tw2': case 'tw3': return { vis: q < 2, dy: 0 };
    case 'd1': return { vis: q >= 1, dy: 0 };
    case 'd2': return { vis: q >= 2, dy: 0 };
    case 'd3': return { vis: q >= 3, dy: 0 };
    case 'z1': return { vis: ph >= 2, dy: 0 };
    case 'z2': return { vis: ph >= 4, dy: 0 };
    case 'z3': return { vis: ph >= 6, dy: 0 };
    case 'h1': case 'h2': { const c = (ph + (cls === 'h2' ? 4 : 0)) & 7; return { vis: c < 6, dy: -(c >> 1) }; }
    default: return { vis: true, dy: 0 };
  }
}
function fxGrid(p, ph) {
  const g = newGrid();
  (p.fx || []).forEach(f => fxGroups(J.FX[f]()).forEach(e => {
    const s = fxState(e.cls, ph);
    if (s.vis) paint(g, e.svg, 0, s.dy);
  }));
  return g;
}

const out = { w: W, h: H, pal: J.PAL, order: J.ORDER, poses: [], base: [], fx: [] };
J.ORDER.forEach((name, id) => {
  const p = J.POSES[name];
  const nArm = J.framesOf(p).length;
  const talkFrames = (J.TALK[p.mouth] || [p.mouth]).length;
  const canBlink = !p.noBlink && (p.eyes === 'open' || p.eyes === 'wide');
  out.poses.push({ id, name, motion: p.motion || 'bob', armFrames: nArm, talkFrames, canBlink, hasFx: !!(p.fx && p.fx.length),
                   label: p.label });
  for (let af = 0; af < nArm; af++) for (let b = 0; b < (canBlink ? 2 : 1); b++) for (let t = 0; t < talkFrames; t++)
    out.base.push({ pose: id, af, blink: b, talk: t, rows: rowsOf(baseGrid(name, p, af, !!b, t)) });
  if (out.poses[id].hasFx) for (let ph = 0; ph < 8; ph++) out.fx.push({ pose: id, phase: ph, rows: rowsOf(fxGrid(p, ph)) });
});
fs.writeFileSync(path.join(__dirname, 'jr_frames.json'), JSON.stringify(out));
console.log('poses', out.poses.length, '| base frames', out.base.length, '| fx frames', out.fx.length);
