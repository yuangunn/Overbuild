// LÖVE판 비교 기준: 같은 시드·같은 입력으로 TS를 돌려 입력과 결과를 Lua 표로 낸다.
// node scripts/parity.ts [판 수 배율] > love/test/cases.lua && luajit love/test/parity.lua
//  battles: 무작위 편성·시너지 전투 (battle·유닛·특성·적·웨이브)
//  builds:  아이템·증강체·공명·진화·나만의 영웅·위험도를 섞어 run.buildBattle로 만든 전투
//  runs:    봇이 한 판을 처음부터 끝까지 (상점·합체·갈림길·사건·전리품·사령관·일일 도전·무한 원정·정산).
//           wild 판은 봇이 안 가는 길(아무 문·아무 선택지·상인 구매·휴식·증강체 새로고침·이동·판매·장착)을 무작위로 고른다
//  sands:   샌드박스 조작 뒤 전투
//  seeds:   시드 코드·일일 도전 규칙
//  heroes:  나만의 영웅 저장분 정리(cleanHero)
import { Battle, STEP } from '../src/core/battle.ts'
import { UNITS, UNIT } from '../src/core/data/units.ts'
import { TRAITS, TRAIT_IDS } from '../src/core/data/traits.ts'
import { ENEMIES, ELITES, AFFIXES, makeWave, applyAffix } from '../src/core/data/enemies.ts'
import { EVENT } from '../src/core/data/events.ts'
import { ITEM } from '../src/core/data/items.ts'
import { AUGMENTS, RESONANCES } from '../src/core/data/augments.ts'
import { EVOS } from '../src/core/data/evolutions.ts'
import { HEAT } from '../src/core/data/heat.ts'
import { mkRng, rand, pick, shuffle, type Rng } from '../src/core/rng.ts'
import * as R from '../src/core/run.ts'
import { UNLOCKS, settle, type Meta } from '../src/core/meta.ts'
import { cleanHero, registerHeroes, SKILL_SRC, PASSIVES, type HeroDef } from '../src/core/heroes.ts'
import { botPick, botTurn, playRound } from './bot.ts'

const lua = (v: unknown): string =>
  Array.isArray(v) ? `{${v.map(lua).join(',')}}`
  : v && typeof v === 'object' ? `{${Object.entries(v).filter(([, x]) => x !== undefined && x !== null).map(([k, x]) => `[${/^\d+$/.test(k) ? k : JSON.stringify(k)}]=${lua(x)}`).join(',')}}`
  : typeof v === 'string' ? JSON.stringify(v)
  : typeof v === 'number' && !Number.isFinite(v) ? (Number.isNaN(v) ? '(0/0)' : v > 0 ? 'math.huge' : '-math.huge')
  : String(v)

const K = +((globalThis as { process?: { argv: string[] } }).process?.argv[2] ?? 1)
const sumOf = (b: Battle) => b.fighters.reduce((s, f) => s + f.hp + f.x + f.y, 0)
const fighters = (b: Battle) => b.fighters.map(f => ({ id: f.tpl.id, alive: f.alive, hp: f.hp, x: f.x, y: f.y, dealt: f.dealt, taken: f.taken }))
// 1초마다 전장 전체 요약값 (어긋나면 몇 초째부터인지 찾는다)
function runTrace(b: Battle) {
  const trace: number[] = []
  for (let k = 0; !b.done && k < 60 * 80; k++) {
    b.step(STEP)
    if (k % 60 === 59) trace.push(sumOf(b))
  }
  return trace
}

// ── battles
const battles = []
for (let i = 0; i < 300 * K; i++) {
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
  for (const u of team) { const { x, y } = R.cellXY(u.cell, 0); b.add(UNIT[u.tpl], u.star, 0, x, y) }
  for (const sp of wave.spawns) {
    const { x, y } = R.cellXY(sp.cell, 1)
    const f = b.add(ENEMIES[sp.tpl], sp.star ?? 1, 1, x, y, sp.mult)
    if (sp.aff) applyAffix(f, sp.aff)
    if (sp.armor) f.armor += sp.armor
  }
  b.start()
  const trace = runTrace(b)
  battles.push({
    r, wseed, elites, team, traits, seed,
    expect: {
      label: wave.label, spawns: wave.spawns.map(sp => ({ tpl: sp.tpl, cell: sp.cell, mult: sp.mult, aff: sp.aff })),
      win: b.win, t: b.t, trace, fighters: fighters(b),
    },
  })
}

