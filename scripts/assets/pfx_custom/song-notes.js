// 노래: 발밑에 빛 고리가 퍼지고, 음표가 고리 둘레에서 흔들리며 떠올라 반짝이고 사라진다
import { Lights, PAL, fit, band, sparkle, clamp, smooth, ease, rng, TAU, WHITE } from "../../core/index.js";

export const meta = {
  name: "Song notes",
  desc: "A healing song: a soft ring of light opens on the floor, music notes rise from around it, swaying side to side, glinting, fading as they climb.",
  tags: ["song", "music", "heal", "buff", "aoe", "one-shot"],
  size: [176, 136],
  origin: [88, 112],
  duration: 2.0,
  loop: false,
  fps: 30,
  bg: "ground",
  options: { palette: PAL.water, radius: 56, seed: 4 },
};

const NOTE1 = ["..##.", "..#.#", "..#..", "..#..", ".##..", "###..", ".#..."];
const NOTE2 = ["..####", "..#..#", "..#..#", "..#..#", ".##.##", "######", ".#..#."];

export function create(o) {
  const C = fit(o.palette, 8), RAD = o.radius;
  const notes = Array.from({ length: 14 }, (_, i) => {
    const r = rng(o.seed, i), a = r.range(0, TAU);
    return { x: Math.cos(a) * RAD * r.range(0.3, 1), y: Math.sin(a) * RAD * 0.18, t0: 0.1 + r.range(0, 0.7), life: r.range(0.9, 1.3),
      sway: r.range(4, 9), ph: r.range(0, TAU), rise: r.range(55, 80), big: r.chance(0.35), back: Math.sin(a) < 0 };
  });
  const lights = new Lights();
  let t = 0, lit = false;
  const ring = (p, keep) => {
    const u = clamp(t / 0.5), k = (1 - smooth(1.1, 1.9, t)) * 0.9;
    if (k > 0) band(p, 0, 0, RAD * ease.outCubic(u), 0.2, 2, k, [C[2], C[4], C[6], C[7]], keep, u < 0.2);
  };
  const note = (p, n) => {
    const a = t - n.t0;
    if (a < 0 || a > n.life) return;
    const k = a / n.life, x = n.x + Math.sin(n.ph + a * 5) * n.sway, y = n.y - n.rise * ease.outQuad(k);
    const c = k < 0.15 ? WHITE : k < 0.6 ? C[7] : C[6], al = 1 - smooth(0.6, 1, k);
    const s = n.big ? NOTE2 : NOTE1;
    p.sprite(s, { "#": C[3] }, Math.round(x) - 2, Math.round(y) - 6, { a: al * 0.8 });
    p.sprite(s, { "#": c }, Math.round(x) - 3, Math.round(y) - 7, { a: al });
    p.glow(x, y - 3, 10, C[5], 0.35 * al);
    if (Math.floor(a * 30) % 9 === 0) sparkle(p, x + 3, y - 8, 2, WHITE, C[6], 0.4 * al);
  };
  return {
    update(dt) {
      t += dt;
      if (!lit && t > 0.05) { lit = true; lights.add(0, -8, 80, C[4], 0.45, 1.2); }
      lights.update(dt);
    },
    drawBack(p) {
      ring(p, (g) => Math.sin(g) < 0);
      for (const n of notes) if (n.back) note(p, n);
    },
    draw(p) {
      ring(p, (g) => Math.sin(g) >= 0);
      for (const n of notes) if (!n.back) note(p, n);
      p.glow(0, -2, RAD, C[4], 0.18 * (1 - smooth(1.0, 1.9, t)) * clamp(t / 0.3));
      lights.draw(p);
    },
  };
}
