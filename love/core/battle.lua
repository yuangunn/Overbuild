-- 전투 시뮬레이션: src/core/battle.ts를 그대로 옮긴 것. 같은 시드·같은 편성이면 TS판과 결과가 비트 단위로 같다 (love/test/parity.lua).
-- 진영(side)은 0·1 그대로, 배열은 1부터. 계산 순서도 TS와 같게 둔다 (a += b + c 는 a + (b + c)).
local R = require 'core.rng'
local EXTRA = require('core.extra').on -- LÖVE판 확장: 육각 칸 전투·소환 보충과 강화 (웹판 비교 검사는 끈다)
local hypot = R.hypot
local min, max, floor, abs, huge = math.min, math.max, math.floor, math.abs, math.huge

local M = {}
M.W, M.H, M.STEP, M.ROWS = 9, 4, 1 / 60, 4
M.STAR_MULT = { 1, 1.8, 3.24 }
local MAX_T, OVERTIME_T, START_T, CAP = 60, 30, 0.5, 36
local SUMMON_CAP = 10 -- 확장: 한 진영에 함께 있을 수 있는 소환물 수

-- ── 확장: 육각 칸
-- 평평한 위 육각형, 홀수 열이 반 칸 아래(odd-q). 이웃 칸 중심 거리 1, 열 간격 √3/2.
-- 열 0~8, 열마다 줄 0~3. 가운데 열 4를 기준으로 좌우가 똑같고, 전열(2·6열)과 후열(0·8열)이 곧은 세로줄이다.
-- 배치 칸 번호(열*4+줄, 진영마다 3열)는 웹판과 같고, 아군 열 c는 칸 열 c, 적 열 c(0=전열)는 칸 열 6+c.
local HEX = EXTRA
local HX, HN, HD, IDS = {}, {}, {}, {} -- 칸 id → {x, y, c, r} / 이웃 id들 / {id → 걸음 수} / id 목록(차례가 정해진)
local function hid(c, r) return c * 4 + r + 1 end
if HEX then
  local S3 = math.sqrt(3) / 2
  M.W, M.H = 1.2 + 8 * S3, 4.7
  for c = 0, 8 do
    for r = 0, 3 do
      local id = hid(c, r)
      HX[id] = { x = 0.6 + c * S3, y = 0.6 + r + 0.5 * (c % 2), c = c, r = r }
      IDS[#IDS + 1] = id
    end
  end
  for _, a in ipairs(IDS) do
    local ha = HX[a]
    local ra = ha.r - (ha.c - ha.c % 2) / 2
    HN[a], HD[a] = {}, {}
    for _, b in ipairs(IDS) do
      local hb = HX[b]
      local dq, dr = hb.c - ha.c, hb.r - (hb.c - hb.c % 2) / 2 - ra
      local d = (abs(dq) + abs(dr) + abs(dq + dr)) / 2
      HD[a][b] = d
      if d == 1 then HN[a][#HN[a] + 1] = b end
    end
  end
end
M.HEX, M.HX, M.HIDS = HEX, HX, IDS
-- 사거리(칸): 1.5는 2칸 (창)
local function reachOf(f) return max(1, floor(f.range + 0.5)) end
-- 두 유닛 사이 걸음 수 (확장 칸 전투에서만)
function M.hexDist(a, b) return HD[a.cell][b.cell] end
-- 칸 id가 어느 진영 배치 칸인가: 0 아군 · 1 적 · nil 가운데
function M.hexZone(id)
  local h = HX[id]
  if h.c <= 2 then return 0 elseif h.c >= 6 then return 1 end
end
local W, H = M.W, M.H

local function clamp(v, a, b) return max(a, min(b, v)) end
local function dist(a, x, y) return hypot(a.x - x, a.y - y) end
M.clamp, M.dist = clamp, dist

-- 훅 목록을 TS의 for…of처럼 돈다: 도는 중에 붙은 훅도 부른다
local function call(list, name, ...)
  local i = 1
  while list[i] do
    local h = list[i][name]
    if h then h(...) end
    i = i + 1
  end
end
M.call = call

-- 안정 정렬 (JS Array.sort와 같은 결과). cmp는 JS 비교 함수처럼 수를 돌려준다
function M.sort(a, cmp)
  for i = 2, #a do
    local v, j = a[i], i - 1
    while j >= 1 and cmp(a[j], v) > 0 do a[j + 1] = a[j]; j = j - 1 end
    a[j + 1] = v
  end
  return a
end

-- 칸 번호 → 좌표. 플레이어 col 0 = 후열(왼쪽), 적 col 0 = 전열. (run.ts cellXY)
function M.cellXY(cell, side)
  local c = floor(cell / M.ROWS)
  if HEX then
    local r = cell % M.ROWS
    local h = HX[hid(side == 0 and c or 6 + c, r)]
    return h.x, h.y
  end
  return side == 0 and 0.7 + c or 6.3 + c, 0.5 + cell % M.ROWS
end

function M.makeFighter(tpl, star, side, x, y, mult)
  mult = mult or 1
  local m = M.STAR_MULT[star] * mult
  local traits = {}
  for i, t in ipairs(tpl.traits) do traits[i] = t end
  return {
    uid = 0, side = side, tpl = tpl, star = star, name = tpl.name, emoji = tpl.emoji, traits = traits,
    x = x, y = y, size = tpl.boss and 1.15 or (tpl.size or 0.72),
    hp = tpl.hp * m, maxHp = tpl.hp * m, shield = 0,
    atk = tpl.atk * m, as = tpl.as, range = tpl.range, armor = tpl.armor, speed = tpl.speed or 1.8,
    crit = tpl.crit or 0.1, critDmg = 1.5,
    mana = tpl.startMana or 0, maxMana = tpl.mana, manaGain = 1,
    spell = 1, dmgMult = 1, asBonus = 0, lifesteal = 0, overheal = false, skillCrit = false,
    cd = 0.15, retarget = 0, target = nil,
    alive = true, summoned = false, gen = 0, boss = tpl.boss == true,
    stunT = 0, slowT = 0, invulnT = 0, dodge = tpl.dodge or 0, buffs = {}, st = { mult = mult },
    own = tpl.own and tpl.own() or {}, dealt = 0, taken = 0, glow = '', owner = nil,
  }
end

local Battle = {}
Battle.__index = Battle
M.Battle = Battle

-- mods = { [0] = 아군 훅들, [1] = 적 훅들 }
function M.new(mods, seed, slots)
  return setmetatable({
    t = 0, fighters = {}, fx = {}, keepFx = false, counts = {}, maxHit = 0, done = false, win = false,
    mods = mods, slots = slots or 8, limit = 0, q = {}, rng = R.mkRng(seed), uid = 1, seen = {}, occ = {},
  }, Battle)
end

function Battle:r() return R.rand(self.rng) end

function Battle:add(tpl, star, side, x, y, mult)
  local f = M.makeFighter(tpl, star, side, x, y, mult)
  f.uid = self.uid
  self.uid = self.uid + 1
  self.fighters[#self.fighters + 1] = f
  if HEX then -- 놓인 자리에서 가장 가까운 빈 칸에 선다
    self:occupy(f, self:freeCell(x, y, f))
    f.x, f.y = HX[f.cell].x, HX[f.cell].y
  end
  return f
end

-- ── 확장: 칸 차지
-- occ[id] = 그 칸에 선(또는 걸어 들어가는) 유닛. 죽은 유닛이 남아 있어도 빈 칸으로 친다
function Battle:occupy(f, id)
  if f.cell and self.occ[f.cell] == f then self.occ[f.cell] = nil end
  f.cell = id
  self.occ[id] = f
end
function Battle:isFree(id, f)
  local o = self.occ[id]
  return not o or not o.alive or o == f
end
-- (x, y)에서 가장 가까운 빈 칸 (f 자신이 선 칸은 빈 칸으로 친다). 없으면 nil
function Battle:freeCell(x, y, f)
  local best, bd
  for _, id in ipairs(IDS) do
    if self:isFree(id, f) then
      local h = HX[id]
      local dx, dy = h.x - x, h.y - y
      local d = dx * dx + dy * dy -- ^2는 LuaJIT가 번역 전후로 pow·곱셈을 오가 마지막 자리가 달라진다 (같은 시드가 다른 전투가 된다)
      if not bd or d < bd then best, bd = id, d end
    end
  end
  return best
end

function Battle:start()
  for side = 0, 1 do call(self.mods[side], 'onStart', self, side) end
  local fs = {}
  for i, f in ipairs(self.fighters) do fs[i] = f end
  for _, f in ipairs(fs) do call(f.own, 'onBegin', self, f) end
  for _, f in ipairs(self.fighters) do f.hp = f.maxHp end
end

function Battle:overtime() return self.t > OVERTIME_T and 1 + (self.t - OVERTIME_T) * 0.25 or 1 end

function Battle:step(dt)
  dt = dt or M.STEP
  if self.done then return end
  if not self.keepFx then self.fx = {} end
  self.t = self.t + dt
  if #self.q > 0 then
    local due, rest = {}, {}
    for _, e in ipairs(self.q) do
      e.t = e.t - dt
      if e.t <= 0 then due[#due + 1] = e else rest[#rest + 1] = e end
    end
    if #due > 0 then
      self.q = rest
      for _, e in ipairs(due) do e.fn() end
    end
  end
  local n = self.t < START_T and 0 or #self.fighters -- 시작 직후 잠깐은 배치를 보여 준다
  for i = 1, n do
    local f = self.fighters[i]
    if f.alive then self:tick(f, dt) end
  end
  if HEX then self:settle(dt) else self:separate() end
  local a0, a1 = false, false
  for _, f in ipairs(self.fighters) do
    if f.alive then if f.side == 0 then a0 = true else a1 = true end end
  end
  if not a0 or not a1 then self.done = true; self.win = a0
  elseif self.limit ~= 0 and self.t >= self.limit then self.done = true; self.win = false
  elseif self.t >= MAX_T then self.done = true; self.win = self:hpFrac(0) > self:hpFrac(1) end
end

function Battle:tick(f, dt)
  if #f.buffs > 0 then
    local nb = {}
    for _, x in ipairs(f.buffs) do
      x.t = x.t - dt
      if x.t > 0 then nb[#nb + 1] = x end
    end
    f.buffs = nb
  end
  if f.invulnT > 0 then f.invulnT = f.invulnT - dt end
  if f.slowT > 0 then f.slowT = f.slowT - dt end
  if f.stunT > 0 then f.stunT = f.stunT - dt; return end
  if f.cd > 0 then f.cd = f.cd - dt end
  if f.maxMana > 0 and f.mana >= f.maxMana then self:cast(f); return end
  if f.tpl.flee then self:flee(f, dt); return end
  if HEX then return self:hexTick(f, dt) end
  local need = not (f.target and f.target.alive)
  if not need then
    f.retarget = f.retarget - dt
    need = f.retarget <= 0
  end
  if need then
    f.target = self:nearest(f.x, f.y, 1 - f.side)
    f.retarget = 0.5
  end
  local t = f.target
  if not t then return end
  local d = dist(t, f.x, f.y)
  local reach = f.range + (t.size - 0.72) * 0.5
  if d > reach then
    local sp = min(f.speed * (f.slowT > 0 and 0.6 or 1) * dt, d - reach + 0.01)
    f.x = f.x + ((t.x - f.x) / d) * sp
    f.y = f.y + ((t.y - f.y) / d) * sp
  elseif f.cd <= 0 then
    self:attack(f, t)
    f.cd = 1 / self:atkSpeed(f)
  end
end

-- 삼각파 (-1~1, 주기 2π). sin은 V8과 C 라이브러리가 마지막 자리에서 달라 규칙 코드에 쓰지 않는다
local TAU = math.pi * 2
function M.wave(x)
  local p = x / TAU
  return 4 * abs(p - floor(p) - 0.5) - 1
end

-- 보물 고블린: 싸우지 않고 가장 가까운 적에게서 멀어지다가 flee초가 지나면 사라진다
function Battle:flee(f, dt)
  f.st.flee = (f.st.flee or 0) + dt
  if f.st.flee >= f.tpl.flee then
    f.alive = false
    self:count('escaped')
    self:emit({ k = 'tele', uid = f.uid, x1 = f.x, y1 = f.y })
    self:emit({ k = 'text', x = f.x, y = f.y - f.size, text = '도망쳤다!', color = '#dad45e' })
    return
  end
  local e = self:nearest(f.x, f.y, 1 - f.side)
  if not e then return end
  if HEX then -- 확장: 가장 가까운 적에게서 더 먼 이웃 빈 칸으로 한 칸씩
    if f.mv then return end
    local best, bd = nil, dist(e, HX[f.cell].x, HX[f.cell].y)
    for _, n in ipairs(HN[f.cell]) do
      if self:isFree(n, f) then
        local d = dist(e, HX[n].x, HX[n].y)
        if d > bd then best, bd = n, d end
      end
    end
    if best then self:occupy(f, best); f.mv = 'walk' end
    return
  end
  local d = max(0.01, dist(e, f.x, f.y))
  local sp = f.speed * (f.slowT > 0 and 0.6 or 1) * dt
  f.x = f.x + ((f.x - e.x) / d) * sp
  f.y = f.y + (((f.y - e.y) / d) * sp + M.wave(self.t * 3 + f.uid) * sp * 0.6)
  f.x = clamp(f.x, 0.7, W - 0.7)
  f.y = clamp(f.y, 0.7, H - 0.7)
end

function Battle:atkSpeed(f)
  local b = 1 + f.asBonus
  for _, x in ipairs(f.buffs) do b = b + (x.as or 0) end
  return clamp(f.as * b * (f.slowT > 0 and 0.5 or 1), 0.2, 10)
end

function Battle:dmgMul(f)
  local m = f.dmgMult
  for _, x in ipairs(f.buffs) do m = m + (x.dmg or 0) end
  return m
end

function Battle:attack(f, t)
  self:emit({ k = 'atk', uid = f.uid, tx = t.x, ty = t.y, ranged = f.range >= 2 })
  if f.range >= 2 then self:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = f.side == 1 and '#ff8a80' or '#8be9ff' }) end
  self:damage(f, t, f.atk, { kind = 'atk', canCrit = true })
  if f.maxMana > 0 then f.mana = f.mana + 10 * f.manaGain end
  if not f.alive then return end
  call(self.mods[f.side], 'onAttack', self, f, t)
  call(f.own, 'onAttack', self, f, t)
end

function Battle:cast(f)
  f.mana = 0
  self:recast(f, {})
end

-- 스킬 발동 (메아리·반지의 재발동도 이 경로)
function Battle:recast(f, info)
  if not f.alive or not f.tpl.skill then return end
  local tag = info.echo and '↻ ' or info.ring and '↺ ' or ''
  self:emit({ k = 'cast', uid = f.uid, copy = tag ~= '' })
  self:emit({ k = 'text', x = f.x, y = f.y - f.size * 0.95, text = tag .. f.tpl.skillName, color = tag ~= '' and '#ffd166' or '#c9b6ff' })
  local prev = self.caster
  self.caster, f.st.cn = f, 0 -- 확장: 이번 시전에서 부른 소환물 수 (summon이 센다)
  f.tpl.skill(self, f)
  self.caster = prev
  if f.st.cn > 0 and not f.st.mq then f.st.mq = f.st.cn end -- 처음 부른 수가 이 시전자의 소환물 정원
  f.st.casts = (f.st.casts or 0) + 1
  call(self.mods[f.side], 'onCast', self, f, info)
  call(f.own, 'onCast', self, f, info)
end

-- 받은 피해를 때린 쪽에 되돌린다 (수호·가시 갑옷). 되돌린 피해는 다시 되돌리지 않는다: 양쪽에 반사가 있으면 끝없이 오가 스택이 넘친다
function Battle:reflect(f, src, v)
  if self.reflecting then return end
  self.reflecting = true
  self:damage(f, src, v, { kind = 'proc', noMult = true })
  self.reflecting = false
end

function Battle:damage(src, t, base, info)
  if not t.alive or not (base > 0) then return 0 end
  -- 회피는 확률이 있을 때만 난수를 뽑는다
  if src and info.kind == 'atk' and t.dodge > 0 and t.stunT <= 0 and self:r() < min(0.75, t.dodge) then
    self:label(t, '회피', '#dad45e')
    call(self.mods[t.side], 'onDodge', self, t, src)
    call(t.own, 'onDodge', self, t, src)
    return 0
  end
  local v = base
  if src and not info.noMult then
    v = v * self:dmgMul(src)
    if info.kind == 'skill' then v = v * src.spell end
  end
  info.raw = v
  local crit = false
  if src and (info.force or ((info.canCrit or (info.kind == 'skill' and src.skillCrit)) and self:r() < src.crit)) then
    crit = true
    v = v * src.critDmg
  end
  local armor = t.armor
  for _, x in ipairs(t.buffs) do
    armor = armor + (x.armor or 0)
    if x.taken then v = v * x.taken end -- 받는 피해 배율 버프 (취권). 없으면 곱하지 않아 기존 결과와 같다
  end
  v = v * ((self:overtime() * 100) / (100 + max(-50, armor)))
  if t.takenMult then v = v * t.takenMult end -- 받는 피해 배율 (무림 4단계)
  if t.invulnT > 0 then self:label(t, '무적', '#ffd54a'); return 0 end
  local dealt = v
  if t.shield > 0 then
    local a = min(t.shield, v)
    t.shield = t.shield - a
    v = v - a
  end
  t.hp = t.hp - v
  t.taken = t.taken + dealt
  if t.maxMana > 0 and not t.boss then t.mana = t.mana + min(10, (dealt / t.maxHp) * 70) * t.manaGain end
  self:emit({ k = 'hit', uid = t.uid, x = t.x, y = t.y, v = dealt, crit = crit, kind = info.kind, side = t.side, pct = dealt / t.maxHp, sx = src and src.x, sy = src and src.y })
  if src then
    src.dealt = src.dealt + dealt
    if src.side == 0 and dealt > self.maxHit then self.maxHit = dealt end
    if src.lifesteal > 0 and src.alive then self:heal(src, dealt * src.lifesteal) end
    call(self.mods[src.side], 'onHit', self, src, t, dealt, info)
    call(src.own, 'onHit', self, src, t, dealt, info)
    if crit then
      call(self.mods[src.side], 'onCrit', self, src, t, dealt, info)
      call(src.own, 'onCrit', self, src, t, dealt, info)
    end
  end
  call(self.mods[t.side], 'onDamaged', self, t, src, dealt)
  call(t.own, 'onDamaged', self, t, src, dealt)
  if t.alive and t.hp <= 0 then self:kill(t, src) end
  return dealt
end

function Battle:kill(t, src)
  if not t.alive then return end
  local ms = {}
  for _, m in ipairs(self.mods[t.side]) do ms[#ms + 1] = m end
  for _, m in ipairs(t.own) do ms[#ms + 1] = m end
  for _, m in ipairs(ms) do
    if m.onLethal and m.onLethal(self, t) then
      if t.hp <= 0 then t.hp = 1 end
      return
    end
  end
  t.alive = false
  t.hp = 0
  t.shield = 0
  self:emit({ k = 'death', uid = t.uid, tpl = t.tpl.id, x = t.x, y = t.y, emoji = t.emoji, size = t.size, side = t.side, boss = t.boss, summoned = t.summoned })
  call(t.own, 'onDeath', self, t, src)
  if src and src.alive and src.side ~= t.side then call(src.own, 'onKill', self, src, t) end
  call(self.mods[1 - t.side], 'onEnemyDeath', self, t, src)
  call(self.mods[t.side], 'onAllyDeath', self, t, src)
end

function Battle:heal(f, v)
  if not f.alive or not (v > 0) then return end
  if f.healMult then v = v * f.healMult end -- 회복 감소 (독수 의원의 독)
  local room = f.maxHp - f.hp
  f.hp = f.hp + min(room, v)
  if v > room and f.overheal then f.shield = min(f.maxHp * 0.6, f.shield + v - room) end
  if v > f.maxHp * 0.06 then self:emit({ k = 'heal', uid = f.uid, x = f.x, y = f.y, v = v }) end
end

function Battle:summon(side, tpl, x, y, stats)
  local o, mine
  if EXTRA then
    -- 확장: 빈 칸이 있어야 부르고, 진영 소환물은 SUMMON_CAP까지. 시전자는 처음 부른 수(정원)만큼만 거느리고,
    -- 정원이 차 있거나 부를 수 없으면 그 힘으로 거느린 소환물(없으면 진영의 소환물)을 강화한다
    o = self.caster
    if o and o.side ~= side then o = nil end
    mine = {}
    local all, n = {}, 0
    for _, g in ipairs(self.fighters) do
      if g.alive and g.side == side and g.summoned then
        all[#all + 1] = g
        if o and g.master == o then mine[#mine + 1] = g end
      end
    end
    local full = #all >= SUMMON_CAP or (o and o.st.mq and #mine >= o.st.mq)
    local cell = not full and self:freeCell(x, y)
    if not cell then
      if o then self:empower(o, #mine > 0 and mine or all) end
      return nil
    end
  elseif #self:alive(side) >= CAP then return nil end
  local sx = clamp(x + (self:r() - 0.5) * 0.4, 0.3, W - 0.3)
  local sy = clamp(y + (self:r() - 0.5) * 0.4, 0.3, H - 0.3)
  local f = self:add(tpl, 1, side, sx, sy)
  if o then f.master = o; o.st.cn = (o.st.cn or 0) + 1 end
  if stats then for k, v in pairs(stats) do f[k] = v end end
  f.hp = f.maxHp
  f.summoned = true
  f.cd = 0.3
  self:emit({ k = 'spawn', uid = f.uid })
  return f
end

-- 확장: 소환물 하나를 강화 (돌아가며). 체력을 채우고 체력·공격 +25%, 네 번까지는 몸집도 조금 커진다
function Battle:empower(o, list)
  if #list == 0 then return end
  o.st.ei = (o.st.ei or 0) % #list + 1
  local m = list[o.st.ei]
  m.maxHp, m.atk = m.maxHp * 1.25, m.atk * 1.25
  m.hp = m.maxHp
  m.st.lv = (m.st.lv or 0) + 1
  if m.st.lv <= 4 then m.size = m.size * 1.08 end
  self:label(m, '강화!', '#c9b6ff')
end

function Battle:later(t, fn) self.q[#self.q + 1] = { t = t, fn = fn } end

-- 발동 횟수 집계. at을 주면 그 자리에서 증강체 고유 연출이 나온다
function Battle:count(id, at)
  self.counts[id] = (self.counts[id] or 0) + 1
  if at then self:emit({ k = 'aug', id = id, x = at.x, y = at.y, uid = at.uid }) end
end

function Battle:teleport(f, x, y)
  self:emit({ k = 'tele', uid = f.uid, x1 = f.x, y1 = f.y })
  f.x = x
  f.y = y
end

function Battle:emit(e) if self.keepFx and #self.fx < 600 then self.fx[#self.fx + 1] = e end end

-- 같은 유닛 위 같은 글자는 0.6초에 한 번만
function Battle:label(f, text, color)
  local key = f.uid .. text
  if self.t - (self.seen[key] or -9) < 0.6 then return end
  self.seen[key] = self.t
  self:emit({ k = 'text', x = f.x, y = f.y - f.size * 0.95, text = text, color = color })
end

function Battle:banner(text, color)
  if self.t - (self.seen[text] or -9) < 2 then return end
  self.seen[text] = self.t
  self:emit({ k = 'banner', text = text, color = color })
end

function Battle:alive(side)
  local a = {}
  for _, f in ipairs(self.fighters) do if f.alive and f.side == side then a[#a + 1] = f end end
  return a
end

function Battle:nearest(x, y, side, ok, maxR)
  local best, bd = nil, maxR or huge
  for _, f in ipairs(self.fighters) do
    if f.alive and f.side == side and (not ok or ok(f)) then
      local d = dist(f, x, y)
      if d < bd then bd = d; best = f end
    end
  end
  return best
end

function Battle:nearestN(x, y, side, n, maxR, exclude)
  local a = {}
  for _, f in ipairs(self.fighters) do
    if f.alive and f.side == side and f ~= exclude and dist(f, x, y) <= maxR then a[#a + 1] = f end
  end
  M.sort(a, function(p, q) return dist(p, x, y) - dist(q, x, y) end)
  for i = #a, n + 1, -1 do a[i] = nil end
  return a
end

function Battle:inRadius(x, y, r, side)
  local a = {}
  for _, f in ipairs(self.fighters) do
    if f.alive and f.side == side and dist(f, x, y) <= r + f.size * 0.3 then a[#a + 1] = f end
  end
  return a
end

function Battle:lowest(side)
  local best
  for _, f in ipairs(self.fighters) do
    if f.alive and f.side == side and (not best or f.hp / f.maxHp < best.hp / best.maxHp) then best = f end
  end
  return best
end

-- side 진영의 가장 뒤쪽 유닛 (플레이어는 왼쪽, 적은 오른쪽이 후열)
function Battle:backline(side)
  local best
  for _, f in ipairs(self.fighters) do
    if f.alive and f.side == side and (not best or (side == 1 and f.x > best.x or side ~= 1 and f.x < best.x)) then best = f end
  end
  return best
end

function Battle:hpFrac(side)
  local hp, mx = 0, 0
  for _, f in ipairs(self.fighters) do
    if f.side == side then
      mx = mx + f.maxHp
      if f.alive then hp = hp + f.hp end
    end
  end
  return mx ~= 0 and hp / mx or 0
end

-- ── 확장: 칸 전투의 한 틱. 칸 사이를 걷는 중이면 쉰다. 대상이 사거리(칸) 안이면 공격하고,
-- 아니면 빈 칸으로 이어진 길에서 가장 가까운, 적이 사거리 안에 드는 칸 쪽으로 한 칸 간다 (TFT처럼 갈 수 있는 가장 가까운 적)
function Battle:hexTick(f, dt)
  if f.mv then return end
  if f.retarget > 0 then f.retarget = f.retarget - dt end
  local rc = reachOf(f)
  local t = f.target
  if t and t.alive and t.cell and HD[f.cell][t.cell] <= rc then
    if f.cd <= 0 then self:attack(f, t); f.cd = 1 / self:atkSpeed(f) end
    return
  end
  if (f.wait or 0) > 0 then f.wait = f.wait - dt; return end
  -- 도발(retarget > 0)이면 그 대상만 쫓는다
  local only = t and t.alive and f.retarget > 0 and t or nil
  local e, step = self:seek(f, rc, only, f.speed <= 0)
  if not e then f.wait = 0.25; return end -- 막혔거나 적이 없다: 잠깐 기다렸다 다시
  f.target = e
  if step then self:occupy(f, step); f.mv = 'walk'
  elseif f.cd <= 0 then self:attack(f, e); f.cd = 1 / self:atkSpeed(f) end
end

-- 빈 칸 너비 우선 탐색: 걸음 수가 같은 칸들 가운데 사거리 안에 적이 드는 곳을 찾으면, 그 적들 가운데 가장 가까운 적과 첫 걸음.
-- stay면 제자리에서만 찾는다 (움직이지 않는 포탑)
function Battle:seek(f, rc, only, stay)
  local foes = {}
  if only then foes[1] = only
  else for _, e in ipairs(self.fighters) do if e.alive and e.side ~= f.side and e.cell then foes[#foes + 1] = e end end end
  if #foes == 0 then return nil end
  local start = f.cell
  local q, from, head = { start }, { [start] = 0 }, 1
  while head <= #q do
    local last = #q
    local best, bd, bc
    for i = head, last do
      local id = q[i]
      local row = HD[id]
      for _, e in ipairs(foes) do
        if row[e.cell] <= rc then
          local dx, dy = e.x - f.x, e.y - f.y
          local d = dx * dx + dy * dy
          if not bd or d < bd then best, bd, bc = e, d, id end
        end
      end
    end
    if best then
      if bc == start then return best, nil end
      while from[bc] ~= start do bc = from[bc] end
      return best, bc
    end
    if stay then return nil end
    for i = head, last do
      local id = q[i]
      for _, n in ipairs(HN[id]) do
        if not from[n] and self:isFree(n, f) then from[n] = id; q[#q + 1] = n end
      end
    end
    head = last + 1
  end
  return nil
end

-- 확장: 칸으로 옮기기. 걷는 유닛은 칸 가운데로 걸어가고, 스킬로 칸에서 벗어난 유닛(순간이동·밀기)이나 칸을 잃은 유닛(되살아남)은
-- 내린 자리에서 가장 가까운 빈 칸으로 미끄러져 들어간다
function Battle:settle(dt)
  for _, f in ipairs(self.fighters) do
    if f.alive then
      if not f.cell or self.occ[f.cell] ~= f then
        local id = self:freeCell(f.x, f.y, f)
        if id then self:occupy(f, id); f.mv = 'snap' end
      elseif not f.mv then
        local h = HX[f.cell]
        if abs(f.x - h.x) + abs(f.y - h.y) > 0.02 then
          local id = self:freeCell(f.x, f.y, f)
          if id then self:occupy(f, id) end
          f.mv = 'snap'
        end
      end
      if f.mv then
        local h = HX[f.cell]
        local dx, dy = h.x - f.x, h.y - f.y
        local d = hypot(dx, dy)
        local sp = (f.mv == 'snap' and 4 or f.speed * (f.slowT > 0 and 0.6 or 1)) * dt
        if f.mv == 'walk' and f.stunT > 0 then sp = 0 end
        if sp >= d then f.x, f.y, f.mv = h.x, h.y, nil
        elseif sp > 0 then f.x, f.y = f.x + dx / d * sp, f.y + dy / d * sp end
      end
    end
  end
end

-- ponytail: O(n²) 밀어내기, 한 진영 36기 상한이라 충분. 넘치면 격자 버킷으로.
function Battle:separate()
  local a = {}
  for _, f in ipairs(self.fighters) do if f.alive then a[#a + 1] = f end end
  for i = 1, #a do
    for j = i + 1, #a do
      local p, q = a[i], a[j]
      local dx, dy = q.x - p.x, q.y - p.y
      local d = hypot(dx, dy)
      local mn = (p.size + q.size) * 0.5
      if d < mn then
        if d < 1e-4 then
          dx = self:r() - 0.5
          dy = self:r() - 0.5
          d = hypot(dx, dy)
        end
        local push = ((mn - d) / 2) * 0.5
        p.x = p.x - (dx / d) * push; p.y = p.y - (dy / d) * push
        q.x = q.x + (dx / d) * push; q.y = q.y + (dy / d) * push
      end
    end
  end
  for _, f in ipairs(a) do
    f.x = clamp(f.x, 0.3, W - 0.3)
    f.y = clamp(f.y, 0.3, H - 0.3)
  end
end

return M
