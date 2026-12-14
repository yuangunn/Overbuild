// 포효: 가슴에서 음파 고리 셋이 양옆으로 터져 나가며 가늘어지고, 바닥 충격 고리가 흙먼지를 밀어낸다
import { Particles, Lights, P, PF, Rng, PAL, fit, band, flare, clamp, ease, TAU, WHITE, hex, mix } from "../../core/index.js";

export const meta = {
  name: "Roar wave",
  desc: "A roar from the chest: three sound rings burst out both ways as bright arcs that thin as they spread, a shock ring runs over the floor pushing dust, flecks are blown outward.",
  tags: ["roar", "shout", "sound", "shockwave", "aoe", "one-shot"],
  size: [264, 128],
  origin: [132, 104],
  duration: 1.5,
  loop: false,
  fps: 30,
  bg: "ground",
  options: { palette: PAL.ember, reach: 92, seed: 3 },
};

const CY = -24, PULSE = [0.02, 0.13, 0.24], DUST = hex("#6e6382");

export function create(o) {
  const C = fit(o.palette, 7), R = new Rng(o.seed), REACH = o.reach, floor = () => 0;
  const ps = new Particles({ rng: R, ground: floor, sparks: [WHITE, C[6], C[5], C[3]] }), lights = new Lights();
  const front = (t) => 6 + REACH * ease.outCubic(clamp((t - 0.02) / 0.45));
  let t = 0, burst = false;
  return {
    update(dt) {
      t += dt;
      if (!burst && t >= 0.02) {
        burst = true;
        lights.add(0, CY, 70, C[4], 0.6, 0.35);
        lights.add(0, CY, 18, WHITE, 0.5, 0.06);
        for (let i = 0; i < 26; i++) {
          const s = R.chance(0.5) ? 1 : -1, a = R.range(-0.7, 0.7), sp = R.range(160, 320);
          ps.spawn(P.SPARK, s * 6, CY + R.range(-6, 6), s * Math.cos(a) * sp, Math.sin(a) * sp, R.range(0.15, 0.4));
        }
      }
      const fr = front(t);
      if (t > 0.03 && t < 0.5)
        for (const s of [-1, 1]) {
          if (R.chance(60 * dt)) ps.spawn(P.SMOKE, s * fr + R.range(-3, 3), -R.range(1, 4), s * R.range(15, 45), -R.range(5, 20), R.range(0.4, 0.7), mix(DUST, C[3], 0.25), R.range(3, 5));
          if (R.chance(30 * dt)) ps.spawn(P.GRIT, s * fr, -1, s * R.range(20, 70), -R.range(50, 140), R.range(0.6, 1.0), mix(DUST, C[2], 0.4));
        }
      ps.update(dt);
      lights.update(dt);
    },
    drawBack(p) {
      const u = (t - 0.02) / 0.45;
      if (u > 0 && u < 1) band(p, 0, 0.5, front(t), 0.18, Math.max(2, 12 * (1 - u)), 1.1 - u, [C[1], C[2], C[4], C[6]], (g) => Math.sin(g) < 0, u < 0.12);
      ps.draw(p, "back");
    },
    draw(p) {
      const u = (t - 0.02) / 0.45;
      if (u > 0 && u < 1) band(p, 0, 0.5, front(t), 0.18, Math.max(2, 12 * (1 - u)), 1.1 - u, [C[1], C[2], C[4], C[6]], (g) => Math.sin(g) >= 0, u < 0.12);
      // 음파: 양옆으로 벌어지는 활 모양 고리. 갓 나온 것은 희고 두껍고, 멀어질수록 가늘고 어두워진다
      for (const t0 of PULSE) {
        const v = (t - t0) / 0.55;
        if (v <= 0 || v >= 1) continue;
        const r = 8 + (REACH * 0.85) * ease.outQuart(v), w = Math.max(1, 3.5 * (1 - v)), span = Math.min(0.75, Math.asin(Math.min(1, 20 / r)));
        const c = v < 0.12 ? WHITE : v < 0.35 ? C[6] : v < 0.65 ? C[5] : C[4], a = 1 - v * v;
        for (const s of [0, Math.PI]) {
          p.arc(0, CY, r, w, s - span, s + span, c, a);
          if (v < 0.6) p.arc(0, CY, r - w - 1, 1, s - span * 0.8, s + span * 0.8, C[3], a * 0.6);
          p.glow(Math.cos(s) * r, CY, 18, C[4], 0.3 * (1 - v));
        }
      }
      const a = t - 0.02;
      if (a >= 0 && a < 0.18) {
        const q = a / 0.18;
        flare(p, 0, CY, 30 * Math.pow(1 - q, 1.4), 1 - q, C);
        p.glow(0, CY, 34, C[5], 0.3 * (1 - q));
      }
      ps.draw(p, "front");
      lights.draw(p);
    },
  };
}
