// Writes App/Resources/models.bin.   node Tools/models/build.js [--only name,name]
'use strict';
const fs = require('fs'), path = require('path');
const { Mesh } = require('./kit.js');
const list = require('./list.js');

const only = process.argv.includes('--only') ? process.argv[process.argv.indexOf('--only') + 1].split(',') : null;
const out = process.argv.includes('--out') ? process.argv[process.argv.indexOf('--out') + 1] : path.join(__dirname, '../../App/Resources/models.bin');
const models = [], vertices = [], indices = [];
let vertexCount = 0, indexCount = 0;
const s8 = v => Math.max(-127, Math.min(127, Math.round(v * 127))), u8 = v => Math.max(0, Math.min(255, Math.round(v * 255)));
// Colours are stored as square roots, so dark shades keep their detail in 8 bits.
for (const { name, make, details = [1] } of list) {
  if (only && !only.some(o => name.startsWith(o))) continue;
  const entry = { name, lods: [] };
  for (const d of details) {
    const m = new Mesh(d); make(m);
    const n = m.pos.length / 3;
    if (n > 65535) throw new Error(`${name} has ${n} corners, more than 65535`);
    if (m.pos.some(Number.isNaN)) throw new Error(`${name} has a broken corner`);
    const v = Buffer.alloc(n * 32);
    for (let i = 0; i < n; i++) {
      const o = i * 32;
      for (let k = 0; k < 3; k++) { v.writeFloatLE(m.pos[i * 3 + k], o + k * 4); v.writeInt8(s8(m.nor[i * 4 + k]), o + 12 + k); v.writeUInt8(u8(Math.sqrt(m.col[i * 4 + k])), o + 16 + k); v.writeUInt8(u8(m.mat[i * 4 + k]), o + 20 + k); }
      v.writeInt8(m.nor[i * 4 + 3], o + 15); v.writeUInt8(m.col[i * 4 + 3], o + 19); v.writeUInt8(m.mat[i * 4 + 3], o + 23);
      v.writeFloatLE(m.piv[i * 2], o + 24); v.writeFloatLE(m.piv[i * 2 + 1], o + 28);
    }
    vertices.push(v);
    indices.push(Buffer.from(new Uint16Array(m.idx).buffer));
    entry.lods.push({ firstVertex: vertexCount, vertexCount: n, firstIndex: indexCount, indexCount: m.idx.length });
    vertexCount += n; indexCount += m.idx.length;
    if (entry.lods.length === 1) {
      const j = m.joints; entry.joints = [j.hip[0], j.hip[1], j.shoulder[0], j.shoulder[1], j.neck[0], j.neck[1], j.bob, m.grain];
      entry.low = [0, 1, 2].map(k => m.pos.reduce((a, p, i) => i % 3 === k && p < a ? p : a, 1e9)); entry.high = [0, 1, 2].map(k => m.pos.reduce((a, p, i) => i % 3 === k && p > a ? p : a, -1e9));
    }
  }
  models.push(entry);
}
const vb = Buffer.concat(vertices), ib = Buffer.concat(indices);
let head = Buffer.from(JSON.stringify({ models, vertexBytes: vb.length, indexBytes: ib.length }));
head = Buffer.concat([head, Buffer.alloc((16 - (head.length + 8) % 16) % 16, 32)]);
const start = Buffer.alloc(8); start.write('GNRS', 0); start.writeUInt32LE(head.length, 4);
fs.mkdirSync(path.dirname(out), { recursive: true });
fs.writeFileSync(out, Buffer.concat([start, head, vb, ib]));
console.log(`${models.length} models, ${vertexCount} corners, ${indexCount / 3} triangles, ${((vb.length + ib.length) / 1e6).toFixed(1)} MB`);
