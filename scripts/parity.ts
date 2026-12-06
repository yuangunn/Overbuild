// LÖVE판 비교 기준: 같은 시드·편성으로 TS 전투를 돌려 편성과 결과를 Lua 표로 낸다.
// node scripts/parity.ts [판 수] > love/test/cases.lua && luajit love/test/parity.lua
import { Battle, STEP } from '../src/core/battle.ts'
import { UNITS, UNIT } from '../src/core/data/units.ts'
import { TRAITS, TRAIT_IDS } from '../src/core/data/traits.ts'
import { ENEMIES, ELITES, makeWave, applyAffix } from '../src/core/data/enemies.ts'
import { mkRng, rand, pick, shuffle } from '../src/core/rng.ts'
import { cellXY } from '../src/core/run.ts'

const lua = (v: unknown): string =>
  Array.isArray(v) ? `{${v.map(lua).join(',')}}`
  : v && typeof v === 'object' ? `{${Object.entries(v).filter(([, x]) => x !== undefined).map(([k, x]) => `[${/^\d+$/.test(k) ? k : JSON.stringify(k)}]=${lua(x)}`).join(',')}}`
  : typeof v === 'string' ? JSON.stringify(v)
  : typeof v === 'number' && !Number.isFinite(v) ? (Number.isNaN(v) ? '(0/0)' : v > 0 ? 'math.huge' : '-math.huge')
  : String(v)

const N = +((globalThis as { process?: { argv: string[] } }).process?.argv[2] ?? 300)
const cases = []
for (let i = 0; i < N; i++) {
  const g = mkRng(9000 + i)
  const r = 1 + Math.floor(rand(g) * 15)
  const wseed = Math.floor(rand(g) * 2 ** 31)
  const e5 = pick(g, ELITES[5]), e10 = pick(g, ELITES[10])
  const elites = { 5: e5, 10: e10, 15: 'boss' }
  const wave = makeWave(r, mkRng(wseed), elites)
  const n = 2 + Math.floor(rand(g) * 7)
  const team = shuffle(g, [...Array(12).keys()]).slice(0, n).map(cell => ({ tpl: pick(g, UNITS).id, star: 1 + Math.floor(rand(g) * 3), cell }))
  const cnt: Record<string, number> = {}
  for (const tpl of new Set(team.map(u => u.tpl))) for (const t of UNIT[tpl].traits) cnt[t] = (cnt[t] ?? 0) + 1
  const traits = TRAIT_IDS.map(id => ({ id, tier: TRAITS[id].tiers.filter(k => (cnt[id] ?? 0) >= k).length, x: rand(g) < 0.2 ? 2 : 1 })).filter(x => x.tier)
  const seed = Math.floor(rand(g) * 2 ** 31)

  const b = new Battle([traits.map(x => TRAITS[x.id].mod(x.tier, x.x)), []], seed)
  for (const u of team) { const { x, y } = cellXY(u.cell, 0); b.add(UNIT[u.tpl], u.star, 0, x, y) }
  for (const sp of wave.spawns) {
    const { x, y } = cellXY(sp.cell, 1)
    const f = b.add(ENEMIES[sp.tpl], sp.star ?? 1, 1, x, y, sp.mult)
    if (sp.aff) applyAffix(f, sp.aff)
    if (sp.armor) f.armor += sp.armor
  }
  b.start()
  // 1초마다 전장 전체 요약값 (어긋나면 몇 초째부터인지 찾는다)
  const trace: number[] = []
  for (let k = 0; !b.done && k < 60 * 80; k++) {
    b.step(STEP)
    if (k % 60 === 59) trace.push(b.fighters.reduce((s, f) => s + f.hp + f.x + f.y, 0))
  }
  cases.push({
    r, wseed, elites, team, traits, seed,
    expect: {
      label: wave.label, spawns: wave.spawns.map(sp => ({ tpl: sp.tpl, cell: sp.cell, mult: sp.mult, aff: sp.aff })),
      win: b.win, t: b.t, trace, fighters: b.fighters.map(f => ({ id: f.tpl.id, alive: f.alive, hp: f.hp, x: f.x, y: f.y, dealt: f.dealt, taken: f.taken })),
    },
  })
}
console.log('-- node scripts/parity.ts 출력 (손대지 말 것)\nreturn ' + lua(cases))