// ── builds
const ALL = UNLOCKS.map(u => u.id)
const ITEM_IDS = Object.keys(ITEM)
const AUG_IDS = AUGMENTS.map(a => a.id)
const PASSIVE_IDS = Object.keys(PASSIVES)
const randHero = (g: ReturnType<typeof mkRng>, id: string) => cleanHero({
  id, name: '시험 영웅', spr: ['Humanoid', 6, 4], traits: shuffle(g, [...TRAIT_IDS]).slice(0, 1 + Math.floor(rand(g) * 2)),
  hp: 100 + rand(g) * 4000, atk: 5 + rand(g) * 200, as: 0.2 + rand(g) * 2, range: 1 + Math.floor(rand(g) * 6), armor: rand(g) * 150,
  crit: rand(g), mana: 20 + rand(g) * 180, size: 0.55 + rand(g) * 0.55, skill: pick(g, SKILL_SRC).id, passive: pick(g, PASSIVE_IDS),
})!
const builds = []
for (let i = 0; i < 300 * K; i++) {
  const g = mkRng(5000 + i)
  const runSeed = Math.floor(rand(g) * 2 ** 32)
  const r = 1 + Math.floor(rand(g) * 22)
  const wseed = Math.floor(rand(g) * 2 ** 31)
  const elites = { 5: pick(g, ELITES[5]), 10: pick(g, ELITES[10]), 15: 'boss' }
  const hero: HeroDef | null = rand(g) < 0.25 ? randHero(g, 'h_p' + i) : null
  const pool = hero ? [...UNITS.map(t => t.id), hero.id, hero.id] : UNITS.map(t => t.id)
  const n = 2 + Math.floor(rand(g) * 9)
  const team = shuffle(g, [...Array(12).keys()]).slice(0, n).map(cell => {
    const tpl = pick(g, pool), star = 1 + Math.floor(rand(g) * 3)
    const items = Array.from({ length: Math.floor(rand(g) * 4) }, () => pick(g, ITEM_IDS))
    const e = EVOS[tpl]
    if (e && star === 3 && rand(g) < 0.5) items[0] = e.item
    return { tpl, star, cell, items, bonus: rand(g) < 0.3 ? rand(g) * 0.5 : 0 }
  })
  const augs = shuffle(g, [...AUG_IDS]).slice(0, Math.floor(rand(g) * 6))
  if (rand(g) < 0.4) for (const p of pick(g, RESONANCES).pair) if (!augs.includes(p)) augs.push(p)
  const xp = Math.floor(rand(g) * 80), bonusSlots = Math.floor(rand(g) * 3)
  const heat: Record<string, number> = {}
  if (rand(g) < 0.3) heat.tough = 1 + Math.floor(rand(g) * 3)
  if (rand(g) < 0.2) heat.timer = 1

  registerHeroes(hero ? [hero] : [])
  const s = R.newRun({ unlocked: ALL, heat }, runSeed)
  s.round = r
  s.wave = makeWave(r, mkRng(wseed), elites)
  s.units = team.map((u, k) => ({ id: k + 1, tpl: u.tpl, star: u.star, items: [...u.items], pos: u.cell, bonus: u.bonus }))
  s.augments = [...augs]
  s.xp = xp
  s.bonusSlots = bonusSlots
  if (r > 15) s.endless = { won: 0, elite: 0, fresh: 0 }
  const syn = R.synergies(s).map(x => x.id + x.tier + 'x' + x.x)
  const b = R.buildBattle(s)
  const trace = runTrace(b)
  const sum = R.summarize(s, b)
  builds.push({
    runSeed, r, wseed, elites, hero, team, augs, xp, bonusSlots, heat,
    expect: {
      syn, win: b.win, t: b.t, limit: b.limit, trace, fighters: fighters(b),
      dmg: sum.dmg.map(d => ({ id: d.id, v: d.v, n: d.n })), loot: sum.loot,
    },
  })
}
registerHeroes([])

