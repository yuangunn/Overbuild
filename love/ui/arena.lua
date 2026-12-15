-- 전투 재생: src/ui/arena.ts를 옮긴 것. Battle을 고정 스텝으로 돌리며 그린다. 게임 규칙은 모르고 Fx 이벤트만 해석한다.
-- 연출 층: 바닥(구역별) → 떠다니는 입자 → 잔해 → 유닛(동작·오라) → 궤적 → 파티클 → 숫자·글자
--          → [화면 고정] 시간 정지 색 → 비네트 → 배너 → 공명 컷인 → 섬광
-- 쓰는 법: local p = Arena.new(b, { zone, res, x, y, w, h, s }); 매 프레임 p:update(dt, 속도); p:draw(). p.finished가 참이면 끝.
-- 연출의 난수는 love.math.random (전투 결과와 무관). 픽셀 크기는 웹판(칸 110px 안팎) 기준 값에 s/110을 곱한다.
local B = require 'core.battle'
local Spr = require 'ui.sprites'
local FxS = require 'ui.fxsheet'
local FxMap = require 'ui.fxmap'
local G = require 'ui.gfx'
local lg = love.graphics
local W, H, STEP = B.W, B.H, B.STEP
local floor, max, min, sin, cos, sqrt = math.floor, math.max, math.min, math.sin, math.cos, math.sqrt
local TAU = math.pi * 2
local color, txt = G.color, G.txt

local function rnd(a, b) return a + love.math.random() * (b - a) end
local function clamp01(v) return max(0, min(1, v)) end
local function hypot(x, y) return sqrt(x * x + y * y) end -- 화면 연출용 (전투 규칙은 rng.hypot)
local function round(v) return floor(v + 0.5) end
local LOG10 = math.log(10)
local STREAK = { '트리플 킬!', '쿼드라 킬!', '몰살!' }
local function easeOutBack(p) return 1 + 2.7 * (p - 1) ^ 3 + 1.7 * (p - 1) ^ 2 end
local function trim(list, n)
  if #list <= n then return list end
  local out = {}
  for i = #list - n + 1, #list do out[#out + 1] = list[i] end
  return out
end
local function hasTrait(f, t) for _, x in ipairs(f.traits) do if x == t then return true end end return false end

local M = {}

function M.fmt(v)
  if v >= 1e6 then return ('%.1fM'):format(v / 1e6) end
  if v >= 1e4 then return round(v / 1e3) .. 'k' end
  if v >= 1e3 then return ('%.1fk'):format(v / 1e3) end
  return tostring(round(v))
end
local fmt = M.fmt

-- 구역: 0 숲 · 1 폐허 · 2 심연 · 3 보스
local ZONES = {
  { bot = '#0a140d', crack = '', amb = 'firefly' },
  { bot = '#0b0e15', crack = '#3a4458', amb = 'ash' },
  { bot = '#0a0610', crack = '#b04dff', amb = 'ember' },
  { bot = '#0b0406', crack = '#ff4d3c', amb = 'ember' },
}

-- 구역 바닥: Floor.png 7×3 묶음의 가운데 칸 { 기본, 섞을 타일 }. 16px 타일을 칸당 2장으로 깔고 화면에서 키운다
local FLOOR = { { { 8, 7 }, { 8, 10 } }, { { 1, 7 }, { 1, 10 } }, { { 8, 13 }, { 1, 13 } }, { { 15, 10 }, { 15, 13 } } }
local PAD_X, PAD_Y = 6, 4 -- 전장 밖 여유 타일 수 (흔들림·줌에도 가장자리가 비지 않게)
local floorCv = {}
function M.zoneFloor(zone)
  if floorCv[zone] then return floorCv[zone] end
  local fl = Spr.img('sprites/dawnlike/Floor.png')
  local tw, th = W * 2 + PAD_X * 2, H * 2 + PAD_Y * 2
  local cv = lg.newCanvas(tw * 16, th * 16)
  cv:setFilter('nearest', 'nearest')
  lg.push('all')
  lg.setCanvas(cv)
  lg.origin()
  lg.clear(0, 0, 0, 1)
  local seed = 7 + zone * 13
  local a, b = FLOOR[zone + 1][1], FLOOR[zone + 1][2]
  for y = 0, th - 1 do
    for x = 0, tw - 1 do
      seed = (seed * 16807) % 2147483647
      local t = seed / 2147483647 < 0.18 and b or a
      lg.draw(fl, Spr.quad(fl, t[1], t[2]), x * 16, y * 16)
    end
  end
  lg.setColor(20 / 255, 12 / 255, 28 / 255, 0.38)
  lg.rectangle('fill', 0, 0, tw * 16, th * 16)
  -- 아군·적 진영 칸 (1px 선). 확장 육각 칸이면 hexGrid가 따로 그린다
  for side = 0, B.HEX and -1 or 1 do
    color(side == 1 and '#d04648' or '#597dce', side == 1 and 0.55 or 0.6)
    for c2 = 0, 2 do
      for row = 0, 3 do
        local x0 = round(((side == 1 and 6.3 + c2 or 0.7 + c2) + PAD_X / 2) * 32) - 14
        local y0 = ((0.5 + row) + PAD_Y / 2) * 32 - 14
        lg.rectangle('fill', x0, y0, 28, 1); lg.rectangle('fill', x0, y0 + 27, 28, 1)
        lg.rectangle('fill', x0, y0, 1, 28); lg.rectangle('fill', x0 + 27, y0, 1, 28)
      end
    end
  end
  lg.pop()
  floorCv[zone] = cv
  return cv
end
M.PAD_X, M.PAD_Y = PAD_X, PAD_Y

-- 색 이름은 Fx의 color를 그대로 쓰되, 스타일마다 파티클 모양이 다르다
local STYLE_COLORS = {
  fire = { '#ffd166', '#ff9d3c', '#ff5d3c' }, ice = { '#ffffff', '#bdf3ff', '#7fd8ff' }, earth = { '#c9a36b', '#8d6e4c', '#5d4630' },
  blade = { '#ff9bd0', '#ff6fae' }, roar = { '#ffe0a3', '#ffb74d' }, holy = { '#d6ffe0', '#7dffa0' }, spirit = { '#d6fff6', '#7fffd4' },
  poison = { '#d4ff7a', '#8bd84a' }, dark = { '#ff8aa0', '#b8324c', '#7a2fb8' }, shock = { '#ffffff', '#fff59d' }, shield = { '#e3efff', '#7fb4ff' },
}

-- 도트가 고르게 보이도록 스프라이트 칸(16·32px)의 정수배로 키운다
-- 발밑 높이: 칸 가운데에서 R+1 아래(48px 그림이면 그림 크기의 절반과 같다). 무기 때문에 커진 그림도 발은 같은 땅에 둔다
local function footOff(size, R) return min(size * 0.5, R + 1) end

local function pixSize(R, k, cell)
  if cell and cell > 16 then return cell * max(1, round((R * k) / cell)) end -- 생성 스프라이트(72px 기준)는 1:1
  return max(32, round((R * k) / 16) * 16)
end
local function teamColor(f)
  if f.boss then return '#ffcc4d' end
  if f.side == 1 then return '#ff5d6c' end
  if f.summoned then return '#7fffd4' end
  return G.STAR_C[f.star]
end
local TRAIT_COLOR = { guard = '#5b9bff', arcane = '#b07cff', hunter = '#5fd068', shadow = '#ff6fae', undead = '#62e0c8' }
local function traitColor(f) return TRAIT_COLOR[f.traits[1]] or '#ff9f43' end

