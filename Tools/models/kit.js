// A small modelling kit. Every shape is built from code, so the art has no outside sources.
// Meshes carry a material per vertex: colour, metal, roughness, glow and a surface pattern.
'use strict';
const V = {
  add: (a, b) => [a[0] + b[0], a[1] + b[1], a[2] + b[2]],
  sub: (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]],
  mul: (a, s) => [a[0] * s, a[1] * s, a[2] * s],
  dot: (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2],
  cross: (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]],
  unit: a => { const l = Math.hypot(a[0], a[1], a[2]) || 1; return [a[0] / l, a[1] / l, a[2] / l]; }
};
// 3×4 matrices, row major.
const ID = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0];
const times = (a, b) => {
  const o = [];
  for (let r = 0; r < 3; r++) for (let c = 0; c < 4; c++) o.push(a[r * 4] * b[c] + a[r * 4 + 1] * b[4 + c] + a[r * 4 + 2] * b[8 + c] + (c === 3 ? a[r * 4 + 3] : 0));
  return o;
};
const rotX = a => { const c = Math.cos(a), s = Math.sin(a); return [1, 0, 0, 0, 0, c, -s, 0, 0, s, c, 0]; };
const rotY = a => { const c = Math.cos(a), s = Math.sin(a); return [c, 0, s, 0, 0, 1, 0, 0, -s, 0, c, 0]; };
const rotZ = a => { const c = Math.cos(a), s = Math.sin(a); return [c, -s, 0, 0, s, c, 0, 0, 0, 0, 1, 0]; };
const move = (x, y, z) => [1, 0, 0, x, 0, 1, 0, y, 0, 0, 1, z];
const scale = (x, y = x, z = x) => [x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0];
const point = (m, p) => [m[0] * p[0] + m[1] * p[1] + m[2] * p[2] + m[3], m[4] * p[0] + m[5] * p[1] + m[6] * p[2] + m[7], m[8] * p[0] + m[9] * p[1] + m[10] * p[2] + m[11]];
const det = m => m[0] * (m[5] * m[10] - m[6] * m[9]) - m[1] * (m[4] * m[10] - m[6] * m[8]) + m[2] * (m[4] * m[9] - m[5] * m[8]);
const normal = (m, n) => {
  // The cofactor matrix keeps normals right under uneven scaling.
  const c = [m[5] * m[10] - m[6] * m[9], m[6] * m[8] - m[4] * m[10], m[4] * m[9] - m[5] * m[8],
    m[2] * m[9] - m[1] * m[10], m[0] * m[10] - m[2] * m[8], m[1] * m[8] - m[0] * m[9],
    m[1] * m[6] - m[2] * m[5], m[2] * m[4] - m[0] * m[6], m[0] * m[5] - m[1] * m[4]];
  const d = Math.sign(det(m)) || 1;
  return V.unit([d * (c[0] * n[0] + c[1] * n[1] + c[2] * n[2]), d * (c[3] * n[0] + c[4] * n[1] + c[5] * n[2]), d * (c[6] * n[0] + c[7] * n[1] + c[8] * n[2])]);
};

const PATTERN = { none: 0, panels: 1, worn: 2, hex: 3, circuit: 4, hazard: 5, camo: 6, grille: 7, scan: 8, ice: 9, molten: 10, glitch: 11 };
const LIMB = { body: 0, thighL: 1, thighR: 2, shinL: 3, shinR: 4, armL: 5, armR: 6, handL: 7, handR: 8, head: 9, turn: 10, spin: 11, hover: 12, wingL: 13, wingR: 14, hold: 15 };
const rgb = h => { const f = v => { v /= 255; return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }; return [f(h >> 16 & 255), f(h >> 8 & 255), f(h & 255)]; };

