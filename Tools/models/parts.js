// Materials and machine parts shared by the models.
'use strict';
const { Mesh, V, PATTERN: P, LIMB: L, rgb } = require('./kit.js');
const mat = (hex, metal = 0, rough = 0.6, extra = {}) => Object.assign({ c: rgb(hex), metal, rough }, extra);
const glow = (hex, g = 1) => ({ c: rgb(hex), metal: 0, rough: 0.5, glow: g });
const TINT = { mask: 1 }, SKIN = { mask: 2 };

const M = {
  steel: mat(0xA9B2B8, 1, 0.34), dark: mat(0x3A4147, 0.9, 0.42), black: mat(0x14181C, 0.5, 0.4), gloss: mat(0x0B0E12, 0.25, 0.1),
  rubber: mat(0x1D2023, 0, 0.85), chrome: mat(0xE4EBEF, 1, 0.12), brass: mat(0xC99B4A, 1, 0.3), copper: mat(0xC0714A, 1, 0.32),
  gold: mat(0xF2C25A, 1, 0.22), white: mat(0xF4F6F7, 0.05, 0.28), iron: mat(0x6C6762, 0.9, 0.55, { pattern: P.worn }),
  hazard: mat(0xF2B41C, 0.1, 0.5, { pattern: P.hazard }), glass: mat(0x0A1418, 0.1, 0.05)
};

/** A hinge: a drum lying along x with a raised cap. */
const hinge = (m, r, w, body = M.dark, cap = M.steel) => {
  m.use(body).rod([-w / 2, 0, 0], [w / 2, 0, 0], r, r, 14);
  m.medium(() => m.use(cap).rod([-w / 2 - r * 0.18, 0, 0], [w / 2 + r * 0.18, 0, 0], r * 0.62, r * 0.62, 12));
  m.fine(() => m.use(M.black).rod([-w / 2 - r * 0.26, 0, 0], [w / 2 + r * 0.26, 0, 0], r * 0.24, r * 0.24, 6));
};
/** A hydraulic ram: a thick sleeve and a bright rod. */
const ram = (m, a, b, r, sleeve = M.dark) => {
  const c = V.add(a, V.mul(V.sub(b, a), 0.55));
  m.use(sleeve).rod(a, c, r, r, 10);
  m.use(M.chrome).rod(c, b, r * 0.55, r * 0.55, 8);
};
/** Slats over a dark opening, facing +z. */
const vent = (m, w, h, n, d = 0.03, slat = M.dark, light = null) => {
  m.use(light || M.black).box(w, h, d * 0.5, 0.004);
  m.fine(() => { for (let i = 0; i < n; i++) m.at(0, -h / 2 + (i + 0.5) * h / n, d * 0.45, () => m.use(slat).box(w * 0.94, h / n * 0.42, d, 0.006), -0.45); });
};
const bolts = (m, places, r = 0.014, body = M.steel) => m.fine(() => { for (const [x, y, z, rx = Math.PI / 2, ry = 0] of places) m.at(x, y, z, () => m.use(body).rod([0, 0, 0], [0, r * 0.8, 0], r, r * 0.8, 6), rx, ry); });
/** A round light with a metal rim, facing +z. */
const lamp = (m, r, light, rim = M.dark, deep = 0.35) => {
  m.at(0, 0, 0, () => {
    m.use(rim).lathe([[r * 1.25, -r * deep], [r * 1.3, r * 0.1], [r * 1.12, r * 0.22], [r * 0.98, r * 0.1]], 18);
    m.use(light).ball(r * 0.98, r * 0.42, r * 0.98, 14, 0.5, 1);
  }, Math.PI / 2);
};
/** A reactor facing +z: rings, spokes and a bright heart. */
const reactor = (m, r, light, rim = M.steel, body = M.black) => {
  m.at(0, 0, 0, () => {
    m.use(rim).lathe([[r * 1.18, -r * 0.4], [r * 1.2, r * 0.05], [r * 1.1, r * 0.2], [r * 0.94, r * 0.16], [r * 0.9, -r * 0.05]], 30);
    m.use(body).lathe([[r * 0.92, -r * 0.1], [r * 0.9, -r * 0.05], [0.001, -r * 0.05]], 24);
    m.use(light).ring(r * 0.68, r * 0.08, 28);
    m.use(light).ball(r * 0.34, r * 0.26, r * 0.34, 16);
    m.fine(() => { m.use(rim); for (let i = 0; i < 6; i++) m.at(0, r * 0.02, 0, () => m.at(r * 0.5, 0, 0, () => m.box(r * 0.5, r * 0.1, r * 0.1, r * 0.02)), 0, i * Math.PI / 3); });
  }, Math.PI / 2);
};
/** An outline helper: mirrors half an outline around x = 0. */
const mirrored = half => [...half, ...[...half].reverse().filter(p => Math.abs(p[0]) > 1e-6).map(([x, y]) => [-x, y])];
const poly = (n, r, turn = 0, ry = r) => Array.from({ length: n }, (_, i) => [Math.cos(turn + i / n * 2 * Math.PI) * r, Math.sin(turn + i / n * 2 * Math.PI) * ry]);

module.exports = { Mesh, V, P, L, M, mat, glow, rgb, TINT, SKIN, hinge, ram, vent, bolts, lamp, reactor, mirrored, poly };
