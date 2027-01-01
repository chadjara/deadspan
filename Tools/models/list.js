'use strict';
const { droid, carried } = require('./droids.js');
const { giant } = require('./giants.js');
const { gunner, gun, gunCount } = require('./crew.js');
const { props, scenes } = require('./world.js');
const { boss } = require('./bosses.js');
const list = [], FAR = [1, 0.5, 0.2];
for (let g = 0; g < 6; g++) {
  list.push({ name: `walker-${g}`, make: m => droid(m, g, 'walker'), details: FAR });
  list.push({ name: `runner-${g}`, make: m => droid(m, g, 'runner'), details: FAR });
  if (g >= 4) list.push({ name: `flyer-${g}`, make: m => droid(m, g, 'flyer'), details: FAR });
  // What the special droids carry. Drawn with the same pose as the droid itself.
  for (const k of ['shield', 'bomb', 'rifle']) list.push({ name: `${k}-${g}`, make: m => carried(m, g, k), details: FAR });
  list.push({ name: `brute-${g}`, make: m => giant(m, g, false), details: FAR });
  list.push({ name: `giant-${g}`, make: m => giant(m, g, true), details: FAR });
}
for (let t = 0; t < 10; t++) list.push({ name: `boss-${t}`, make: m => boss(m, t) });
list.push({ name: 'gunner', make: gunner, details: FAR });
for (let i = 0; i < gunCount; i++) list.push({ name: `gun-${i}`, make: m => gun(m, i), details: [1, 0.5] });
for (const k of Object.keys(props)) list.push({ name: k, make: props[k] });
scenes.forEach((shapes, z) => shapes.forEach((make, i) => list.push({ name: `scene-${z}-${i}`, make: m => { m.grain = 0.14; make(m); m.joints.bob = 0; }, details: [1, 0.2] })));
module.exports = list;
