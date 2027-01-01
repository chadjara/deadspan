"""Plays the campaign with a bot and prints one line per attempt, to tune difficulty.

It spends coins on the cheapest upgrade, picks random perks, and reads the danger zones that
bosses paint on the road. --clumsy reacts slowly and ignores about a third of boss attacks.
"""
import argparse
import pathlib

from playwright.sync_api import sync_playwright

PAGE = (pathlib.Path(__file__).parent.parent / "web" / "index.html").as_uri()

BOT = r"""
window.__hold = 1;  // stop the page's own clock: the bot steps the game itself
const G = __t;
function careful() {
  let s = G.s;
  if (s.pick) { G.choose(Math.floor(Math.random() * 3)); s = G.s; }
  if (s.light && s.light.t > 1 && s.light.t < 2.9) return;
  const boss = s.boss;
  if (s.hz.length || s.waves.length || (boss && boss.dash)) {  // stand where the danger is least
    let least = 1e9, best = s.tx;
    const m = s.rad * .72;
    for (let x = s.lo + m; x <= s.hi - m + .01; x += .25) {
      let d = Math.abs(x - s.sx) * .04;
      for (const h of s.hz) {
        const left = h.warn - h.t, k = left < .9 ? 2 : 1;
        if (left > 1.3) continue;
        if (h.c) d += k * Math.max(0, h.r + s.rad * .8 - Math.hypot(x - h.x, h.z));
        else d += k * 3 * Math.max(0, h.w / 2 + s.rad * (.8 - h.m) - Math.abs(x - h.x));
      }
      if (boss && boss.dash && !boss.dash.hit) d += 5 * Math.max(0, boss.dash.h.w / 2 + s.rad * .8 - Math.abs(x - boss.dash.h.x));
      const wave = s.waves.filter(w => !w.hit).sort((a, b) => a.wait - b.wait)[0];
      if (wave) d += 4 * Math.abs(x - wave.gx);
      if (d < least) { least = d; best = x; }
    }
    G.tx = best;
    return;
  }
  let goal = null, near = 0, sum = 0;
  for (const o of s.objs) {
    if (o.done || o.used || o.z > -1 || o.t === 'drum') continue;
    if (o.t === 'gate' && o.k === 'n' && o.v + Math.min(20, -o.z / 7.6 * 2.2) < 1 && o.z > -14) {
      if (!goal) goal = { x: -o.x, z: o.z };
      continue;
    }
    if (!goal || o.z > goal.z + 3 || (Math.abs(o.z - goal.z) < 3 && (o.t === 'crate' || o.k === 'x'))) goal = { x: o.x, z: o.z };
  }
  for (const z of G.zs()) if (!z.die && z.z > -20) { near++; sum += z.x; }
  G.tx = near > 4 && (!goal || goal.z < -13) ? sum / near : goal ? goal.x : near ? sum / near : 0;
}
let tick = 0, seen = null, ignore = false;
function clumsy() {
  const s = G.s;
  if (s.pick) return careful();
  if (s.light) {
    if (seen !== s.light) { seen = s.light; ignore = Math.random() < .3; }
    if (!ignore && s.light.t > 1 && s.light.t < 2.9) return;
  } else if (s.boss && s.hz.length + s.waves.length) {
    if (seen !== s.boss.n) { seen = s.boss.n; ignore = Math.random() < .35; }
    if (ignore) return;
  }
  if (tick++ % 22) return;
  careful();
  if (Math.random() < .12) G.tx = -G.s.tx;
}
window.attempt = slow => {
  const S = G.S, play = slow ? clumsy : careful;
  for (let i = 0; i < 300; i++) {
    const gun = S.gun, mk = G.mkOf(gun);
    const shop = ['crew', 'pow', 'rate'].filter(k => S[k] < G.MAXU[k]).map(k => [G.COST[k](S[k]), () => S[k]++]);
    if (mk < 5) shop.push([G.mkCost(gun), () => S.mk[gun] = mk + 1]);
    shop.sort((a, b) => a[0] - b[0]);
    if (shop[0][0] > S.coins) break;
    S.coins -= shop[0][0];
    shop[0][1]();
  }
  const level = S.lv;
  let seconds = 0;
  G.start(level);
  while (G.s.st === 'play' && seconds < 240) { play(); G.step(1 / 60); seconds += 1 / 60; }
  const s = G.s, b = s.boss;
  return { level, result: s.st, seconds: Math.round(seconds), crew: s.crew, best: s.run.best, zombies: s.kills,
           gun: G.GUNS[s.gun].n, boss: b ? Math.max(0, Math.round(b.hp / b.max * 100)) + '%' : '-' };
};
"""

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--levels", type=int, default=12)
parser.add_argument("--clumsy", action="store_true")
options = parser.parse_args()

with sync_playwright() as p:
    browser = p.chromium.launch(args=["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"])
    page = browser.new_page(viewport={"width": 390, "height": 780})
    page.on("pageerror", lambda error: print("error:", error))
    page.goto(PAGE)
    page.wait_for_function("window.__t && document.getElementById('wait').hidden")
    page.add_script_tag(content=BOT)
    for _ in range(options.levels * 4):
        if page.evaluate("__t.S.lv") > options.levels:
            break
        print("  ".join(f"{k} {v}" for k, v in page.evaluate("slow => attempt(slow)", options.clumsy).items()), flush=True)
    browser.close()
