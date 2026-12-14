// 비도: 칼이 빙글빙글 돌며 날아간다. 칼날의 잔상이 원을 그리고, 뒤로 바람 줄이 흩어진다
import { PAL, fit, rng, sparkle, TAU, WHITE } from "../../core/index.js";
import { beat } from "../projectiles/_lib.js";

export const meta = {
  name: "Thrown dagger",
  desc: "A throwing knife spinning end over end in flight: a bright blade and dark grip, two fading afterimages tracing its circle, thin wind lines peeling off behind.",
  tags: ["projectile", "knife", "dagger", "throw", "directional", "loop"],
  size: [80, 32],
  origin: [60, 16],
  duration: 0.4,
  loop: true,
  fps: 30,
  bg: "sky",
  options: { palette: PAL.metal, seed: 7 },
};

export function draw(p, t, o) {
  const C = fit(o.palette, 8), D = meta.duration, th = (TAU * 3 * t) / D, left = -meta.origin[0] + 2;
  // 바람 줄
  beat(t, D, 6, o.seed, (r) => r.range(0.1, 0.2), (age, life, r) => {
    const k = age / life, y = r.range(-5, 5), x0 = -6 - age * r.range(150, 220), len = r.range(6, 12) * (0.5 + k);
    if (x0 - len < left) return;
    p.line(x0, y, x0 - len, y, k < 0.5 ? C[5] : C[3], (u) => (u < 0.6 ? 1 : (1 - u) / 0.4) * (1 - k));
  });
  // 잔상 두 개, 그다음 칼
  const knife = (b, al) => {
    const cx = Math.cos(b), sy = Math.sin(b);
    p.line(0, 0, cx * 10, sy * 10, al < 1 ? C[4] : C[6], al);
    if (al === 1) {
      p.line(cx * 1 - sy * 0.8, sy * 1 + cx * 0.8, cx * 9 - sy * 0.8, sy * 9 + cx * 0.8, C[5]);
      p.line(cx * 1, sy * 1, cx * 10, sy * 10, C[7]);
      p.px(cx * 11, sy * 11, WHITE);
      p.line(-cx * 1, -sy * 1, -cx * 5, -sy * 5, C[1]);
      p.px(-cx * 6, -sy * 6, C[3]);
      p.px(-sy * 1.5, cx * 1.5, C[3]);
      p.px(sy * 1.5, -cx * 1.5, C[3]);
    }
  };
  knife(th - 1.0, 0.25);
  knife(th - 0.5, 0.5);
  knife(th, 1);
  p.ring(0, 0, 9, 1, C[3], 0.25);
  if (Math.floor((t / D) * 12) % 4 === 0) sparkle(p, Math.cos(th) * 9, Math.sin(th) * 9, 2, WHITE, C[6], 0.5);
  p.glow(0, 0, 14, C[5], 0.25);
}
