-- TS판과 같은 결과가 나오는지: scripts/parity.ts가 낸 입력으로 Lua를 돌려 값을 비트 단위로 견준다.
-- 저장소 맨 위에서: node scripts/parity.ts > love/test/cases.lua && luajit love/test/parity.lua
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
package.loaded['core.extra'] = { on = false } -- 웹판에 없는 내용은 끈다
local B = require 'core.battle'
local U = require 'core.data.units'
local T = require 'core.data.traits'
local EN = require 'core.data.enemies'
local Rn = require 'core.rng'
local R = require 'core.run'
local Meta = require 'core.meta'
local Hero = require 'core.heroes'
local Bot = require 'test.bot'
local EV = require 'core.data.events'
local A = require 'core.data.augments'
local rand, pick = Rn.rand, Rn.pick
local floor = math.floor

local cases = dofile(arg and arg[1] or 'love/test/cases.lua')
local failed = 0

local function section(name, list, check)
  local ok, bad = 0, 0
  for i, c in ipairs(list) do
    local why = check(c)
    if why then
      bad = bad + 1
      if bad <= 8 then print(('  %s #%d: %s'):format(name, i, why)) end
    else ok = ok + 1 end
  end
  print(('%s: 같음 %d / %d'):format(name, ok, #list))
  failed = failed + bad
end

local function g17(v) return type(v) == 'number' and ('%.17g'):format(v) or tostring(v) end
local function copy(a)
  local o = {}
  for i, v in ipairs(a) do o[i] = v end
  return o
end

local function runTrace(b)
  local trace, k = {}, 0
  while not b.done and k < 60 * 80 do
    b:step(B.STEP)
    if k % 60 == 59 then
      local s = 0
      for _, f in ipairs(b.fighters) do s = s + f.hp + f.x + f.y end
      trace[#trace + 1] = s
    end
    k = k + 1
  end
  return trace
end

-- 전투 결과 견주기: 1초마다 요약값 → 승패·시간 → 유닛별 값
local function sameBattle(b, trace, ex)
  for i, v in ipairs(ex.trace) do
    if trace[i] ~= v then return ('%d초째부터 갈라짐 (%s / %s)'):format(i, g17(trace[i]), g17(v)) end
  end
  if b.win ~= ex.win or b.t ~= ex.t or #b.fighters ~= #ex.fighters then
    return ('결과 win %s/%s t %s/%s 유닛 %d/%d'):format(tostring(b.win), tostring(ex.win), g17(b.t), g17(ex.t), #b.fighters, #ex.fighters)
  end
  for i, e in ipairs(ex.fighters) do
    local f = b.fighters[i]
    if f.tpl.id ~= e.id or f.alive ~= e.alive or f.hp ~= e.hp or f.x ~= e.x or f.y ~= e.y or f.dealt ~= e.dealt or f.taken ~= e.taken then
      return ('유닛 %d %s hp %s / %s'):format(i, e.id, g17(f.hp), g17(e.hp))
    end
  end
end

-- ── battles: 전투·유닛·특성·적·웨이브
section('전투', cases.battles, function(c)
  local ex = c.expect
  local wave = EN.makeWave(c.r, Rn.mkRng(c.wseed), c.elites)
  if wave.label ~= ex.label or #wave.spawns ~= #ex.spawns then return 'wave ' .. wave.label .. ' / ' .. ex.label end
  for i, sp in ipairs(ex.spawns) do
    local w = wave.spawns[i]
    if w.tpl ~= sp.tpl or w.cell ~= sp.cell or w.mult ~= sp.mult or w.aff ~= sp.aff then return 'spawn ' .. i end
  end
  local mods = {}
  for _, x in ipairs(c.traits) do mods[#mods + 1] = T.TRAITS[x.id].mod(x.tier, x.x) end
  local b = B.new({ [0] = mods, [1] = {} }, c.seed)
  for _, u in ipairs(c.team) do local x, y = B.cellXY(u.cell, 0); b:add(U.UNIT[u.tpl], u.star, 0, x, y) end
  for _, sp in ipairs(wave.spawns) do
    local x, y = B.cellXY(sp.cell, 1)
    local f = b:add(EN.ENEMIES[sp.tpl], sp.star or 1, 1, x, y, sp.mult)
    if sp.aff then EN.applyAffix(f, sp.aff) end
    if sp.armor then f.armor = f.armor + sp.armor end
  end
  b:start()
  return sameBattle(b, runTrace(b), ex)
end)

-- ── builds: 아이템·증강체·공명·진화·나만의 영웅·위험도
local ALL = {}
for i, u in ipairs(Meta.UNLOCKS) do ALL[i] = u.id end
section('편성', cases.builds, function(c)
  local ex = c.expect
  Hero.registerHeroes(c.hero and { c.hero } or {})
  local s = R.newRun({ unlocked = ALL, heat = c.heat }, c.runSeed)
  s.round = c.r
  s.wave = EN.makeWave(c.r, Rn.mkRng(c.wseed), c.elites)
  s.units = {}
  for k, u in ipairs(c.team) do s.units[k] = { id = k, tpl = u.tpl, star = u.star, items = copy(u.items), pos = u.cell, bonus = u.bonus } end
  s.augments = copy(c.augs)
  s.xp = c.xp
  s.bonusSlots = c.bonusSlots
  if c.r > 15 then s.endless = { won = 0, elite = 0, fresh = 0 } end
  local syn = {}
  for i, x in ipairs(R.synergies(s)) do syn[i] = x.id .. x.tier .. 'x' .. x.x end
  if table.concat(syn, ' ') ~= table.concat(ex.syn, ' ') then return '시너지 ' .. table.concat(syn, ' ') .. ' / ' .. table.concat(ex.syn, ' ') end
  local b = R.buildBattle(s)
  if b.limit ~= ex.limit then return 'limit ' .. b.limit .. ' / ' .. ex.limit end
  local why = sameBattle(b, runTrace(b), ex)
  if why then
    local ids = {}
    for _, u in ipairs(c.team) do ids[#ids + 1] = u.tpl .. u.star .. (#u.items > 0 and '[' .. table.concat(u.items, '+') .. ']' or '') end
    return ('R%d [%s] 증강 %s: %s'):format(c.r, table.concat(ids, ' '), table.concat(c.augs, ','), why)
  end
  local sum = R.summarize(s, b)
  if #sum.dmg ~= #ex.dmg or sum.loot ~= ex.loot then return '집계 ' .. #sum.dmg .. ' / ' .. #ex.dmg end
  for i, d in ipairs(ex.dmg) do
    local m = sum.dmg[i]
    if m.id ~= d.id or m.v ~= d.v or m.n ~= d.n then return ('집계 %d %s / %s'):format(i, m.id, d.id) end
  end
end)
Hero.registerHeroes({})

-- ── runs: 봇이 한 판 전체를 둔다
local KEYS = { 'r', 'g', 'l', 'x', 'rs', 'ws', 'as', 't', 'w', 'u', 'bo', 'it', 'au', 'q', 'ob' }
local function snap(s, b)
  local bo = 0
  for _, u in ipairs(s.units) do bo = bo + u.bonus end
  local w = 'peace'
  if b then w = b.win end
  return {
    r = s.round, g = s.gold, l = s.lives, x = s.xp, rs = s.rng.s, ws = s.wrng.s, as = s.arng.s, t = b and b.t or -1, w = w,
    u = #s.units, bo = bo, it = #s.items, au = #s.augments, q = table.concat(s.queue, ','), ob = s.over or '',
  }
end
-- 무작위로 고르는 봇: scripts/parity.ts의 wildPick·wildTurn과 난수를 같은 순서로 뽑는다 (순번은 TS 0부터 → +1)
local function wildPick(s, h)
  local guard = 0
  while #s.queue > 0 and not s.over do
    if guard > 50 then return false end
    guard = guard + 1
    local q = s.queue[1]
    if q == 'commander' then R.pickCmd(s, pick(h, s.cmdChoices))
    elseif q == 'path' then R.pickPath(s, floor(rand(h) * #s.paths) + 1)
    elseif q == 'room' then
      local k = s.room and s.room.kind
      if k == 'rest' then
        if R.rest(s, pick(h, { 'life', 'train', 'study' })) then R.rest(s, 'study') end
      elseif k == 'event' then
        local n = #EV.EVENT[s.room.event].choices
        if R.eventPick(s, floor(rand(h) * n) + 1) then
          local j = 1
          while j <= n and R.eventPick(s, j) do j = j + 1 end
        end
      else
        if s.offers then for i = 1, #s.offers do if rand(h) < 0.6 then R.buyOffer(s, i) end end end
        R.leaveShop(s)
      end
    elseif R.isAugQ(q) then
      if s.augRerolls > 0 and rand(h) < 0.3 then R.rerollAugs(s) end
      R.pickAug(s, pick(h, s.augChoices))
    else R.pickReward(s, floor(rand(h) * #s.rewardChoices) + 1) end
  end
  return true
end
local function wildTurn(s, h)
  if rand(h) < 0.3 then R.buyXp(s) end
  if rand(h) < 0.5 then R.useCmd(s) end
  for i = 1, #s.shop do if rand(h) < 0.4 then R.buy(s, i) end end
  if rand(h) < 0.3 then R.reroll(s) end
  for _ = 1, 2 do
    if #s.units == 0 then break end
    local u = pick(h, s.units)
    local dest = nil
    if rand(h) >= 0.25 then dest = floor(rand(h) * 12) end
    R.move(s, u.id, dest)
  end
  if #s.units > 1 and rand(h) < 0.15 then R.sell(s, pick(h, s.units).id) end
  for _ = 1, #s.items do
    local board = R.boardOf(s)
    if #board == 0 or rand(h) < 0.3 then break end
    local idx = floor(rand(h) * #s.items) + 1
    R.equip(s, idx, pick(h, board).id)
  end
  Bot.turn(s, true)
end
local function playWild(s, h, each, limit)
  for _ = 1, limit do
    if s.over then break end
    if not wildPick(s, h) then each(nil, nil, 'stuck'); break end
    if s.over then break end
    wildTurn(s, h)
    local b = Bot.round(s)
    each(s, b)
  end
end

local wins, games = {}, {}
section('한 판', cases.runs, function(c)
  local s = c.daily and R.newDaily(c.daily) or R.newRun({ unlocked = c.unlocked, heat = c.heat }, c.seed)
  local h = Rn.mkRng(require('bit').bxor(c.seed, 0x5eed))
  local rounds = {}
  local function each(st, b, stuck) rounds[#rounds + 1] = stuck == 'stuck' and { r = -1 } or snap(st, b) end
  local function go(n)
    if c.mode == 'wild' then playWild(s, h, each, n) else Bot.play(s, c.mode == 'smart', each, n) end
  end
  go(60)
  local won = s.over == 'win'
  games[c.mode] = (games[c.mode] or 0) + 1
  if won then wins[c.mode] = (wins[c.mode] or 0) + 1 end
  local m = Meta.default()
  local shards = Meta.settle(m, s) -- 15R 클리어·패배 때 정산
  if won then R.goEndless(s); go(8); shards = shards + 1000 * Meta.settle(m, s) end -- 무한 원정 끝 정산 (그 뒤 몫만)
  local tag = c.mode .. (c.daily and ' 일일 ' .. c.daily or '')
  for i, ex in ipairs(c.rounds) do
    local got = rounds[i]
    if not got then return ('%s: %d라운드째 기록 없음 (Lua %d / TS %d)'):format(tag, i, #rounds, #c.rounds) end
    for _, k in ipairs(KEYS) do
      if got[k] ~= ex[k] then return ('%s: %d번째 라운드(R%s) %s %s / %s'):format(tag, i, tostring(ex.r), k, g17(got[k]), g17(ex[k])) end
    end
  end
  if #rounds ~= #c.rounds then return ('%s: 라운드 수 %d / %d'):format(tag, #rounds, #c.rounds) end
  local ex = c.expect
  for _, k in ipairs({ 'round', 'gold', 'lives', 'xp' }) do
    if s[k] ~= ex[k] then return ('%s: 끝 %s %s / %s'):format(tag, k, g17(s[k]), g17(ex[k])) end
  end
  if (s.over or '') ~= ex.over or (s.cmd or '') ~= ex.cmd then return tag .. ': 끝 over/cmd' end
  if table.concat(s.augments, ',') ~= ex.augments or table.concat(s.items, ',') ~= ex.items then return tag .. ': 끝 증강체·가방' end
  if #s.units ~= #ex.units then return tag .. ': 끝 유닛 수' end
  for i, e in ipairs(ex.units) do
    local u = s.units[i]
    if u.id ~= e.id or u.tpl ~= e.tpl or u.star ~= e.star or (u.pos or -1) ~= e.pos or u.bonus ~= e.bonus or table.concat(u.items, ',') ~= e.items then
      return ('%s: 끝 유닛 %d %s / %s'):format(tag, i, u.tpl, e.tpl)
    end
  end
  for k, v in pairs(ex.stats) do if s.stats[k] ~= v then return tag .. ': 끝 stats.' .. k end end
  if #s.notes ~= #ex.notes then return ('%s: 알림 수 %d / %d'):format(tag, #s.notes, #ex.notes) end
  for i, v in ipairs(ex.notes) do if s.notes[i] ~= v then return ('%s: 알림 %d "%s" / "%s"'):format(tag, i, s.notes[i], v) end end
  -- 영구 성장 정산
  if shards ~= ex.shards then return ('%s: 별조각 %s / %s'):format(tag, g17(shards), g17(ex.shards)) end
  for k, v in pairs(ex.meta) do
    if k == 'daily' then
      for dk, dv in pairs(v) do if (m.daily or {})[dk] ~= dv then return tag .. ': 정산 daily.' .. dk end end
    elseif m[k] ~= v then return tag .. ': 정산 ' .. k end
  end
end)
local line = {}
for _, k in ipairs({ 'smart', 'random', 'wild' }) do line[#line + 1] = ('%s %d/%d'):format(k, wins[k] or 0, games[k] or 0) end
print('  15R 클리어: ' .. table.concat(line, ', '))

-- ── sands: 샌드박스 조작 (scripts/parity.ts와 같은 순서로 난수를 뽑는다)
local ENEMY_IDS = {}
for i, t in ipairs(EN.ENEMY_LIST) do ENEMY_IDS[i] = t.id end
local AUG_IDS = {}
for i, a in ipairs(A.AUGMENTS) do AUG_IDS[i] = a.id end
section('샌드박스', cases.sands, function(c)
  local ex = c.expect
  local g = Rn.mkRng(3000 + c.i)
  local s = R.newRun({ unlocked = {} }, floor(rand(g) * 4294967296))
  s.sandbox, s.round, s.gold, s.shop, s.bonusSlots, s.augRerolls, s.queue, s.cmdChoices = true, 10, 0, {}, 12, 0, {}, {}
  s.wave = { label = '샌드박스', kind = 'normal', spawns = {} }
  for _ = 1, 14 do
    local op = floor(rand(g) * 6)
    if op <= 1 then
      local tpl = pick(g, U.UNITS).id
      local cell = floor(rand(g) * 12)
      local star = 1 + floor(rand(g) * 3)
      R.sandAlly(s, tpl, cell, star)
    elseif op == 2 then
      local tpl = pick(g, ENEMY_IDS)
      local cell = floor(rand(g) * 12)
      local star = 1 + floor(rand(g) * 3)
      local aff = nil
      if rand(g) < 0.3 then aff = pick(g, EN.AFFIXES).id end
      R.sandEnemy(s, tpl, cell, star, aff)
    elseif op == 3 then
      if rand(g) < 0.3 then
        local side = rand(g) < 0.5 and 0 or 1
        R.sandErase(s, side, floor(rand(g) * 12))
      else
        local r = 1 + floor(rand(g) * 15)
        local elite = nil
        if rand(g) < 0.3 then elite = pick(g, { 'troll', 'lich', 'gumiho', 'goblinking' }) end
        R.sandWave(s, r, elite)
      end
    elseif op == 4 then R.sandAug(s, pick(g, AUG_IDS))
    else R.sandRound(s, 1 + floor(rand(g) * 15)) end
  end
  local sp, us = {}, {}
  for i, x in ipairs(s.wave.spawns) do sp[i] = x.tpl .. '@' .. x.cell .. '*' .. (x.star or 1) .. (x.aff or '') end
  for i, u in ipairs(s.units) do us[i] = u.tpl .. '@' .. u.pos .. '*' .. u.star end
  if s.round ~= ex.round or s.wave.label ~= ex.label then return '라운드·편성 이름' end
  if table.concat(sp, ',') ~= ex.spawns then return '적 ' .. table.concat(sp, ',') .. ' / ' .. ex.spawns end
  if table.concat(us, ',') ~= ex.units then return '아군 ' .. table.concat(us, ',') .. ' / ' .. ex.units end
  if table.concat(s.augments, ',') ~= ex.augments then return '증강체' end
  local b = R.buildBattle(s)
  return sameBattle(b, runTrace(b), ex)
end)

-- ── seeds: 시드 코드 왕복, 일일 도전 시드·규칙
section('시드', cases.seeds, function(c)
  if R.seedCode(c.n) ~= c.code then return 'code ' .. R.seedCode(c.n) .. ' / ' .. c.code end
  if (R.parseSeed(c.loose) or -1) ~= c.back then return 'parse ' .. c.loose end
  if R.dailySeed(c.date) ~= c.daily then return 'daily ' .. c.date .. ' ' .. R.dailySeed(c.date) .. ' / ' .. c.daily end
  local heat, cmd = R.dailyRules(c.date)
  local ks = {}
  for k in pairs(heat) do ks[#ks + 1] = k end
  table.sort(ks)
  if table.concat(ks, ',') ~= c.heat or cmd ~= c.cmd then return 'rules ' .. table.concat(ks, ',') .. ' ' .. cmd .. ' / ' .. c.heat .. ' ' .. c.cmd end
end)
section('잘못된 시드', cases.badSeeds, function(c)
  if (R.parseSeed(c.c) or -1) ~= c.v then return c.c end
end)

-- ── heroes: 저장분 정리
section('영웅 정리', cases.heroes, function(c)
  local h, ex = Hero.cleanHero(c.raw), c.expect
  if ex == false then return h and '거절해야 함' or nil end
  if not h then return '거절됨' end
  for _, k in ipairs({ 'id', 'name', 'hp', 'atk', 'as', 'range', 'armor', 'crit', 'mana', 'size', 'skill', 'passive' }) do
    if h[k] ~= ex[k] then return ('%s %s / %s'):format(k, g17(h[k]), g17(ex[k])) end
  end
  if table.concat(h.spr, ',') ~= table.concat(ex.spr, ',') or table.concat(h.traits, ',') ~= table.concat(ex.traits, ',') then return 'spr/traits' end
end)

if failed > 0 and os and os.exit then os.exit(1) end
