// 그물: 접힌 그물이 비스듬히 날아와 펼쳐지며 몸을 덮고, 조여들어 버둥거리다 해어져 사라진다
import { PAL, fit, clamp, smooth, ease, rng, TAU, WHITE, hex } from "../../core/index.js";

export const meta = {
  name: "Net throw",
  desc: "A weighted net: a folded bundle arcs in, flies open and drops over the target, cinches tight with its weights swinging, shakes as the target struggles, then frays and falls away.",
  tags: ["net", "web", "snare", "bind", "stun", "one-shot"],
  size: [128, 112],
  origin: [64, 96],
  duration: 1.7,
  loop: false,
  fps: 30,
  bg: "ground",
  options: { palette: PAL.wood, seed: 2 },
};

const LAND = 0.24, TOP = -48;

export function draw(p, t, o) {
  const C = fit(o.palette, 7), f = Math.floor(t * 30 + 1e-6);
  if (t < LAND) {
    // 날아오는 그물 뭉치: 왼쪽 위에서 포물선으로, 돌며 점점 벌어진다
    const u = t / LAND, x = -54 * (1 - u), y = -78 + 40 * u - 26 * Math.sin(u * Math.PI) * 0.3, s = 3 + 14 * ease.inQuad(u), a = u * TAU * 1.5;
    for (let i = 0; i < 6; i++) {
      const b = a + (i * TAU) / 6, x1 = x + Math.cos(b) * s, y1 = y + Math.sin(b) * s * 0.6;
      p.line(x, y, x1, y1, i % 2 ? C[4] : C[5]);
      p.px(x1, y1, C[2]);
    }
    p.circle(x, y, 2, C[3]);
    return;
  }
  const a = t - LAND, cinch = ease.outQuart(clamp(a / 0.3)), fade = 1 - smooth(1.15, 1.6, t);
  if (fade <= 0) return;
  const jit = a > 0.3 && a < 0.95 && f % 4 < 2 ? (f % 8 < 4 ? 1 : -1) : 0; // 버둥거림
  const half = (y) => { // 종 모양: 위는 좁고 아래로 벌어지며, 덮자마자 아래가 조여든다
    const v = clamp((y - TOP) / -TOP), bottom = 30 - 9 * cinch, drop = smooth(0, 0.08, a);
    return (8 + (bottom - 8) * Math.sqrt(v)) * (0.6 + 0.4 * drop);
  };
  const top = TOP - 6 * (1 - smooth(0, 0.08, a));
  p.shade(-34, top - 2, 34, 2, (x, y, out) => {
    const yy = y, xx = x - jit * clamp((yy - top) / 30), h = half(yy);
    if (yy < top || yy > 0.5 || Math.abs(xx) > h + 0.5) return;
    const d1 = (xx + yy * 0.75) / 7, d2 = (xx - yy * 0.75) / 7;
    const e1 = Math.abs(d1 - Math.round(d1)), e2 = Math.abs(d2 - Math.round(d2)), edge = Math.abs(xx) > h - 1;
    const r = rng(o.seed, Math.round(d1), Math.round(d2)), torn = t > 1.1 && r.next() < smooth(1.1, 1.5, t) * 1.3;
    if (torn) return;
    if (edge) { out.c = yy > -2 ? C[2] : C[3]; out.a = fade; return; }
    if (e1 < 0.12 && e2 < 0.12) { out.c = C[6]; out.a = fade; return; } // 매듭
    if (e1 < 0.08 || e2 < 0.08) { out.c = xx < -h * 0.3 ? C[5] : xx < h * 0.4 ? C[4] : C[3]; out.a = fade; }
  });
  // 아래 가장자리의 추: 떨어지며 흔들리다 바닥에 닿는다
  for (let i = -3; i <= 3; i++) {
    const h = half(0), x = (i / 3) * h - jit * 0.5 + Math.sin(a * 18 + i) * 2 * (1 - cinch), y = -1 - 3 * (1 - smooth(0, 0.2, a));
    p.circle(x, y, 1.2, C[1], fade);
    p.px(x - 0.5, y - 0.5, C[3]);
  }
  // 덮는 순간: 흰 테두리 한 번, 양옆 흙먼지
  if (a < 0.06) p.glow(0, -24, 26, C[6], 0.5);
  if (a < 0.5) for (const s of [-1, 1]) {
    const k = a / 0.5;
    p.disc(s * (16 + 14 * k), -3 - 4 * k, 3 + 4 * k, hex("#7a6a5a"), 0.4 * (1 - k));
  }
  if (a < 0.6 && f % 10 === 0) p.glow(0, -20, 12, WHITE, 0.15);
}