class Mesh {
  /** detail 1 is the full model, lower numbers are cheaper versions for droids far away. */
  constructor(detail = 1) {
    this.detail = detail;
    this.pos = []; this.nor = []; this.col = []; this.mat = []; this.piv = []; this.idx = [];
    this.m = ID; this.stack = [];
    this.now = { c: [0.5, 0.5, 0.5], metal: 0, rough: 0.6, glow: 0, pattern: 0, mask: 0 };
    this.limbNow = 0; this.pivot = [0, 0];
    this.joints = { hip: [0.9, 0], shoulder: [1.4, 0], neck: [1.55, 0], bob: 1 };
    /** How finely the surface patterns are drawn. Giants use a smaller number, so their plates look bigger. */
    this.grain = 1;
  }
  // MARK: state
  use(material, extra) { this.now = Object.assign({ c: [0.5, 0.5, 0.5], metal: 0, rough: 0.6, glow: 0, pattern: 0, mask: 0 }, material, extra || {}); return this; }
  limb(id, py = 0, pz = 0) { this.limbNow = id; this.pivot = [py, pz]; return this; }
  at(x, y, z, fn, rx = 0, ry = 0, rz = 0, s = 1) {
    const saved = this.m;
    let m = times(this.m, move(x, y, z));
    if (ry) m = times(m, rotY(ry));
    if (rx) m = times(m, rotX(rx));
    if (rz) m = times(m, rotZ(rz));
    if (s !== 1) m = times(m, Array.isArray(s) ? scale(...s) : scale(s));
    this.m = m; fn(this); this.m = saved; return this;
  }
  /** Runs fn twice: side 1 as is (the droid's left, +x) and side -1 mirrored. */
  both(fn) {
    fn(1, this);
    const saved = this.m;
    this.m = times(this.m, scale(-1, 1, 1));
    fn(-1, this);
    this.m = saved; return this;
  }
  /** Small parts that only the nearest version has. */
  fine(fn) { if (this.detail >= 0.9) fn(this); return this; }
  medium(fn) { if (this.detail >= 0.45) fn(this); return this; }
  segs(n, least = 4) { return Math.max(this.detail >= 0.45 ? least : Math.min(least, 4), Math.round(n * (this.detail >= 0.9 ? 1 : this.detail >= 0.45 ? 0.45 : 0.2))); }
  get isFar() { return this.detail < 0.45; }

  vert(p, n) {
    const q = point(this.m, p), k = normal(this.m, n), a = this.now;
    this.pos.push(...q); this.nor.push(...k, a.pattern);
    this.col.push(...a.c, a.mask); this.mat.push(a.metal, a.rough, a.glow, this.limbNow); this.piv.push(...this.pivot);
    return this.pos.length / 3 - 1;
  }
  tri(a, b, c) { if (a === b || b === c || a === c) return; det(this.m) < 0 ? this.idx.push(a, c, b) : this.idx.push(a, b, c); }
  quad(a, b, c, d) { this.tri(a, b, c); this.tri(a, c, d); }

  // MARK: shapes
  /** A box with bevelled edges that catch the light. */
  box(w, h, d, bevel = 0.02, taper = 1) {
    const x = w / 2, y = h / 2, z = d / 2;
    const top = Array.isArray(taper) ? taper : [taper, taper];
    const b = this.detail >= 0.9 ? Math.min(bevel, x * 0.9, y * 0.9, z * 0.9) : 0;
    const faces = [[0, 1], [0, -1], [1, 1], [1, -1], [2, 1], [2, -1]], ids = {};
    const size = [x, y, z];
    const warp = p => { const t = (p[1] + y) / (2 * y), sx = 1 + (top[0] - 1) * t, sz = 1 + (top[1] - 1) * t; return [p[0] * sx, p[1], p[2] * sz]; };
    for (const [axis, sign] of faces) {
      const u = (axis + 1) % 3, v = (axis + 2) % 3, n = [0, 0, 0]; n[axis] = sign;
      const c = [];
      for (const [i, j] of [[-1, -1], [1, -1], [1, 1], [-1, 1]]) {
        const p = [0, 0, 0]; p[axis] = sign * size[axis]; p[u] = i * (size[u] - b); p[v] = j * (size[v] - b);
        const id = this.vert(warp(p), n); c.push(id);
        const key = [0, 0, 0]; key[axis] = sign; key[u] = i; key[v] = j;
        ids[axis + ':' + key.join(',')] = id;
      }
      sign > 0 ? this.quad(c[0], c[1], c[2], c[3]) : this.quad(c[0], c[3], c[2], c[1]);
    }
    if (!b) return this;
    const key = (axis, k) => ids[axis + ':' + k.join(',')];
    for (let a = 0; a < 3; a++) {
      const u = (a + 1) % 3, v = (a + 2) % 3;
      for (const i of [-1, 1]) for (const j of [-1, 1]) {
        const k0 = [0, 0, 0], k1 = [0, 0, 0]; k0[a] = -1; k1[a] = 1; k0[u] = k1[u] = i; k0[v] = k1[v] = j;
        const q = [key(u, k0), key(u, k1), key(v, k1), key(v, k0)];
        i * j > 0 ? this.quad(q[3], q[2], q[1], q[0]) : this.quad(...q);
      }
    }
    for (const i of [-1, 1]) for (const j of [-1, 1]) for (const k of [-1, 1]) {
      const c = [i, j, k], t = [key(0, c), key(1, c), key(2, c)];
      i * j * k > 0 ? this.tri(...t) : this.tri(t[0], t[2], t[1]);
    }
    return this;
  }