local P = {}
local ATK_T = 0.6 -- 공격 동작 프레임 한 번의 길이(초)
-- 시트 효과(PixelFX) 재생 설정. 이름의 '@색'을 뗀 이름으로 찾고, 없으면 시트의 맞는 순간 조금 앞에서 시작해 끝까지 튼다.
-- t0: 시트의 어디서 시작할지, cut: 어디서 끊을지(초), sp: 재생 배율, back: 유닛 뒤에 그림,
-- on: 근접 평타를 'target' 맞는 쪽 발밑 / 'self' 치는 쪽 발밑 / 없으면 치는 쪽 앞에 둔다
-- most: 같은 효과가 동시에 이만큼 떠 있으면 새것은 옛 연출로 (연쇄 폭발로 화면이 덮이지 않게)
local SFX = {
  ['sword-slash'] = { t0 = 0.02, cut = 0.6 },
  ['double-slash'] = { t0 = 0, cut = 0.65 },
  ['claw-swipe'] = { t0 = 0, cut = 0.7 },
  ['heavy-cleave'] = { t0 = 0.22, cut = 1.1 },
  ['hammer-smash'] = { t0 = 0.08, cut = 1.0 },
  ['blunt-hit'] = { t0 = 0, cut = 0.6, on = 'target' },
  ['crit-hit'] = { t0 = 0, cut = 0.7, on = 'target', most = 3 },
  ['zap-hit'] = { t0 = 0.05, cut = 0.8 },
  ['fire-ring'] = { t0 = 0.4, cut = 2.1, sp = 1.8, back = true, most = 2 },
  ['frost-nova'] = { t0 = 0.36, cut = 2.4, sp = 1.6, back = true, most = 2 },
  ['spin-slash'] = { on = 'self' }, ['scythe-reap'] = { on = 'self', cut = 1.3 }, ['whip-crack'] = { on = 'self' },
  ['hit-spark'] = { t0 = 0, cut = 0.5 }, ['bullet-impact'] = { t0 = 0, cut = 0.6, most = 4 },
  quake = { back = true, most = 2, sp = 1.4 }, ['ground-slam'] = { back = true, most = 2, sp = 1.4 },
  ['heal-aoe'] = { back = true, sp = 1.4 }, ['rune-circle'] = { back = true, cut = 1.6 }, thorns = { back = true },
  ['hex-sigil'] = { most = 3, sp = 1.5 }, ['grasping-hands'] = { back = true, sp = 1.3 },
  ['small-explosion'] = { most = 3 }, ['dirt-explosion'] = { most = 3, sp = 1.3 }, ['plasma-explosion'] = { most = 3 },
  ['dark-explosion'] = { most = 2, sp = 1.4 }, ['flame-pillar'] = { most = 3, sp = 1.3 }, ['holy-pillar'] = { sp = 1.4 },
  ['divine-shield'] = { cut = 1.2 }, haste = { cut = 1.2 }, rage = { cut = 1.2 },
  ['blizzard-vortex'] = { cut = 1.6 }, ['leaf-storm'] = { cut = 1.4 }, tornado = { cut = 1.8 },
  ['fire-breath'] = { cut = 0.9 }, ['frost-breath'] = { cut = 0.9 }, ['water-jet'] = { cut = 0.8 },
  ['life-steal'] = { most = 2, on = 'self' }, petrified = { most = 4 }, ['root-snare'] = { most = 3 }, ['icicle-fall'] = { most = 3 },
  ['acid-splash'] = { most = 3 }, ['roar-wave'] = { t0 = 0 }, ['song-notes'] = { t0 = 0.05, back = false }, ['net-throw'] = { t0 = 0.1, most = 3 }, talisman = { t0 = 0, most = 4 }, ['egg-hatch'] = { t0 = 1.6 }, ['soul-rise'] = { sp = 1.4 }, ['spawn-portal'] = { sp = 1.4 },
}
local CFG = {}
local function cfg(name)
  if not name then return nil end
  local c = CFG[name]
  if c == nil then
    local sh = FxS.get(name)
    c = false
    if sh then
      local o, m = SFX[name:match('^[^@]+')] or {}, sh.m
      c = setmetatable({ t0 = o.t0 or max(0, m.hit - 0.08), cut = o.cut or (m.loop and 1 or m.n / m.fps), sp = o.sp or 1 }, { __index = o })
    end
    CFG[name] = c
  end
  return c or nil
end
local function hitOf(p) return 'hit-spark' .. (p:match('@.+') or '') end
-- 나중에 불려 나오는 소환물 (전투 시작 때 효과를 미리 불러 둔다)
local SUMMONS = { 'skeleton', 'shade', 'jiangshi_s', 'spiderling', 'vine_s', 'beastpet', 'tentacle', 'mummy_s', 'turret' }
P.__index = P

