// 부적: 종이 부적이 돌며 날아와 가슴에 붙고, 주문 글자가 빛나며 둘레에 문양 고리가 돈다. 끝에 아래부터 타들어 재로 흩어진다
import { PAL, fit, clamp, smooth, ease, rng, burst, fly, sparkle, TAU, WHITE, hex } from "../../core/index.js";

export const meta = {
  name: "Talisman",
  desc: "A paper charm spins in and slaps onto the chest with a flash; its ink glyph lights up, a ring of seal marks turns round it, then the paper burns from the bottom up into embers.",
  tags: ["talisman", "charm", "seal", "paper", "stun", "curse", "one-shot"],
  size: [128, 120],
  origin: [64, 100],
  duration: 1.8,
  loop: false,
  fps: 30,
  bg: "ground",
  options: { palette: PAL.gold, paper: ["#5a3a14", "#a8782c", "#dcb45c", "#f4dc96", "#fff6d2"], ink: "#c0242c", seed: 5 },
};

const HIT = 0.16, CX = 0, CY = -26, PW = 9, PH = 20;
const GLYPH = ["...#...", ".#####.", "...#...", ".#.#.#.", "..###..", "...#...", ".#####.", "..#.#..", ".#...#.", "...#...", "..###..", ".#.#.#."];

export function draw(p, t, o) {
  const C = fit(o.palette, 8), PP = fit(o.paper, 5), INK = hex(o.ink);
  if (t < HIT) { // 날아오기: 왼쪽에서 돌며 (폭이 cos로 접혔다 펴진다)
    const u = t / HIT, x = -42 * (1 - ease.outQuad(u)), y = CY - 10 * (1 - u), w = Math.max(1, Math.abs(Math.cos(u * TAU * 1.5)) * PW);
    p.rect(x - w / 2, y - PH / 2, w, PH, PP[3]);
    p.rect(x - w / 2, y - PH / 2, w, 1, PP[4]);
    for (let i = 1; i < 4; i++) p.px(x - 6 * i, y + (i % 2), C[5], 0.6 - i * 0.15);
    return;
  }
  const a = t - HIT, burnY = CY + PH / 2 - (PH + 4) * smooth(0.75, 1.2, a); // 이 줄 아래는 탔다
  const x0 = CX - Math.floor(PW / 2), y0 = CY - PH / 2, flut = a > 0.2 && Math.floor(a * 12) % 2 ? 1 : 0;
  // 문양 고리: 부적 둘레를 천천히 돈다
  const rk = clamp(a / 0.12) * (1 - smooth(0.9, 1.25, a)), rr = 15 + 4 * ease.outQuart(clamp(a / 0.2));
  if (rk > 0) {
    p.ring(CX, CY, rr, 1, C[5], rk);
    for (let i = 0; i < 8; i++) {
      const b = a * 1.6 + (i * TAU) / 8, x = CX + Math.cos(b) * (rr + 3), y = CY + Math.sin(b) * (rr + 3);
      p.rect(x - 1, y - 1, 2, 2, i % 2 ? C[6] : C[4], rk);
    }
    p.glow(CX, CY, rr + 10, C[4], 0.3 * rk);
  }
  // 종이와 글자 (탄 줄 아래는 지우고, 탄 가장자리는 붉은 불씨)
  p.shade(x0 - 1, y0 - 1, x0 + PW + 1, y0 + PH + 1, (x, y) => {
    const lx = Math.floor(x - x0), ly = Math.floor(y - y0);
    const wob = ly > PH - 5 ? flut : 0;
    const qx = lx - wob;
    if (qx < 0 || qx >= PW || ly < 0 || ly >= PH) return;
    if (y > burnY + 1) return;
    if (y > burnY - 1) return rng(o.seed, lx, ly).next() < 0.5 ? hex("#ff9a2a") : hex("#ffe27a");
    const gy = ly - 4, gx = qx - 1, g = GLYPH[gy] && GLYPH[gy][gx] === "#";
    if (g) return a < 0.06 ? WHITE : INK;
    if (ly === 1 || ly === PH - 2) return INK; // 위아래 붉은 띠
    return qx === 0 ? PP[2] : qx === PW - 1 ? PP[1] : PP[3];
  });
  if (a < 0.75) {
    const k = 0.5 + 0.5 * Math.sin(a * 14);
    for (let gy = 0; gy < GLYPH.length; gy++) for (let gx = 0; gx < 7; gx++)
      if (GLYPH[gy][gx] === "#" && y0 + 4 + gy < burnY - 1) p.light(x0 + 1 + gx, y0 + 4 + gy, C[6], 0.25 + 0.25 * k);
    p.glow(CX, CY, 12, C[6], 0.3);
  }
  // 붙는 순간의 섬광
  if (a < 0.1) {
    const q = a / 0.1;
    p.glow(CX, CY, 30, WHITE, 0.6 * (1 - q));
    sparkle(p, CX + 6, CY - 10, 5 * (1 - q), WHITE, C[6], 0.6);
  }
  // 타는 동안 오르는 불씨, 끝에 흩어지는 재
  burst(18, o.seed, (r, i) => {
    const b0 = 0.75 + (i / 18) * 0.4, age = a - b0, life = r.range(0.3, 0.45);
    if (age < 0 || age > life) return;
    const [x, y] = fly(CX + r.range(-4, 4), CY + PH / 2 - (PH + 4) * ((i / 18)), r.range(-14, 14), -r.range(30, 60), age, -40, 1.5);
    p.px(x, y, age / life < 0.4 ? hex("#ffe27a") : age / life < 0.7 ? hex("#ff8a2a") : hex("#6a4a3a"));
    p.light(x, y, hex("#ff8a2a"), 0.4 * (1 - age / life));
  });
}