// ── runs
type S = R.RunState
const snap = (s: S, b: Battle | null) => ({
  r: s.round, g: s.gold, l: s.lives, x: s.xp, rs: s.rng.s | 0, ws: s.wrng!.s | 0, as: s.arng!.s | 0,
  t: b ? b.t : -1, w: b ? b.win : 'peace', u: s.units.length, bo: s.units.reduce((a, u) => a + u.bonus, 0),
  it: s.items.length, au: s.augments.length, q: s.queue.join(','), ob: s.over ?? '',
})
function play(s: S, smart: boolean, rounds: unknown[], limit: number): S {
  for (let k = 0; k < limit && !s.over; k++) {
    botPick(s, smart)
    if (s.over) break
    botTurn(s, smart)
    s = JSON.parse(JSON.stringify(s)) // 매 라운드 저장/불러오기 왕복 (실제 게임과 같게)
    const res = playRound(s)
    rounds.push(snap(s, res?.b ?? null))
  }
  return s
}
// 무작위로 고르는 봇 (Lua판 love/test/parity.lua의 wildPick·wildTurn과 난수를 같은 순서로 뽑는다)
function wildPick(s: S, h: Rng): boolean {
  for (let guard = 0; s.queue.length && !s.over; guard++) {
    if (guard > 50) return false // 고를 수 있는 선택지가 없음
    const q = s.queue[0]
    if (q === 'commander') R.pickCmd(s, pick(h, s.cmdChoices!))
    else if (q === 'path') R.pickPath(s, Math.floor(rand(h) * s.paths!.length))
    else if (q === 'room') {
      const k = s.room?.kind
      if (k === 'rest') { if (R.rest(s, pick(h, ['life', 'train', 'study']))) R.rest(s, 'study') }
      else if (k === 'event') {
        const n = EVENT[s.room!.event!].choices.length
        if (R.eventPick(s, Math.floor(rand(h) * n))) for (let j = 0; j < n && R.eventPick(s, j); j++) { /* 되는 것까지 */ }
      } else { s.offers?.forEach((_, i) => { if (rand(h) < 0.6) R.buyOffer(s, i) }); R.leaveShop(s) }
    } else if (R.isAugQ(q)) {
      if (s.augRerolls > 0 && rand(h) < 0.3) R.rerollAugs(s)
      R.pickAug(s, pick(h, s.augChoices))
    } else R.pickReward(s, Math.floor(rand(h) * s.rewardChoices.length))
  }
  return true
}
function wildTurn(s: S, h: Rng) {
  if (rand(h) < 0.3) R.buyXp(s)
  if (rand(h) < 0.5) R.useCmd(s)
  for (let i = 0; i < s.shop.length; i++) if (rand(h) < 0.4) R.buy(s, i)
  if (rand(h) < 0.3) R.reroll(s)
  for (let k = 0; k < 2 && s.units.length; k++) {
    const u = pick(h, s.units)
    R.move(s, u.id, rand(h) < 0.25 ? null : Math.floor(rand(h) * 12))
  }
  if (s.units.length > 1 && rand(h) < 0.15) R.sell(s, pick(h, s.units).id)
  for (let k = s.items.length; k > 0; k--) {
    const board = R.boardOf(s)
    if (!board.length || rand(h) < 0.3) break
    R.equip(s, Math.floor(rand(h) * s.items.length), pick(h, board).id)
  }
  botTurn(s, true)
}
function playWild(s: S, h: Rng, rounds: unknown[], limit: number): S {
  for (let k = 0; k < limit && !s.over; k++) {
    if (!wildPick(s, h)) { rounds.push({ r: -1 }); break }
    if (s.over) break
    wildTurn(s, h)
    s = JSON.parse(JSON.stringify(s))
    const res = playRound(s)
    rounds.push(snap(s, res?.b ?? null))
  }
  return s
}
const freshMeta = (): Meta => ({ shards: 0, unlocked: [], best: 0, runs: 0, wins: 0, found: [], speed: 1, endless: 0, heat: {}, heatBest: 0, daily: null, seen: [] })
const runs = []
for (let i = 0; i < 200 * K; i++) {
  const g = mkRng(7000 + i)
  const seed = Math.floor(rand(g) * 2 ** 32)
  const mode = i % 5 < 2 ? 'smart' : i % 5 < 4 ? 'random' : 'wild'
  const unlocked = ALL.filter(() => rand(g) < 0.5)
  const heat: Record<string, number> = {}
  for (const h of HEAT) if (rand(g) < 0.15) heat[h.id] = 1 + Math.floor(rand(g) * h.max)
  const daily = rand(g) < 0.1 ? `2026-${1 + Math.floor(rand(g) * 12)}-${1 + Math.floor(rand(g) * 28)}` : undefined
  let s = daily ? R.newDaily(daily) : R.newRun({ unlocked, heat }, seed)
  const h = mkRng(seed ^ 0x5eed)
  const rounds: unknown[] = []
  const go = (n: number) => { s = mode === 'wild' ? playWild(s, h, rounds, n) : play(s, mode === 'smart', rounds, n) }
  go(60)
  const won = s.over === 'win'
  const m = freshMeta()
  let shards = settle(m, s) // 15R 클리어·패배 때 정산
  if (won) { R.goEndless(s); go(8); shards += 1000 * settle(m, s) } // 무한 원정 끝 정산 (그 뒤 몫만)
  runs.push({
    seed, mode, unlocked, heat, daily, won, rounds,
    expect: {
      round: s.round, over: s.over ?? '', gold: s.gold, lives: s.lives, xp: s.xp, cmd: s.cmd ?? '',
      units: s.units.map(u => ({ id: u.id, tpl: u.tpl, star: u.star, pos: u.pos ?? -1, bonus: u.bonus, items: u.items.join(',') })),
      augments: s.augments.join(','), items: s.items.join(','), stats: s.stats, notes: s.notes,
      shards, meta: { shards: m.shards, runs: m.runs, wins: m.wins, best: m.best, endless: m.endless, heatBest: m.heatBest, daily: m.daily ?? undefined },
    },
  })
}