  /**
   * A skin stretched over cross-sections from bottom to top. Each section is
   * [y, halfWidth, halfDepth, x, z, squareness] and squareness 2 is an ellipse, 5 is nearly a box.
   */
  loft(sections, seg = 16, { open = false, flat = false } = {}) {
    if (this.isFar && sections.length > 3) sections = sections.filter((_, i) => i === 0 || i === sections.length - 1 || i % 2 === 1 || sections.length < 5);
    const n = this.segs(seg, 5), rings = sections.map(s => {
      const [y, rx, rz, x = 0, z = 0, k = 2] = s, ring = [];
      for (let i = 0; i < n; i++) {
        const t = (i + 0.5) / n * 2 * Math.PI, c = Math.cos(t), q = Math.sin(t), e = 2 / k;
        ring.push([x + Math.sign(c) * Math.pow(Math.abs(c), e) * rx, y, z + Math.sign(q) * Math.pow(Math.abs(q), e) * rz]);
      }
      return ring;
    });
    this.skin(rings, { closed: true, flat });
    if (!open) { this.cap(rings[0], -1); this.cap(rings[rings.length - 1], 1); }
    return this;
  }
  cap(ring, sign) {
    const a = ring[0], b = ring[Math.floor(ring.length / 3)], c = ring[Math.floor(ring.length * 2 / 3)];
    let n = V.unit(V.cross(V.sub(b, a), V.sub(c, a)));
    if (Math.hypot(...V.cross(V.sub(b, a), V.sub(c, a))) < 1e-9) return;
    const faces = V.dot(n, [0, 1, 0]) * sign >= 0 || Math.abs(n[1]) < 0.01;
    if (!faces) n = V.mul(n, -1);
    const middle = ring.reduce((s, p) => V.add(s, p), [0, 0, 0]).map(v => v / ring.length), m = this.vert(middle, n), ids = ring.map(p => this.vert(p, n));
    for (let i = 0; i < ids.length; i++) {
      const p = ring[i], q = ring[(i + 1) % ring.length];
      const good = V.dot(V.cross(V.sub(p, middle), V.sub(q, middle)), n) > 0;
      good ? this.tri(m, ids[i], ids[(i + 1) % ids.length]) : this.tri(m, ids[(i + 1) % ids.length], ids[i]);
    }
  }
  /** Joins rows of points with smooth shading. */
  skin(rings, { closed = false, flat = false } = {}) {
    const n = rings[0].length, rows = rings.length, last = closed ? n : n - 1;
    const sum = rings.map(r => r.map(() => [0, 0, 0]));
    const centre = rings.map(r => r.reduce((s, p) => V.add(s, p), [0, 0, 0]).map(v => v / n));
    let vote = 0;
    const faces = [];
    for (let j = 0; j + 1 < rows; j++) for (let i = 0; i < last; i++) {
      const k = (i + 1) % n, a = rings[j][i], b = rings[j][k], c = rings[j + 1][k], d = rings[j + 1][i];
      const f = V.cross(V.sub(c, a), V.sub(d, b)), mid = V.mul(V.add(V.add(a, b), V.add(c, d)), 0.25), heart = V.mul(V.add(centre[j], centre[j + 1]), 0.5);
      vote += V.dot(f, V.sub(mid, heart));
      faces.push([j, i, k, f]);
      for (const [r, q] of [[j, i], [j, k], [j + 1, k], [j + 1, i]]) sum[r][q] = V.add(sum[r][q], f);
    }
    const turn = vote >= 0 ? 1 : -1;
    const put = (a, b, c, d) => turn > 0 ? this.quad(a, b, c, d) : this.quad(d, c, b, a);
    if (flat) {
      for (const [j, i, k, f] of faces) {
        const m = V.unit(V.mul(f, turn));
        put(this.vert(rings[j][i], m), this.vert(rings[j][k], m), this.vert(rings[j + 1][k], m), this.vert(rings[j + 1][i], m));
      }
      return this;
    }
    const ids = rings.map((r, j) => r.map((p, i) => this.vert(p, V.unit(V.mul(sum[j][i], turn)))));
    for (const [j, i, k] of faces) put(ids[j][i], ids[j][k], ids[j + 1][k], ids[j + 1][i]);
    return this;
  }
  /** A round post between two points, with its own radius at each end. */
  rod(a, b, r0, r1 = r0, seg = 10) {
    const d = V.sub(b, a), l = Math.hypot(...d), f = V.unit(d), up = Math.abs(f[1]) > 0.95 ? [1, 0, 0] : [0, 1, 0];
    const x = V.unit(V.cross(up, f)), y = V.cross(f, x), n = this.segs(seg, 4);
    const ring = (c, r) => Array.from({ length: n }, (_, i) => { const t = i / n * 2 * Math.PI; return V.add(c, V.add(V.mul(x, Math.cos(t) * r), V.mul(y, Math.sin(t) * r))); });
    const bottom = ring(a, r0), top = ring(b, r1);
    this.skin([bottom, top], { closed: true });
    if (!this.isFar) { this.disc(bottom, V.mul(f, -1)); this.disc(top, f); }
    return this;
  }
  disc(ring, n) {
    const ids = ring.map(p => this.vert(p, n));
    for (let i = 1; i + 1 < ids.length; i++) {
      const good = V.dot(V.cross(V.sub(ring[i], ring[0]), V.sub(ring[i + 1], ring[0])), n) > 0;
      good ? this.tri(ids[0], ids[i], ids[i + 1]) : this.tri(ids[0], ids[i + 1], ids[i]);
    }
  }
  /** A bent tube through points. */
  tube(points, r, seg = 8, steps = 4) {
    const path = [], at = i => points[Math.max(0, Math.min(points.length - 1, i))], k = this.detail >= 0.9 ? steps : this.detail >= 0.45 ? 2 : 1;
    for (let i = 0; i + 1 < points.length; i++) for (let s = 0; s < k; s++) {
      const t = s / k, [a, b, c, d] = [at(i - 1), at(i), at(i + 1), at(i + 2)];
      path.push([0, 1, 2].map(q => 0.5 * (2 * b[q] + (c[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * c[q] - d[q]) * t * t + (3 * b[q] - a[q] - 3 * c[q] + d[q]) * t * t * t)));
    }
    path.push(points[points.length - 1]);
    const n = this.isFar ? 3 : this.segs(seg, 4), radius = i => Array.isArray(r) ? r[0] + (r[1] - r[0]) * i / (path.length - 1) : r;
    let x = null;
    const rings = path.map((p, i) => {
      const f = V.unit(V.sub(path[Math.min(path.length - 1, i + 1)], path[Math.max(0, i - 1)]));
      if (!x) x = V.unit(V.cross(Math.abs(f[1]) > 0.9 ? [1, 0, 0] : [0, 1, 0], f));
      x = V.unit(V.sub(x, V.mul(f, V.dot(x, f))));
      const y = V.cross(f, x);
      return Array.from({ length: n }, (_, k2) => { const t = k2 / n * 2 * Math.PI; return V.add(p, V.add(V.mul(x, Math.cos(t) * radius(i)), V.mul(y, Math.sin(t) * radius(i)))); });
    });
    this.skin(rings, { closed: true });
    if (this.isFar) return this;
    this.disc(rings[0], V.unit(V.sub(path[0], path[1]))); this.disc(rings[rings.length - 1], V.unit(V.sub(path[path.length - 1], path[path.length - 2])));
    return this;
  }
  ball(rx, ry = rx, rz = rx, seg = 16, from = 0, to = 1) {
    const n = this.segs(seg, 5), rows = Math.max(this.isFar ? 2 : 3, Math.round(n * 0.6)), ids = [];
    for (let j = 0; j <= rows; j++) {
      const v = (from + (to - from) * j / rows) * Math.PI, row = [];
      for (let i = 0; i <= n; i++) {
        const u = i / n * 2 * Math.PI, d = [Math.sin(v) * Math.cos(u), -Math.cos(v), Math.sin(v) * Math.sin(u)];
        row.push(this.vert([d[0] * rx, d[1] * ry, d[2] * rz], V.unit([d[0] / rx, d[1] / ry, d[2] / rz])));
      }
      ids.push(row);
    }
    for (let j = 0; j < rows; j++) for (let i = 0; i < n; i++) this.quad(ids[j][i], ids[j + 1][i], ids[j + 1][i + 1], ids[j][i + 1]);
    return this;
  }
  /** A ring lying flat (around y). squash flattens its tube. */
  ring(R, r, seg = 28, arc = 1, squash = 1, tubeSeg = 8) {
    const n = Math.max(3, Math.round(this.segs(seg, 8) * arc)), k = this.isFar ? 3 : this.segs(tubeSeg, 4), rings = [];
    for (let i = 0; i <= n; i++) {
      const u = i / n * 2 * Math.PI * arc, c = [Math.cos(u) * R, 0, Math.sin(u) * R], out = [Math.cos(u), 0, Math.sin(u)];
      rings.push(Array.from({ length: k }, (_, j) => { const t = j / k * 2 * Math.PI; return V.add(c, V.add(V.mul(out, Math.cos(t) * r), [0, Math.sin(t) * r * squash, 0])); }));
    }
    this.skin(rings, { closed: true });
    if (arc < 1) { this.disc(rings[0], [Math.sin(0), 0, -1]); const u = 2 * Math.PI * arc; this.disc(rings[n], [-Math.sin(u), 0, Math.cos(u)]); }
    return this;
  }
  /** A bevelled plate cut from an outline in x and y, with its thickness along z. Good for armour. */
  plate(outline, depth, bevel = 0.02, bulge = 0) {
    let area = 0;
    for (let i = 0; i < outline.length; i++) { const [a, b] = [outline[i], outline[(i + 1) % outline.length]]; area += a[0] * b[1] - b[0] * a[1]; }
    const line = area < 0 ? [...outline].reverse() : outline, n = line.length, z = depth / 2, b = this.detail >= 0.9 ? bevel : 0;
    const edge = i => { const a = line[(i + n) % n], c = line[(i + 1 + n) % n]; return V.unit([c[1] - a[1], a[0] - c[0], 0]); };
    const inset = line.map((p, i) => {
      const a = edge(i - 1), c = edge(i), s = V.unit(V.add(a, c)), k = b / Math.max(0.35, V.dot(s, c));
      return [p[0] - s[0] * k, p[1] - s[1] * k];
    });
    const cx = line.reduce((s, p) => s + p[0], 0) / n, cy = line.reduce((s, p) => s + p[1], 0) / n;
    for (const sign of [1, -1]) {
      const ids = inset.map(p => this.vert([p[0], p[1], sign * (z + b)], [0, 0, sign]));
      const middle = this.vert([cx, cy, sign * (z + b) + sign * bulge], [0, 0, sign]);
      const isFan = bulge || n > 4 || n === 3;
      if (isFan && this.isStar(inset, [cx, cy])) for (let i = 0; i < n; i++) { const j = (i + 1) % n; sign > 0 ? this.tri(middle, ids[i], ids[j]) : this.tri(middle, ids[j], ids[i]); }
      else for (const [i, j, k] of this.ears(inset)) sign > 0 ? this.tri(ids[i], ids[j], ids[k]) : this.tri(ids[i], ids[k], ids[j]);
      if (b) for (let i = 0; i < n; i++) {
        const j = (i + 1) % n, e = edge(i), o0 = this.vert([line[i][0], line[i][1], sign * z], e), o1 = this.vert([line[j][0], line[j][1], sign * z], e);
        sign > 0 ? this.quad(ids[i], o0, o1, ids[j]) : this.quad(ids[j], o1, o0, ids[i]);
      }
    }
    for (let i = 0; i < n; i++) {
      const j = (i + 1) % n, e = edge(i), s = b ? line : inset;
      this.quad(this.vert([s[i][0], s[i][1], -z], e), this.vert([s[j][0], s[j][1], -z], e), this.vert([s[j][0], s[j][1], z], e), this.vert([s[i][0], s[i][1], z], e));
    }
    return this;
  }
  isStar(line, c) {
    return line.every((p, i) => { const q = line[(i + 1) % line.length]; return (p[0] - c[0]) * (q[1] - c[1]) - (q[0] - c[0]) * (p[1] - c[1]) > -1e-9; });
  }
  ears(line) {
    const left = line.map((_, i) => i), out = [], turn = (a, b, c) => (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
    let guard = 500;
    while (left.length > 3 && guard--) {
      for (let i = 0; i < left.length; i++) {
        const [a, b, c] = [left[(i + left.length - 1) % left.length], left[i], left[(i + 1) % left.length]], [A, B, C] = [line[a], line[b], line[c]];
        if (turn(A, B, C) <= 0) continue;
        if (left.some(k => k !== a && k !== b && k !== c && turn(A, B, line[k]) >= 0 && turn(B, C, line[k]) >= 0 && turn(C, A, line[k]) >= 0)) continue;
        out.push([a, b, c]); left.splice(i, 1); break;
      }
    }
    if (left.length === 3) out.push(left);
    return out;
  }
  /** Spins a profile of [radius, y] around y. */
  lathe(profile, seg = 24, flat = false) { return this.loft(profile.map(([r, y]) => [y, r, r]), seg, { flat }); }

  get count() { return this.idx.length / 3; }
}
module.exports = { Mesh, V, PATTERN, LIMB, rgb };