-- opts: { zone = 0~3, res = { {id, name, ids = {짝 A, 짝 B, 공명}} … }, x, y, w, h = 화면 안 전장 영역, s = 칸당 픽셀,
--         bg = 구역 배경 그림(없으면 바닥 타일), sfx = function(이름) (효과음: hit·crit·cast·explosion·heal·shield·death·zap·whoosh·boss_roar·victory·defeat) }
function M.new(b, opts)
  local self = setmetatable({}, P)
  self.b, self.opts = b, opts
  self.zoneI = max(0, min(3, opts.zone or 0))
  self.zone = ZONES[self.zoneI + 1]
  self.x0, self.y0, self.w, self.h, self.s = opts.x or 0, opts.y or 0, opts.w, opts.h, opts.s or 64
  self.px = self.s / 110
  self.res = opts.res or {}
  self.sfx = opts.sfx or function() end
  self.bg = opts.bg
  b.keepFx = true
  self.parts, self.traces, self.nums, self.corpses, self.banners, self.cutins = {}, {}, {}, {}, {}, {}
  self.sheets = {}
  -- 시트·동작 프레임은 전투 중에 처음 불러오면 한 프레임이 끊기므로 시작할 때 미리
  local function want(id)
    cfg(FxMap.MELEE[id])
    local p = FxMap.PROJ[id]
    if p then cfg(p); cfg(hitOf(p)) end
    for _, v in pairs(FxMap.SKILL[id] or {}) do cfg(type(v) == 'table' and v[1] or v) end
  end
  for _, f in ipairs(b.fighters) do want(f.tpl.id) end
  for _, id in ipairs(SUMMONS) do want(id) end
  for _, r in pairs(FxMap.RING) do cfg(r[1]); if r.small then cfg(r.small) end end
  cfg('crit-hit'); cfg('zap-hit')
  self.casts = {}
  for _, f in ipairs(b.fighters) do Spr.atk(f.tpl.id); Spr.walk(f.tpl.id) end
  self.anims, self.combo, self.resShown, self.enemyDeaths = {}, {}, {}, {}
  self.streakShown = 0
  self.lastEnemyDeath = { x = W * 0.75, y = H / 2 }
  self.shake, self.acc, self.endT, self.clock = 0, 0, 0, 0
  self.freeze = 0 -- 히트스톱 (실제 초)
  self.slow, self.slowT = 1, 0 -- 슬로모션 배율과 남은 실제 시간
  self.flashA, self.flashC = 0, '#ffffff'
  self.cam = { z = 1, x = W / 2, y = H / 2, tz = 1, tx = W / 2, ty = H / 2, hold = 0 }
  self.ended, self.finished = false, false
  local rare = {}
  for _, f in ipairs(b.fighters) do if f.side == 1 and not f.boss then rare[#rare + 1] = f end end
  self.platino = (#rare > 0 and love.math.random() < 0.004) and rare[love.math.random(#rare)].uid or -1
  self.amb = {}
  for i = 1, 34 do self.amb[i] = { x = rnd(0, W), y = rnd(0, H), vx = rnd(-0.1, 0.1), vy = rnd(-0.1, 0.1), ph = rnd(0, TAU) } end
  self:banner('전투 개시!', '#cfe3ff')
  for _, f in ipairs(b.fighters) do if f.boss then self.sfx('boss_roar'); break end end
  return self
end

function P:anim(uid)
  local a = self.anims[uid]
  if not a then
    a = { lx = 0, ly = 0, lt = 0, kx = 0, ky = 0, kt = 0, hitT = 9, castT = 9, spawnT = 9, hpLag = 1 }
    self.anims[uid] = a
  end
  return a
end
function P:byUid(uid) for _, f in ipairs(self.b.fighters) do if f.uid == uid then return f end end end
function P:sprId(f) return f.uid == self.platino and 'platino' or f.tpl.id end
function P:frameOf(uid) return floor(self.clock * 2.2 + uid * 0.37) % 2 end

-- o: 파티클 필드 덮어쓰기 (+ speed)
function P:burst(x, y, n, colors, o)
  o = o or {}
  local sp = o.speed or 2.2
  for i = 1, n do
    local a, v = rnd(0, TAU), rnd(0.3, 1) * sp
    local p = {
      x = x, y = y, vx = cos(a) * v, vy = sin(a) * v, t = 0, life = rnd(0.35, 0.7), size = rnd(0.03, 0.07),
      color = colors[(i - 1) % #colors + 1], kind = 'spark', g = 0, add = true, rot = rnd(0, TAU), vr = rnd(-8, 8),
    }
    for k, v2 in pairs(o) do if k ~= 'speed' then p[k] = v2 end end
    self.parts[#self.parts + 1] = p
  end
end
function P:slowmo(k, dur) if k < self.slow or self.slowT <= 0 then self.slow, self.slowT = k, dur end end
function P:zoomTo(x, y, z, hold) local c = self.cam; c.tx, c.ty, c.tz, c.hold = x, y, z, hold end
function P:flash(a, c) if a > self.flashA then self.flashA, self.flashC = a, c or '#ffffff' end end
function P:addShake(v) self.shake = min(16, self.shake + v) end
function P:banner(text, col, big)
  self.banners[#self.banners + 1] = { text = text, color = col, t = 0, life = big and 1.8 or 1.4, big = big }
  if #self.banners > 3 then table.remove(self.banners, 1) end
end
function P:trace(fx, life, t) self.traces[#self.traces + 1] = { fx = fx, t = t or 0, life = life, j = love.math.random() } end

-- ── 이벤트 해석
function P:ingest()
  local b = self.b
  for _, e in ipairs(b.fx) do
    local k = e.k
    if k == 'shake' then self:addShake(e.v)
    elseif k == 'atk' then
      local f = self:byUid(e.uid)
      if f then
        local a = self:anim(e.uid)
        local d = hypot(e.tx - f.x, e.ty - f.y)
        if d == 0 then d = 1 end
        a.lx = ((e.tx - f.x) / d) * (e.ranged and -0.35 or 1)
        a.ly = ((e.ty - f.y) / d) * (e.ranged and -0.35 or 1)
        a.lt = e.ranged and 0.12 or 0.2
        a.ranged, a.dir = e.ranged, (e.tx >= f.x) and 1 or -1
        a.at = 0 -- 공격 동작 프레임이 있는 유닛은 이 시계로 프레임을 고른다
        self:weaponFx(f, e)
      end
    elseif k == 'hit' then
      self:hit(e)
      self.sfx(e.crit and 'crit' or 'hit')
    elseif k == 'heal' then
      local f = self:byUid(e.uid)
      if not (f and f.summoned) then
        local merged = false
        for _, n in ipairs(self.nums) do
          if n.uid == e.uid and n.heal and n.t < 0.4 then n.v = n.v + e.v; n.t = min(n.t, 0.15); merged = true; break end
        end
        if not merged then
          self.sfx('heal')
          self.nums[#self.nums + 1] = { uid = e.uid, x = e.x, y = e.y, v = e.v, crit = false, color = '#7dffa0', t = 0, life = 0.8, j = rnd(-0.2, 0.2), heal = true }
          for _ = 1, 4 do
            self.parts[#self.parts + 1] = { x = e.x + rnd(-0.25, 0.25), y = e.y + rnd(-0.1, 0.2), vx = 0, vy = -rnd(0.4, 0.9), t = 0, life = 0.6, size = 0.05, color = '#7dffa0', kind = 'dot', g = 0, add = true, rot = 0, vr = 0 }
          end
        end
      end
    elseif k == 'cast' then
      local a = self:anim(e.uid)
      a.castT, a.at = 0, 0 -- 공격 동작 프레임이 있으면 스킬도 내지르는 프레임부터 (효과가 나오는 순간과 맞게)
      self.sfx('cast')
      local f = self:byUid(e.uid)
      if f then
        local cs = self.casts
        cs[#cs + 1] = { id = f.tpl.id, uid = f.uid, side = f.side, t = self.clock }
        if #cs > 16 then table.remove(cs, 1) end
        local me = (FxMap.SKILL[f.tpl.id] or {}).self
        if me then self:sheet(me, f.x * self.s, a.fy or f.y * self.s + 24) end
      end
    elseif k == 'spawn' then
      self:anim(e.uid).spawnT = 0
      local f = self:byUid(e.uid)
      local nm = f and self:skillFx('spawn', function(c) return c.side == f.side end)
      if nm then self:sheet(nm, f.x * self.s, f.y * self.s + 24)
      elseif f then self:burst(f.x, f.y + f.size * 0.3, 10, f.tpl.id == 'spirit' and { '#d6fff6', '#7fffd4' } or { '#cfc7ff', '#8f7dff', '#5b4a8a' }, { speed = 1.4, vy = -0.6, kind = 'wisp' }) end
    elseif k == 'tele' then
      self.sfx('whoosh')
      local smoke = { kind = 'smoke', add = false, speed = 1, size = 0.12, life = 0.6 }
      local cols = { '#4a3b66', '#7a5fa8', '#2a2140' }
      self:burst(e.x1, e.y1, 12, cols, smoke)
      local f = self:byUid(e.uid)
      local nm = f and self:skillFx('tele', function(c) return c.uid == f.uid end)
      if nm then self:sheet(nm, f.x * self.s, f.y * self.s + 24, { flip = f.x < e.x1 }) end
      if f then
        if not nm then self:burst(f.x, f.y, 12, cols, smoke) end
        self:trace({ k = 'line', x1 = e.x1, y1 = e.y1, x2 = f.x, y2 = f.y, color = '#b48cff' }, 0.18)
      end
    elseif k == 'death' then
      self:death(e)
      if e.side == 1 and not e.summoned then self.sfx('death') end
      if e.boss then self.sfx('explosion'); self.sfx('boss_roar') end
    elseif k == 'ring' then
      local nm = self:skillFx('ring:' .. (e.style or ''))
      if not nm then
        local d = FxMap.RING[e.style]
        nm = d and (e.r >= 1 and d[1] or d.small)
      end
      local drawn = nm and self:sheet(nm, e.x * self.s, e.y * self.s + 24)
      if not drawn then
        self:trace(e, (e.style == 'roar' or e.style == 'dark') and 0.6 or 0.45)
        self:ringParticles(e.x, e.y, e.r, e.style)
      end
      local st = e.style
      if st == 'fire' or st == 'dark' or st == 'earth' or st == 'roar' then self.sfx('explosion')
      elseif st == 'shield' or st == 'holy' then self.sfx('shield')
      elseif st == 'shock' then self.sfx('zap') end
      if e.style == 'roar' and not drawn then for i = 1, 2 do self:trace(e, 0.5, -i * 0.1) end end
    elseif k == 'shot' and self.skipShot then self.skipShot = false -- 평타 탄 시트로 그렸다
    elseif k == 'shot' then
      local nm = not self.plainShot and self:skillFx(e.style and 'shot:' .. e.style or 'shot')
      self.plainShot = false
      local s = self.s
      if not (nm and self:fly(nm, e.x1 * s, e.y1 * s + 2, e.x2 * s, e.y2 * s + 2)) then
        self:trace(e, (e.style == 'snipe' or e.style == 'fire') and 0.22 or 0.15)
      end
      if e.style == 'snipe' then self:burst(e.x2, e.y2, 10, { '#ffffff', '#fff176' }, { speed = 3 }); self:addShake(2) end
    elseif k == 'line' then
      self.sfx('zap')
      local l, s = self:skillFx('line'), self.s
      local x1, y1, x2, y2 = e.x1 * s, e.y1 * s + 24, e.x2 * s, e.y2 * s + 24
      local how, drawn = l and l[2], false
      if how == 'fly' then drawn = self:fly(l[1], x1, y1 - 22, x2, y2 - 22)
      elseif how == 'from' then -- 치는 쪽 발밑에서 대상 쪽으로 돌려서 (뒤집으면 각도도 거꾸로 잰다)
        local flip = x2 < x1
        drawn = self:sheet(l[1], x1, y1, { flip = flip, rot = flip and math.atan2(y1 - y2, x1 - x2) or math.atan2(y2 - y1, x2 - x1) })
      end
      if not drawn then
        self:trace(e, 0.28)
        if not self:sheet(how == 'to' and l[1] or 'zap-hit', x2, how == 'to' and y2 or e.y2 * s, { flip = x2 < x1 }) then
          self:burst(e.x2, e.y2, 4, { e.color, '#ffffff' }, { speed = 2.4, life = 0.25 })
        end
      end
    elseif k == 'text' then self:trace(e, 1.0)
    elseif k == 'banner' then
      self:banner(e.text, e.color, true)
      if e.color == '#ff4d6d' then self:flash(0.2, '#ff4d6d'); self:addShake(6) end
    elseif k == 'aug' then self:augFx(e.id, e.x, e.y, e.uid)
    end
  end
  b.fx = {}
  self.sheetHit, self.skipShot = nil, false
  self.parts = trim(self.parts, 900)
  self.traces = trim(self.traces, 400)
  self.nums = trim(self.nums, 160)
end

-- 시트 효과 하나를 띄운다 (x, y: 전장 픽셀, 기준점 = 효과를 내는 몸의 발밑). 시트가 없으면 false
function P:sheet(name, x, y, o)
  local c = cfg(name)
  if not c then return false end
  if c.most then
    local n = 0
    for _, q in ipairs(self.sheets) do if q.name == name then n = n + 1 end end
    if n >= c.most then return false end
  end
  o = o or {}
  self.sheets[#self.sheets + 1] = { name = name, x = x, y = y, flip = o.flip, rot = o.rot, vx = o.vx, vy = o.vy,
    t = o.vx and 0 or c.t0, cut = o.cut or c.cut, sp = c.sp, back = c.back or false, wait = o.wait }
  return true
end

-- 탄 시트를 (x0, y0) → (x1, y1)로 날린다 (전장 픽셀). hit: 닿는 순간 (hx, hy)에 띄울 시트
function P:fly(name, x0, y0, x1, y1, hit, hx, hy)
  local dx, dy = x1 - x0, y1 - y0
  local life = max(0.08, min(0.25, hypot(dx, dy) / 900))
  if not self:sheet(name, x0, y0, { vx = dx / life, vy = dy / life, cut = life, rot = math.atan2(dy, dx) }) then return false end
  if hit then self:sheet(hit, hx or x1, hy or y1, { wait = life }) end
  return true
end

-- 스킬 효과 신호를 낸 유닛의 스킬 시트 (신호엔 시전자가 없어서, 2.5초 안에 시전한 유닛을 최근 것부터 찾는다)
-- ok(c): 시전 기록 c를 받아 이 신호의 주인인지 더 거른다
function P:skillFx(key, ok)
  for i = #self.casts, 1, -1 do
    local c = self.casts[i]
    if self.clock - c.t > 2.5 then break end
    local v = (FxMap.SKILL[c.id] or {})[key]
    if v and (not ok or ok(c)) then return v, c end
  end
end

-- 평타 무기 효과: 근접은 치는 쪽 앞에 베기·내려찍기, 원거리는 탄이 날아간다 (곧 뒤따르는 hit의 불꽃은 뺀다)
function P:weaponFx(f, e)
  local s, t = self.s, nil
  for _, g in ipairs(self.b.fighters) do
    if g.alive and g.side ~= f.side and g.x == e.tx and g.y == e.ty then t = g; break end
  end
  if not t then return end
  local tx, ty = e.tx * s, self:anim(t.uid).fy or e.ty * s + 24
  local x0, y0 = f.x * s, self:anim(f.uid).fy or f.y * s + 24
  local dx = tx - x0
  local id = f.tpl.id
  local p = e.ranged and FxMap.PROJ[id]
  if p then
    if self:fly(p, x0, y0 - 22, tx, ty - 22, hitOf(p), tx, ty) then
      self.skipShot, self.sheetHit = true, t.uid
      self.hitWait = max(0.08, min(0.25, hypot(tx - x0, ty - y0) / 900))
    end
    return
  end
  local nm = FxMap.MELEE[id]
  local c = cfg(nm)
  if not c then self.plainShot = e.ranged; return end
  local dir = dx >= 0 and 1 or -1
  local x, y = tx - dir * min(52, math.abs(dx)), ty
  if c.on == 'target' then x = tx elseif c.on == 'self' then x, y = x0, y0 end
  if self:sheet(nm, x, y, { flip = dir < 0 }) then
    self.sheetHit, self.skipShot, self.hitWait = t.uid, e.ranged, nil
    local base = nm:match('^[^@]+')
    if base == 'hammer-smash' or base == 'heavy-cleave' then self:addShake(1.5) end
  end
end

function P:drawSheets(back)
  for _, q in ipairs(self.sheets) do
    if q.back == back and not q.wait then FxS.draw(q.name, q.t, q.x, q.y, q.flip, q.vx and 1 or clamp01((q.cut - q.t) / 0.15), q.rot) end
  end
end

function P:hit(e)
  local a = self:anim(e.uid)
  if a.hitT > 0.25 or e.crit then a.hitT = 0 end -- 섬광·찌그러짐은 0.25초에 한 번 (연타에도 몸이 보이게)
  if e.sx and e.sy then
    local d = hypot(e.x - e.sx, e.y - e.sy)
    if d == 0 then d = 1 end
    a.kx, a.ky, a.kt = (e.x - e.sx) / d, (e.y - e.sy) / d, min(0.2, 0.08 + e.pct)
  end
  local tgt = self:byUid(e.uid)
  if tgt and tgt.summoned and e.side == 0 then self:burst(e.x, e.y, 1, { '#ffb0b0' }, { speed = 1.2, life = 0.2 }); return end
  if e.kind == 'skill' then
    local nm = self:skillFx('hit', function(c)
      local g = self:byUid(c.uid)
      return c.side ~= e.side and self.clock - c.t < 0.8 and g and g.x == e.sx and g.y == e.sy
    end)
    if nm then -- on = 'self'(생명 흡수처럼 맞은 쪽에서 시전자에게 오는 것)는 시전자 발밑에서 맞은 쪽을 보고
      local me = cfg(nm).on == 'self'
      local x, y = me and e.sx or e.x, me and e.sy or e.y
      self:sheet(nm, x * self.s, y * self.s + 24, { flip = e.sx > e.x })
    end
  end
  if e.kind == 'atk' and self.sheetHit == e.uid then
    self.sheetHit = nil
    if e.crit and not self:sheet('crit-hit', e.x * self.s, (self.anims[e.uid] and self.anims[e.uid].fy) or e.y * self.s + 24, { wait = self.hitWait }) then
      self:burst(e.x, e.y, 9, { '#fff3b0', '#ffd23f', '#ff9d3c' }, { speed = 3.2, life = 0.3 })
    end
  else
    local spark = e.side == 0 and { '#ffb0b0', '#ff6b6b' } or e.crit and { '#fff3b0', '#ffd23f', '#ff9d3c' } or e.kind == 'proc' and { '#c9fbff', '#7fe8ff' } or { '#ffffff', '#ffe9a8' }
    self:burst(e.x, e.y, e.crit and 9 or 3, spark, { speed = e.crit and 3.2 or 1.8, life = 0.3 })
  end
  if e.crit and e.side == 1 and e.pct > 0.3 then self.freeze = max(self.freeze, 0.06); self:addShake(3) end
  local col = e.side == 0 and '#ff9a9a' or e.crit and '#ffd23f' or e.kind == 'skill' and '#d8b4ff' or e.kind == 'proc' and '#8ff0ff' or '#ffffff'
  local c = self.combo[e.uid]
  if c and c.t < 0.25 and not c.heal then
    c.v = c.v + e.v
    c.crit = c.crit or e.crit
    c.x, c.y, c.t = e.x, e.y, min(c.t, 0.1)
    if c.crit then c.color = '#ffd23f' end
    return
  end
  local n = { uid = e.uid, x = e.x, y = e.y, v = e.v, crit = e.crit, color = col, t = 0, life = 0.85, j = rnd(-0.25, 0.25), heal = false }
  self.combo[e.uid] = n
  self.nums[#self.nums + 1] = n
end

function P:death(e)
  local b = self.b
  local a = e.uid and self.anims[e.uid]
  local fall = (a and a.kt > 0 and a.kx ~= 0) and (a.kx > 0 and 1 or -1) or (e.side == 0 and -1 or 1) -- 밀려난 쪽, 없으면 등 뒤
  self.corpses[#self.corpses + 1] = { x = e.x, y = e.y, id = e.tpl, size = e.size, side = e.side, summoned = e.summoned, t = 0, life = e.summoned and 0.55 or 0.8, fall = fall, boss = e.boss }
  self:burst(e.x, e.y, e.boss and 60 or 14, e.side == 1 and { '#ffb3bb', '#ff5d6c', '#7a2333' } or { '#c9f3ff', '#4fd1ff', '#1d4a66' },
    { speed = e.boss and 5 or 2.6, kind = 'shard', add = false, g = 3, life = 0.7 })
  if e.summoned and e.side == 0 then self:burst(e.x, e.y, 6, { '#d6fff6', '#7fffd4' }, { kind = 'wisp', vy = -0.8, speed = 0.6 }) end
  if e.side == 1 then
    self.lastEnemyDeath = { x = e.x, y = e.y }
    local ds = self.enemyDeaths
    ds[#ds + 1] = b.t
    while #ds > 0 and b.t - ds[1] > 0.6 do table.remove(ds, 1) end
    local lv = min(5, #ds)
    if lv >= 3 and lv > self.streakShown then
      self.streakShown = lv
      local keep = {}
      for _, v in ipairs(self.banners) do
        local streak = false
        for _, s in ipairs(STREAK) do if v.text == s then streak = true end end
        if not streak then keep[#keep + 1] = v end
      end
      self.banners = keep
      self:banner(STREAK[lv - 2], lv >= 5 and '#ff7a45' or '#ffd166', lv >= 5)
    end
    if #ds < 2 then self.streakShown = 0 end
  end
  if e.boss then
    self.freeze = 0.14; self:slowmo(0.2, 1.6); self:zoomTo(e.x, e.y, 1.35, 1.6); self:flash(0.5); self.shake = 16
    self.banners = {}
    self:banner('심연의 군주 처치!', '#ffd166', true)
    for i = 0, 3 do self:trace({ k = 'ring', x = e.x, y = e.y, r = 2 + i * 1.5, color = i % 2 == 1 and '#ffd166' or '#ff4d6d', style = 'dark' }, 0.7, -i * 0.08) end
  end
end

function P:ringParticles(x, y, r, style)
  if not style or r > 4 then return end
  local cols = STYLE_COLORS[style] or { '#ffffff' }
  local n = round(8 + r * 8)
  if style == 'fire' then self:burst(x, y, n, cols, { kind = 'dot', speed = 2.4 * r, vy = -0.6, size = 0.07, life = 0.55 }); self:flash(0.025, '#ff9d3c')
  elseif style == 'ice' then self:burst(x, y, n, cols, { kind = 'shard', add = true, speed = 2.6 * r, life = 0.5 })
  elseif style == 'earth' then
    self:burst(x, y, n, cols, { kind = 'square', add = false, speed = 2.2 * r, g = 6, vy = -2, size = 0.06, life = 0.7 })
    self:burst(x, y + 0.2, 8, { '#5d4630', '#3d2f22' }, { kind = 'smoke', add = false, speed = 0.8, size = 0.16, life = 0.8 })
  elseif style == 'blade' then self:burst(x, y, 6, cols, { kind = 'shard', speed = 2.6 * r, life = 0.3 })
  elseif style == 'holy' or style == 'spirit' then self:burst(x, y, n, cols, { kind = 'wisp', speed = 0.6, vy = -0.9, life = 0.8 })
  elseif style == 'poison' then self:burst(x, y, n, cols, { kind = 'dot', speed = 1.4 * r, vy = -0.4, life = 0.8 })
  elseif style == 'shock' then self:burst(x, y, n, cols, { speed = 3.4 * r, life = 0.35 }); self:flash(0.06)
  elseif style == 'shield' then self:burst(x, y, 10, cols, { kind = 'wisp', speed = 0.8, vy = -0.5 })
  end
end

-- 증강체 고유 연출: 무엇이 터졌는지 화면에서 읽히게
function P:augFx(id, x, y, uid)
  local f = uid and self:byUid(uid)
  if id == 'chain' then self:burst(x, y, 6, { '#fff7c2', '#ffe066', '#ffb703' }, { speed = 3 })
  elseif id == 'echo' or id == 'ring' then
    if f then
      local sid = self:sprId(f)
      self:trace({ k = 'ghost', x = x, y = y, color = id == 'echo' and '#c9a8ff' or '#ffd166', id = sid, flip = Spr.flipFor(sid, f.side), r = f.size }, 0.5)
    end
  elseif id == 'soulpact' then self:burst(x, y, 10, { '#e8fffb', '#7fffd4', '#3fd1b0' }, { kind = 'wisp', vy = -1.2, speed = 0.6, life = 0.9 })
  elseif id == 'laststand' then
    self:trace({ k = 'ring', x = x, y = y, r = 1.4, color = '#ffd54a', style = 'shock' }, 0.5)
    self:burst(x, y, 16, { '#fff3b0', '#ffd54a' }, { speed = 2.4 }); self:addShake(3)
  elseif id == 'manasurge' then self:burst(x, y, 8, { '#bfe1ff', '#5aa9ff' }, { kind = 'wisp', vy = -0.8, speed = 0.6 })
  elseif id == 'executioner' then
    self:trace({ k = 'slash', x = x, y = y, color = '#ff4d4d' }, 0.35)
    self:burst(x, y, 14, { '#ffd0d0', '#ff4d4d', '#8a0f1a' }, { kind = 'shard', speed = 3.4 }); self.freeze = max(self.freeze, 0.05); self:addShake(5)
  elseif id == 'martyr' then self:burst(x, y, 10, { '#fff5d6', '#ffd166' }, { kind = 'wisp', vy = -1, speed = 0.5, life = 1 })
  elseif id == 'smite' then self:trace({ k = 'pillar', x = x, y = y, color = '#fff59d' }, 0.35); self:addShake(4)
  elseif id == 'splitsoul' or id == 'undead' then
    self:burst(x, y, 14, id == 'undead' and { '#c9fff2', '#62e0c8' } or { '#e3d1ff', '#9a6bff' }, { kind = 'wisp', vy = -1, speed = 0.9, life = 0.9 })
  elseif id == 'rebirth' then self:burst(x, y, 40, { '#fff3b0', '#ffb74d', '#ff5d3c' }, { kind = 'dot', speed = 4, vy = -1 }); self:flash(0.25, '#ff9d3c'); self:slowmo(0.4, 0.5)
  elseif id == 'corpse' then self:addShake(2)
  elseif id == 'res_bomb' then self:flash(0.08, '#7fffd4')
  end
  -- 공명 컷인: 그 공명의 짝 증강체(또는 공명 자체)가 처음 터질 때 한 번
  for _, r in ipairs(self.res) do
    if not self.resShown[r.id] then
      local hit = false
      for _, x2 in ipairs(r.ids) do if x2 == id then hit = true end end
      if hit then
        self.resShown[r.id] = true
        self.cutins[#self.cutins + 1] = { res = r, t = 0 }
        self:slowmo(0.35, 0.7); self:flash(0.14, '#fff3b0')
        break
      end
    end
  end
end

-- ── 시간: speed = 배속 (1·2·4)
function P:update(dt, speed)
  if self.finished then return end
  dt = min(0.1, dt)
  local b = self.b
  if self.slowT > 0 then self.slowT = self.slowT - dt; if self.slowT <= 0 then self.slow = 1 end end
  local simDt = dt * speed * self.slow
  if self.freeze > 0 then self.freeze = self.freeze - dt; simDt = 0 end
  self.acc = self.acc + simDt
  local n = 0
  while self.acc >= STEP and not b.done and n < 800 do
    b:step(STEP)
    self.acc = self.acc - STEP
    self:ingest()
    n = n + 1
  end
  if self.acc > 1 then self.acc = 0 end
  if b.done and not self.ended then
    self.ended = true
    if b.win then self:banner('승리!', '#7dffa0', true); self:slowmo(0.3, 0.9); self:zoomTo(self.lastEnemyDeath.x, self.lastEnemyDeath.y, 1.18, 1.2); self.sfx('victory')
    else self:banner('패배…', '#ff6b6b', true); self.sfx('defeat') end
  end
  local vdt = dt * min(2, speed) * (self.freeze > 0 and 0.15 or self.slow)
  self.clock = self.clock + vdt
  self:age(dt, vdt)
  if b.done then
    self.endT = self.endT + dt
    if self.endT > (b.win and 1.7 or 1.3) then self.finished = true end
  end
end

-- 남은 전투를 연출 없이 끝까지
function P:skip()
  local b = self.b
  b.keepFx = false
  while not b.done do b:step(STEP) end
  self.finished = true
end

local function age(list, dt)
  local out = {}
  for _, e in ipairs(list) do
    e.t = e.t + dt
    if e.t < e.life then out[#out + 1] = e end
  end
  return out
end

function P:age(dt, vdt)
  local s, cam = self.s, self.cam
  -- 카메라: 잡아 둔 동안 목표로, 끝나면 전장 가운데로 천천히
  if cam.hold > 0 then cam.hold = cam.hold - dt
  else cam.tz, cam.tx, cam.ty = 1, W / 2, H / 2 end
  local k = min(1, dt * 6)
  cam.z = cam.z + (cam.tz - cam.z) * k
  cam.x = cam.x + (cam.tx - cam.x) * k
  cam.y = cam.y + (cam.ty - cam.y) * k
  local hw, hh = W / (2 * cam.z), H / (2 * cam.z)
  cam.x = max(hw - W * 0.14, min(W * 1.14 - hw, cam.x))
  cam.y = max(hh - H * 0.14, min(H * 1.14 - hh, cam.y))
  self.shake = self.shake * 0.02 ^ dt
  local keep = {}
  for _, q in ipairs(self.sheets) do
    if q.wait then q.wait = q.wait - vdt; if q.wait <= 0 then q.wait = nil end
    else q.t = q.t + vdt * q.sp end
    if q.vx then q.x, q.y = q.x + q.vx * vdt, q.y + q.vy * vdt end
    if q.t < q.cut then keep[#keep + 1] = q end
  end
  self.sheets = keep
  self.flashA = self.flashA * 0.0005 ^ dt

  -- 떠다니는 입자
  local z = self.zone.amb
  for _, a in ipairs(self.amb) do
    if z == 'firefly' then
      a.vx = (a.vx + rnd(-0.3, 0.3) * vdt) * 0.98
      a.vy = (a.vy + rnd(-0.3, 0.3) * vdt) * 0.98
    elseif z == 'ash' then a.vy = 0.18; a.vx = sin(self.clock + a.ph) * 0.1
    else a.vy = -0.22; a.vx = sin(self.clock * 0.7 + a.ph) * 0.08 end
    a.x, a.y = a.x + a.vx * vdt, a.y + a.vy * vdt
    if a.y < -0.2 then a.y = H + 0.2 end
    if a.y > H + 0.2 then a.y = -0.2 end
    if a.x < -0.2 then a.x = W + 0.2 end
    if a.x > W + 0.2 then a.x = -0.2 end
  end

  -- 유닛 동작 시계 + 공속이 아주 빠르면 불씨
  for _, f in ipairs(self.b.fighters) do
    if f.alive then
      local a = self:anim(f.uid)
      a.lt, a.kt = max(0, a.lt - vdt), max(0, a.kt - vdt)
      a.hitT, a.castT, a.spawnT = a.hitT + vdt, a.castT + vdt, a.spawnT + vdt
      a.at = (a.at or 9) + vdt
      if vdt > 0 then -- 걸음: 움직인 거리로 통통 튀는 박자를 잰다 (순간이동처럼 크게 뛴 것은 빼고)
        local d = a.px and hypot(f.x - a.px, f.y - a.py) or 0
        if d > 0.5 then d = 0 end
        a.walk = (a.walk or 0) + d
        a.mv = (a.mv or 0) + (d / vdt - (a.mv or 0)) * min(1, vdt * 10)
        a.px, a.py = f.x, f.y
      end
      local ratio = f.hp / f.maxHp
      a.hpLag = a.hpLag > ratio and max(ratio, a.hpLag - max(0.15, (a.hpLag - ratio) * 2.5) * vdt) or ratio
      if f.asBonus > 0.6 then
        local k2 = clamp01((f.asBonus - 0.6) / 3)
        if love.math.random() < k2 * vdt * 30 then
          self.parts[#self.parts + 1] = { x = f.x + rnd(-0.25, 0.25), y = f.y + rnd(-0.3, 0.2), vx = rnd(-0.2, 0.2), vy = -rnd(0.8, 1.6), t = 0, life = 0.4, size = 0.05, color = '#ff7a45', kind = 'dot', g = 0, add = true, rot = 0, vr = 0 }
        end
      end
    end
  end

  self.corpses = age(self.corpses, vdt)
  self.traces = age(self.traces, vdt)
  -- 불덩이 궤적은 날아가며 불씨를 흘린다
  for _, t in ipairs(self.traces) do
    local e = t.fx
    if e.k == 'shot' and e.style == 'fire' and t.t >= 0 then
      local q = min(1, t.t / t.life * 1.25)
      if q < 1 then
        self.parts[#self.parts + 1] = { x = e.x1 + (e.x2 - e.x1) * q, y = e.y1 + (e.y2 - e.y1) * q, vx = rnd(-0.3, 0.3), vy = rnd(-0.6, -0.1), t = 0, life = 0.3, size = 0.06, color = '#ff9d3c', kind = 'dot', g = 0, add = true, rot = 0, vr = 0 }
      end
    end
  end
  self.parts = age(self.parts, vdt)
  for _, p in ipairs(self.parts) do
    p.vy = p.vy + p.g * vdt
    p.x, p.y, p.rot = p.x + p.vx * vdt, p.y + p.vy * vdt, p.rot + p.vr * vdt
    if p.kind ~= 'wisp' then
      p.vx = p.vx * 0.12 ^ vdt
      if p.g == 0 then p.vy = p.vy * 0.12 ^ vdt end
    end
  end
  self.nums = age(self.nums, vdt)
  self.banners = age(self.banners, dt)
  local cut = {}
  for _, c in ipairs(self.cutins) do c.t = c.t + dt; if c.t < 1.5 then cut[#cut + 1] = c end end
  self.cutins = cut
end

-- ── 그리기
function P:draw()
  local s, cam, PX = self.s, self.cam, self.px
  lg.push('all')
  lg.setScissor(self.x0, self.y0, self.w, self.h)
  local sh = self.shake * PX
  lg.translate(self.x0 + self.w / 2 + (love.math.random() - 0.5) * sh, self.y0 + self.h / 2 + (love.math.random() - 0.5) * sh)
  lg.scale(cam.z)
  lg.translate(-cam.x * s, -cam.y * s)
  self:background()
  self:ambient()
  for _, c in ipairs(self.corpses) do self:corpse(c) end
  self:drawSheets(true)
  local fs = {}
  for _, f in ipairs(self.b.fighters) do if f.alive then fs[#fs + 1] = f end end
  table.sort(fs, function(p, q) return p.y < q.y or (p.y == q.y and p.uid < q.uid) end)
  for _, f in ipairs(fs) do self:unit(f) end
  self:drawSheets(false)
  for _, t in ipairs(self.traces) do if t.t >= 0 then self:drawTrace(t) end end
  self:drawParts()
  for _, n in ipairs(self.nums) do self:num(n) end
  lg.pop()

  -- 화면 고정 층
  lg.push('all')
  lg.setScissor(self.x0, self.y0, self.w, self.h)
  local x0, y0, w, h = self.x0, self.y0, self.w, self.h
  local b = self.b
  if (b.counts.timewarp or 0) > 0 and b.t <= 3.5 then color('#7fb4ff', 0.18 * (1 - b.t / 3.5)); lg.rectangle('fill', x0, y0, w, h) end
  local boss = self.zoneI == 3 and 0.35 + 0.15 * sin(self.clock * 3) or 0
  color(boss > 0 and '#5a0014' or '#000000', boss > 0 and 0.55 + boss * 0.4 or 0.55)
  lg.draw(G.vignette, x0, y0, 0, w / G.vignette:getWidth(), h / G.vignette:getHeight())
  for i, v in ipairs(self.banners) do
    local p = v.t / v.life
    local a = p < 0.1 and p / 0.1 or p > 0.75 and (1 - p) / 0.25 or 1
    local punch = 1 + max(0, 1 - p * 7) * 0.5
    local px = (v.big and 36 or 24) * punch
    txt(v.text, x0 + w / 2, y0 + h * 0.2 + (i - 1) * (v.big and 36 or 24) * 1.4, px, v.color, a)
  end
  if self.cutins[1] then self:cutIn(self.cutins[1]) end
  if self.flashA > 0.01 then color(self.flashC, self.flashA); lg.rectangle('fill', x0, y0, w, h) end
  lg.pop()
end

function P:background()
  local s, z = self.s, self.zone
  color(z.bot)
  lg.rectangle('fill', -W * s, -H * s, W * 3 * s, H * 3 * s)
  lg.setColor(1, 1, 1)
  if self.bg then
    -- 배경 그림(게임 화면 1:1)을 전장 가운데에 맞추고 진영 칸은 선으로
    local k = 1
    lg.draw(self.bg, W / 2 * s - self.bg:getWidth() * k / 2, H / 2 * s - self.bg:getHeight() * k / 2, 0, k, k)
    if B.HEX then self:hexGrid() end
    for side = 0, B.HEX and -1 or 1 do
      color(side == 1 and '#d04648' or '#597dce', 0.35)
      for c2 = 0, 2 do
        for row = 0, 3 do
          local cx, cy = B.cellXY(c2 * 4 + row, side)
          local x0, y0, w = round(cx * s - 0.42 * s), round(cy * s - 0.42 * s), round(0.84 * s)
          lg.rectangle('fill', x0, y0, w, 1); lg.rectangle('fill', x0, y0 + w - 1, w, 1)
          lg.rectangle('fill', x0, y0, 1, w); lg.rectangle('fill', x0 + w - 1, y0, 1, w)
        end
      end
    end
  else
    lg.draw(M.zoneFloor(self.zoneI), -PAD_X / 2 * s, -PAD_Y / 2 * s, 0, s / 32, s / 32)
    if B.HEX then self:hexGrid() end
  end
  if z.crack ~= '' and self.zoneI >= 2 then
    lg.setBlendMode('add')
    color(z.crack, (0.25 + 0.15 * sin(self.clock * (self.zoneI == 3 and 3 or 1.5))) * 0x33 / 255)
    G.radial(G.glow, W / 2 * s, H * 0.6 * s, W * 0.5 * s)
    lg.setBlendMode('alpha')
  end
end

-- 확장: 육각 칸. 진영 배치 칸은 진영 색 테두리와 옅은 바닥, 가운데 칸은 흐린 테두리만
local HEXV = {}
for i = 0, 5 do local a = i * math.pi / 3; HEXV[#HEXV + 1] = { cos(a), sin(a) } end -- 평평한 위 (core/battle.lua)
function P:hexGrid()
  local s = self.s
  local r = s / math.sqrt(3) - 2 -- 꼭짓점까지 (이웃 칸과 2px 띄운다)
  lg.setLineStyle('rough')
  for _, id in ipairs(B.HIDS) do
    local h = B.HX[id]
    local z = B.hexZone(id)
    local cx, cy = h.x * s, h.y * s
    local v = {}
    for _, d in ipairs(HEXV) do v[#v + 1] = round(cx + d[1] * r); v[#v + 1] = round(cy + d[2] * r) end
    local col = z == 0 and '#597dce' or z == 1 and '#d04648' or '#deeed6'
    if z then color(col, 0.08); lg.polygon('fill', v) end
    color(col, z and 0.5 or 0.2)
    lg.polygon('line', v)
  end
end

function P:ambient()
  local s, z = self.s, self.zone.amb
  lg.setBlendMode(z == 'ash' and 'alpha' or 'add')
  local col = z == 'firefly' and '#d8ff8a' or z == 'ash' and '#9aa3b5' or self.zoneI == 3 and '#ff7a45' or '#c77dff'
  for _, a in ipairs(self.amb) do
    local tw = 0.5 + 0.5 * sin(self.clock * 3 + a.ph)
    color(col, z == 'ash' and 0.35 or 0.25 + tw * 0.55)
    lg.circle('fill', a.x * s, a.y * s, max(1, (z == 'ash' and 1.4 or 1.8 + tw) * self.px))
  end
  lg.setBlendMode('alpha')
end

function P:corpse(c)
  local s = self.s
  local p = c.t / c.life
  local R = c.size * 0.5 * s * (c.summoned and 0.8 or 1)
  local size = pixSize(R, c.size > 1 and 2.3 or 2.0, Spr.cell(c.id))
  local X, feet = c.x * s, c.y * s + footOff(size, R)
  if c.summoned then -- 소환수는 떠오르며 사라진다
    lg.setColor(1, 1, 1, 1 - p)
    Spr.draw(c.id, 0, X, feet - p * R, size, Spr.flipFor(c.id, c.side), 1 - p * 0.3, 1 - p * 0.3, p < 0.2)
    return
  end
  -- 쓰러짐: 발을 축으로 점점 빨리 넘어가고(0~0.4) 바닥에 닿으면 먼지, 그 뒤 흐려진다
  local q = min(1, p / 0.4)
  local ang = c.fall * (math.pi * 0.45) * q * q
  if q >= 1 and not c.landed then
    c.landed = true
    self:burst(c.x + c.fall * c.size * 0.45, c.y + c.size * 0.45, c.boss and 16 or 6, { '#8a7a6a', '#5a4d44' }, { kind = 'smoke', add = false, speed = 0.5, size = 0.1, life = 0.5, vy = -0.2 })
  end
  lg.push()
  lg.translate(X, feet)
  lg.rotate(ang)
  lg.setColor(1, 1, 1, p < 0.5 and 1 or 1 - (p - 0.5) / 0.5)
  Spr.draw(c.id, 0, 0, 0, size, Spr.flipFor(c.id, c.side), 1, 1, p < 0.12)
  lg.pop()
end

function P:unit(f)
  local s, a, clock, PX = self.s, self:anim(f.uid), self.clock, self.px
  local R = f.size * 0.5 * s * (f.summoned and 0.8 or 1)
  local size = pixSize(R, f.boss and 2.3 or 2.0, Spr.cell(self:sprId(f)))
  local baseX, baseY = f.x * s, f.y * s + footOff(size, R) -- 발밑: 칸 가운데 조금 아래 (그림 크기와 무관)
  local bh = Spr.bodyH(self:sprId(f), size) -- 몸 키: 오라·체력바 높이
  a.fy = baseY -- 시트 효과가 이 유닛 발밑에 붙을 때 쓴다
  local X, feet = baseX, baseY
  local lean = 0
  local sx, sy = 1, 1 + sin(clock * 3 + f.uid) * 0.025
  if a.lt > 0 and a.ranged then
    -- 원거리: 몸이 조금 물러나며 머리가 뒤로 젖혀지는 반동
    local p = 1 - a.lt / 0.12
    local kk = sin(p * math.pi)
    X, feet = X + a.lx * kk * R * 0.55, feet + a.ly * kk * R * 0.55
    lean = -0.16 * a.dir * kk
  elseif a.lt > 0 then
    -- 근접: 살짝 뒤로 젖혀 모았다가(0~0.25) 앞으로 내지르고(0.25~0.45) 돌아온다
    local p = 1 - a.lt / 0.2
    local kk, ln
    if p < 0.25 then kk, ln = -0.15 * p / 0.25, -0.22 * p / 0.25
    elseif p < 0.45 then local q = (p - 0.25) / 0.2; kk, ln = -0.15 + 1.15 * q, -0.22 + 0.64 * q; sx, sy = sx * (1 + 0.1 * q), sy * (1 - 0.07 * q)
    else local q = 1 - (p - 0.45) / 0.55; kk, ln = q * q, 0.42 * q * q end
    X, feet = X + a.lx * kk * R * 0.55, feet + a.ly * kk * R * 0.55
    lean = ln * (a.dir or 1)
  end
  if a.kt > 0 then local kk = a.kt / 0.2; X, feet = X + a.kx * kk * R * 0.3, feet + a.ky * kk * R * 0.3; lean = lean + a.kx * kk * 0.18 end
  local mv = clamp01(((a.mv or 0) - 0.15) / 0.6)
  local step = 0
  if mv > 0 and a.lt <= 0 then -- 걸음: 다리를 번갈아 내딛고, 두 발이 모일 때 몸이 올라가고 벌어질 때 내려간다
    local ph = (a.walk or 0) * 7
    step = sin(ph) * mv
    if not Spr.walk(self:sprId(f)) then -- 걷기 프레임이 있으면 그 그림에 오르내림이 들어 있다
      feet = feet - (1 - math.abs(sin(ph))) * R * 0.1 * mv
      lean = lean + sin(ph) * 0.03 * mv
    end
  end
  if a.castT < 0.3 then feet = feet - sin(a.castT / 0.3 * math.pi) * R * 0.18 end -- 시전: 제자리에서 살짝 뜀
  if a.spawnT < 0.35 then local k2 = max(0.05, easeOutBack(a.spawnT / 0.35)); sx, sy = sx * k2, sy * k2 end
  if a.hitT < 0.1 then local kk = 1 - a.hitT / 0.1; sx, sy = sx * (1 + 0.14 * kk), sy * (1 - 0.12 * kk) end
  if a.castT < 0.3 then local kk = 1 - a.castT / 0.3; sx, sy = sx * (1 - 0.06 * kk), sy * (1 + 0.2 * kk) end
  local cy = feet - bh * 0.53 -- 몸 가운데 (오라 중심)
  local col = teamColor(f)

  -- 그림자 + 발밑 받침 (팀·별 색)
  color('#000a')
  lg.ellipse('fill', baseX, baseY, R * 0.85, R * 0.27)
  if not f.summoned or f.tpl.id == 'shade' then
    color(col, 0.9 * 0x26 / 255)
    lg.ellipse('fill', baseX, baseY, R * 0.78, R * 0.25)
    color(col, 0.9)
    lg.setLineWidth(max(1, (f.star >= 2 and f.side == 0 and 3 or 2) * PX))
    lg.ellipse('line', baseX, baseY, R * 0.78, R * 0.25)
  end

  -- 오라 (가산 합성)
  local stealth = f.invulnT > 0 and not f.st.ls and hasTrait(f, 'shadow')
  lg.setBlendMode('add')
  local function aura(c, k2, r2)
    color(c, 0x90 / 255 * clamp01(k2))
    G.radial(G.glow, X, cy, R * (r2 or 1.25) * 1.5)
  end
  if f.side == 0 and not f.summoned and (self.b.counts.lonehero or 0) > 0 then aura('#ffcc4d', 0.55 + 0.2 * sin(clock * 2)) end
  if f.asBonus > 0.6 then
    local k2 = clamp01((f.asBonus - 0.6) / 3)
    aura('#ff4d2e', 0.35 + 0.5 * k2 * (0.8 + 0.2 * sin(clock * 20 + f.uid)), 1.1 + k2 * 0.4)
  end
  if f.invulnT > 0 and f.st.ls then
    local hb = 0.6 + 0.4 * math.abs(sin(clock * 9))
    aura('#ffd54a', hb, 1.3)
    sx, sy = sx * (1 + 0.06 * hb), sy * (1 + 0.06 * hb)
  end
  if a.castT < 0.35 then aura(traitColor(f), 1 - a.castT / 0.35, 1.4) end
  if f.boss then aura('#ff2d55', 0.4 + 0.2 * sin(clock * 4), 1.15) end
  if f.echo then aura('#9a3bff', 0.4 + 0.15 * sin(clock * 3 + f.uid), 1.1) end -- 심연에 물든 기록
  local glow = f.glow ~= '' and f.glow or (f.tpl.flee and '#dad45e' or nil)
  if glow then aura(glow, 0.45 + 0.15 * sin(clock * 6 + f.uid), 1.05) end
  if f.tpl.id == 'spirit' or f.tpl.id == 'shade' then aura(f.tpl.id == 'spirit' and '#7fffd4' or '#d18cff', 0.5, 0.9) end
  lg.setBlendMode('alpha')

  -- 본체: 도트 스프라이트 (아군은 오른쪽을 보게 뒤집음)
  local id, fr = self:sprId(f), self:frameOf(f.uid)
  local flip = Spr.flipFor(id, f.side)
  local fy = feet + (f.tpl.id == 'spirit' and sin(clock * 4 + f.uid) * R * 0.12 or 0)
  -- 공격 동작 프레임이 있으면 공격하는 동안(ATK_T) 그 프레임을 그리고, 몸 기울이기는 프레임이 대신한다
  -- 다음 공격이 모으기 시간 안에 오면 미리 모으기 시작해서, 공격(피해) 순간에 맞히는 프레임이 오게 한다.
  -- 전투 결과는 그대로이고 그리기만 f.cd(다음 공격까지 남은 시간)를 본다
  local atkP
  local atkS = Spr.atk(id)
  if atkS then
    local hitAt = atkS.hit / #atkS.qs * ATK_T
    local t = f.target
    local soon = t and t.alive and f.stunT <= 0 and not (f.maxMana > 0 and f.mana >= f.maxMana) and f.cd > 0 and f.cd <= hitAt
      and hypot(t.x - f.x, t.y - f.y) <= f.range + (t.size - 0.72) * 0.5
    if soon then atkP = (hitAt - f.cd) / ATK_T
    elseif (a.at or 9) < ATK_T - hitAt then atkP = (hitAt + a.at) / ATK_T end
  end
  local function body(tint)
    if atkP then Spr.drawAtk(id, atkP, X, fy, size, flip, sx, sy, tint, 0); return true end
    if step ~= 0 and Spr.walk(id) then Spr.drawWalk(id, (a.walk or 0) * 7 / (2 * math.pi), X, fy, size, flip, sx, sy, tint); return true end
    return Spr.draw(id, fr, X, fy, size, flip, sx, sy, tint, lean, step)
  end
  lg.setColor(1, 1, 1, stealth and 0.45 or (f.tpl.id == 'spirit' or f.tpl.id == 'shade') and 0.78 or 1)
  if not body(false) then
    color(col)
    lg.rectangle('fill', X - size * 0.3, fy - size * 0.8, size * 0.6, size * 0.8)
  end
  if a.hitT < 0.09 then lg.setColor(1, 1, 1, (1 - a.hitT / 0.09) * (f.boss and 0.4 or 0.8)); body(true) end
  if f.slowT > 0 then color('#8fe3ff', 0.4); body(true) end
  if stealth then color('#9a6bff', 0.35); body(true) end
  if f.echo then color('#4a1a78', 0.35); body(true) end

  -- 머리 위: 기절 별 · 체력 · 마나 · 별
  local top = max(10 * PX, feet - bh - 4)
  if f.stunT > 0 then
    for i = 0, 2 do
      local ang = clock * 5 + (i * TAU) / 3
      txt('★', X + cos(ang) * R * 0.6, top - R * 0.15 + sin(ang) * R * 0.18, 12, '#dad45e', 1, { stroke = false })
    end
  end
  if f.boss then return end
  if f.summoned and f.hp >= f.maxHp then return end
  local bw = round(R * (f.summoned and 1.3 or 1.8))
  local bx, bh = round(X - bw / 2), max(3, round(R * 0.12))
  local by = round(top - bh - 3)
  local tot = max(f.maxHp, f.hp + f.shield)
  local hpw = round((bw * f.hp) / tot)
  local own = f.side == 0 and not f.summoned
  if own and f.star >= 2 then -- 2·3성은 체력바 테를 은·금으로
    color('#140c1c'); lg.rectangle('fill', bx - 2, by - 2, bw + 4, bh + 4)
    color(G.STAR_C[f.star]); lg.rectangle('fill', bx - 1, by - 1, bw + 2, bh + 2)
  else color('#140c1c'); lg.rectangle('fill', bx - 1, by - 1, bw + 2, bh + 2) end
  color('#442434'); lg.rectangle('fill', bx, by, bw, bh)
  color('#deeed6'); lg.rectangle('fill', bx, by, round((bw * a.hpLag * f.maxHp) / tot), bh)
  color(f.side == 1 and '#d04648' or f.summoned and '#6dc2ca' or '#6daa2c'); lg.rectangle('fill', bx, by, hpw, bh)
  color('#ffffff33'); lg.rectangle('fill', bx, by, hpw, 1)
  if f.shield > 0 then color('#8595a1'); lg.rectangle('fill', bx + hpw, by, round((bw * f.shield) / tot), bh) end
  if f.maxMana > 0 then
    color('#140c1c'); lg.rectangle('fill', bx - 1, by + bh + 1, bw + 2, 3)
    color(f.mana >= f.maxMana * 0.95 and '#6dc2ca' or '#597dce'); lg.rectangle('fill', bx, by + bh + 2, round(bw * min(1, f.mana / f.maxMana)), 1)
  end
  if own and f.star >= 2 then G.pips(f.star, bx - 6, by + bh / 2, G.STAR_C[f.star], -1) end -- 성급 점은 체력바 왼쪽
end

function P:drawParts()
  local s = self.s
  for _, p in ipairs(self.parts) do
    local q = p.t / p.life
    lg.setBlendMode(p.add and 'add' or 'alpha')
    color(p.color, (1 - q) * (p.kind == 'smoke' and 0.6 or 1))
    local X, Y = p.x * s, p.y * s
    local S = p.size * s * (p.kind == 'smoke' and 1 + q * 1.5 or 1 - q * 0.5)
    local k = p.kind
    if k == 'spark' then
      local sp = hypot(p.vx, p.vy) * s * 0.03 + 1
      lg.setLineWidth(max(1, S * 0.5))
      lg.line(X, Y, X - p.vx * sp, Y - p.vy * sp)
    elseif k == 'shard' then
      lg.push(); lg.translate(X, Y); lg.rotate(p.rot)
      lg.polygon('fill', 0, -S, S * 0.45, 0, 0, S, -S * 0.45, 0)
      lg.pop()
    elseif k == 'square' then
      lg.push(); lg.translate(X, Y); lg.rotate(p.rot)
      lg.rectangle('fill', -S / 2, -S / 2, S, S)
      lg.pop()
    elseif k == 'wisp' then lg.circle('fill', X + sin(p.t * 9 + p.rot) * S, Y, max(0.5, S * 0.6))
    else lg.circle('fill', X, Y, max(0.5, S * 0.6)) end
  end
  lg.setBlendMode('alpha')
end

function P:drawTrace(t)
  local s, PX = self.s, self.px
  local p, e = t.t / t.life, t.fx
  local k = e.k
  if k == 'shot' then
    lg.setBlendMode('add')
    if e.style == 'snipe' then
      color(e.color, 1 - p); lg.setLineWidth(max(1, 6 * (1 - p) * PX)); lg.line(e.x1 * s, e.y1 * s, e.x2 * s, e.y2 * s)
      color('#ffffff', 1 - p); lg.setLineWidth(max(1, 2 * (1 - p) * PX)); lg.line(e.x1 * s, e.y1 * s, e.x2 * s, e.y2 * s)
    else
      local q, tail = min(1, p * 1.25), e.style == 'fire' and 0.35 or 0.22
      local hx, hy = (e.x1 + (e.x2 - e.x1) * q) * s, (e.y1 + (e.y2 - e.y1) * q) * s
      local q0 = max(0, q - tail)
      local qx, qy = (e.x1 + (e.x2 - e.x1) * q0) * s, (e.y1 + (e.y2 - e.y1) * q0) * s
      G.gradLine(qx, qy, hx, hy, max(2, (e.style == 'fire' and 7 or 3) * PX), e.color, 0, e.color, 1)
      color('#ffffff')
      lg.circle('fill', hx, hy, max(1, (e.style == 'fire' and 5 or 2.5) * PX))
    end
  elseif k == 'line' then
    -- 번개: 매 프레임 다시 꺾어 그려 지직거리게
    lg.setBlendMode('add')
    local pts = { e.x1 * s, e.y1 * s }
    local dx, dy = (e.x2 - e.x1) * s, (e.y2 - e.y1) * s
    local len = hypot(dx, dy)
    if len == 0 then len = 1 end
    local nx, ny = -dy / len, dx / len
    for i = 1, 6 do
      local k2, off = i / 7, (love.math.random() - 0.5) * min(18 * PX, len * 0.15)
      pts[#pts + 1] = e.x1 * s + dx * k2 + nx * off
      pts[#pts + 1] = e.y1 * s + dy * k2 + ny * off
    end
    pts[#pts + 1], pts[#pts + 2] = e.x2 * s, e.y2 * s
    lg.setLineJoin('bevel')
    color(e.color, (1 - p) * 0.35); lg.setLineWidth(max(2, 7 * PX)); lg.line(pts)
    color('#ffffff', 1 - p); lg.setLineWidth(max(1, 2.2 * PX)); lg.line(pts)
  elseif k == 'ring' then
    local er = 1 - (1 - clamp01(p)) ^ 3
    local r = e.r * s * (0.25 + 0.75 * er)
    local x, y = e.x * s, e.y * s
    lg.setBlendMode('add')
    local al = (e.style == 'dark' and 0x55 or (e.style == 'ice' or e.style == 'fire') and 0x50 or 0x30) / 255
    color(e.color, al * (1 - p)); G.radial(G.ringGlow, x, y, r)
    color(e.color, 1 - p)
    lg.setLineWidth(max(1, (e.style == 'dark' and 6 or e.style == 'roar' and 4 or 2.5) * PX))
    lg.circle('line', x, y, r)
    if e.style == 'blade' then
      lg.setLineWidth(max(1, 3 * PX)); color('#ffd6ec', 1 - p)
      for i = 0, 2 do
        local a0 = t.j * TAU + p * 9 + (i * TAU) / 3
        lg.arc('line', 'open', x, y, e.r * s * 0.8, a0, a0 + 0.9)
      end
    elseif e.style == 'shield' then
      lg.setLineWidth(max(1, 2 * PX)); color('#cfe3ff', 1 - p)
      local pts = {}
      for i = 0, 6 do
        local a0 = (i * TAU) / 6 + math.pi / 6
        pts[#pts + 1] = x + cos(a0) * r * 0.55
        pts[#pts + 1] = y + sin(a0) * r * 0.55
      end
      lg.line(pts)
    end
  elseif k == 'slash' then
    local len, q = s * 1.1, min(1, p * 3)
    local x0, y0 = e.x * s - len / 2, e.y * s - len / 2
    lg.setBlendMode('add')
    color(e.color, 1 - p); lg.setLineWidth(max(1, 9 * (1 - p) * PX)); lg.line(x0, y0, x0 + len * q, y0 + len * q)
    color('#ffffff', 1 - p); lg.setLineWidth(max(1, 3 * (1 - p) * PX)); lg.line(x0, y0, x0 + len * q, y0 + len * q)
  elseif k == 'pillar' then
    lg.setBlendMode('add')
    local w = s * 0.5 * (1 - p)
    G.gradRect(e.x * s - w, -s, w * 2, e.y * s + s, false, { { 0, e.color, 0 }, { 0.5, '#ffffff', 1 - p }, { 1, e.color, 0 } })
  elseif k == 'ghost' then
    local R = (e.r or 0.72) * 0.5 * s
    local gs = pixSize(R, 2.0, Spr.cell(e.id))
    lg.setBlendMode('add')
    lg.push()
    lg.translate(e.x * s, e.y * s + footOff(gs, R))
    lg.scale(1 + p * 0.7)
    color(e.color, (1 - p) * 0.8)
    Spr.draw(e.id, 0, 0, 0, gs, e.flip, 1, 1, true)
    lg.pop()
  elseif k == 'text' then
    local a = p < 0.75 and 1 or (1 - p) / 0.25
    txt(e.text, e.x * s, max(14 * PX, e.y * s - p * 16 * PX), 12, e.color, a)
  end
  lg.setBlendMode('alpha')
end

function P:num(n)
  local s, PX = self.s, self.px
  local p = n.t / n.life
  local pop = n.t < 0.12 and 1 + (1 - n.t / 0.12) * (n.crit and 0.9 or 0.4) or 1
  local base = n.heal and 12 or n.crit and 21 or 14
  local mag = 1 + min(1, max(0, math.log(n.v / 1000) / LOG10) * 0.4)
  local size = base * mag * pop * max(0.8, s / 110)
  local jitter = (n.crit and n.v >= 10000) and (love.math.random() - 0.5) * 3 or 0
  txt(fmt(n.v) .. (n.crit and '!' or ''), n.x * s + n.j * s + jitter, max(16 * PX, n.y * s - s * 0.42 - p * s * 0.35), size,
    n.heal and '#6daa2c' or n.color, 1 - p * p, { stroke = n.crit and '#442434' or '#140c1c' })
end

-- 공명 컷인: 두 증강체 아이콘이 가운데서 부딪쳐 공명 이름이 터진다
function P:cutIn(c)
  local x0, y0, cw, ch = self.x0, self.y0, self.w, self.h
  local t = c.t
  local p = t / 1.5
  local a = t < 0.15 and t / 0.15 or p > 0.8 and (1 - p) / 0.2 or 1
  local bandH, y = ch * 0.34, y0 + ch * 0.5
  G.gradRect(x0, y - bandH / 2, cw, bandH, true, { { 0, '#0b0614', 0 }, { 0.2, '#0b0614', 0.9 * a }, { 0.8, '#0b0614', 0.9 * a }, { 1, '#0b0614', 0 } })
  -- 빛줄기
  lg.setBlendMode('add')
  local sw = clamp01((t - 0.3) / 0.8) * cw * 1.6 - cw * 0.3
  G.gradRect(x0 + sw - cw * 0.25, y - bandH / 2, cw * 0.5, bandH, false, { { 0, '#ffe066', 0 }, { 0.5, '#ffe066', 0x3a / 255 * a }, { 1, '#ffe066', 0 } })
  lg.setBlendMode('alpha')
  local meet = clamp01(t / 0.35)
  local iconSize = max(32, round((bandH * 0.4) / 16) * 16)
  local ia, ib, ir = c.res.ids[1], c.res.ids[2], c.res.ids[3]
  lg.setColor(1, 1, 1, a)
  if meet < 1 then
    Spr.icon(ia, x0 + cw * (0.2 + 0.28 * meet), y - bandH * 0.12, iconSize)
    Spr.icon(ib, x0 + cw * (0.8 - 0.28 * meet), y - bandH * 0.12, iconSize)
  else
    local k2 = clamp01((t - 0.35) / 0.25)
    Spr.icon(ir, x0 + cw / 2, y - bandH * 0.12, round(iconSize * (1 + (1 - k2) * 0.6)))
    txt('공명 · ' .. c.res.name, x0 + cw / 2, y + bandH * 0.3, 24, '#dad45e', k2 * a, { stroke = '#442434' })
  end
end

return M