// ── sands: 샌드박스 (newSandbox와 같은 상태에서 조작 열두 번)
const ENEMY_IDS = Object.keys(ENEMIES)
const sands = []
for (let i = 0; i < 60 * K; i++) {
  const g = mkRng(3000 + i)
  const s = R.newRun({ unlocked: [] }, Math.floor(rand(g) * 2 ** 32))
  Object.assign(s, { sandbox: true, round: 10, gold: 0, shop: [], bonusSlots: 12, augRerolls: 0, queue: [], cmdChoices: [] })
  s.wave = { label: '샌드박스', kind: 'normal', spawns: [] }
  for (let k = 0; k < 14; k++) {
    const op = Math.floor(rand(g) * 6)
    if (op <= 1) {
      const tpl = pick(g, UNITS).id, cell = Math.floor(rand(g) * 12), star = 1 + Math.floor(rand(g) * 3)
      R.sandAlly(s, tpl, cell, star)
    } else if (op === 2) {
      const tpl = pick(g, ENEMY_IDS), cell = Math.floor(rand(g) * 12), star = 1 + Math.floor(rand(g) * 3)
      R.sandEnemy(s, tpl, cell, star, rand(g) < 0.3 ? pick(g, AFFIXES).id : undefined)
    } else if (op === 3) {
      if (rand(g) < 0.3) R.sandErase(s, rand(g) < 0.5 ? 0 : 1, Math.floor(rand(g) * 12))
      else R.sandWave(s, 1 + Math.floor(rand(g) * 15), rand(g) < 0.3 ? pick(g, ['troll', 'lich', 'gumiho', 'goblinking']) : undefined)
    } else if (op === 4) R.sandAug(s, pick(g, AUG_IDS))
    else R.sandRound(s, 1 + Math.floor(rand(g) * 15))
  }
  const b = R.buildBattle(s)
  const trace = runTrace(b)
  sands.push({
    i,
    expect: {
      round: s.round, label: s.wave.label, spawns: s.wave.spawns.map(sp => sp.tpl + '@' + sp.cell + '*' + (sp.star ?? 1) + (sp.aff ?? '')).join(','),
      units: s.units.map(u => u.tpl + '@' + u.pos + '*' + u.star).join(','), augments: s.augments.join(','),
      win: b.win, t: b.t, trace, fighters: fighters(b),
    },
  })
}

// ── seeds: 시드 코드 왕복, 일일 도전 시드·규칙
const seeds = Array.from({ length: 50 }, (_, i) => {
  const g = mkRng(100 + i)
  const n = i === 0 ? 0 : i === 1 ? 2 ** 32 - 1 : Math.floor(rand(g) * 2 ** 32)
  const code = R.seedCode(n)
  const date = `20${20 + (i % 10)}-${String(1 + (i % 12)).padStart(2, '0')}-${String(1 + i % 28).padStart(2, '0')}`
  const rules = R.dailyRules(date)
  return { n, code, loose: code.toLowerCase().replace('-', ' '), back: R.parseSeed(code.toLowerCase().replace('-', ' ')) ?? -1, date, daily: R.dailySeed(date), heat: Object.keys(rules.heat).sort().join(','), cmd: rules.cmd }
})
const badSeeds = ['', 'U', '12345678', 'OIL', '!!!'].map(c => ({ c, v: R.parseSeed(c) ?? -1 }))

// ── heroes: 저장분 정리 (범위 밖 수치·없는 특성·긴 이름·꺾쇠·없는 스킬)
const rawHeroes = [
  { id: 'h_a', name: '<b>이름이아주아주아주긴영웅이름</b>', spr: ['Humanoid', 99, -3], traits: ['shadow', 'nope', 'east', 'guard'], hp: 99999, atk: -5, as: 'x', range: 3.7, armor: 30, crit: 0.5, mana: 70, size: 2, skill: 'boss', passive: 'bomb' },
  { id: 'h_b', name: '😀😀😀😀😀😀😀', spr: ['Avian', 2.9, 7], traits: [], hp: '1234', atk: 600, as: 3.5, range: 0, armor: 200, crit: -1, mana: 15, size: 0.3, skill: 'nope', passive: 'nope' },
  { id: 'h_c', name: '', traits: ['beast'], hp: 500, atk: 50, as: 1, range: 2, armor: 10, crit: 0.1, mana: 50, size: 0.7, skill: 'apprentice', passive: 'rebirth' },
  { id: 'x_bad', name: '거절' },
]
const heroes = rawHeroes.map(h => ({ raw: h, expect: cleanHero(h as Partial<HeroDef>) ?? false }))

console.log('-- node scripts/parity.ts 출력 (손대지 말 것)\nreturn ' + lua({ battles, builds, runs, sands, seeds, badSeeds, heroes }))
