-- 모션 보기: 전투를 돌리지 않고 동작만 되풀이한다 (근접 휘두르기·원거리 반동·걸음·시전·맞음·쓰러짐).
-- love love --motion [rec] — rec면 3.2초를 1/30초마다 찍어 저장 폴더에 motion_1.png …으로 남기고 끝낸다
local R = require 'core.run'
local Demo = require 'test.demo'
local G = require 'ui.gfx'

local M = {}
M.__index = M

function M.new(Arena, field, rec, walk)
  if walk then return M.walkView(Arena, field, rec) end
  local s = Demo.build(1, 8, { team = { 'swordsman', 'archer', 'bear', 'bladedancer', 'stormcaller' } })
  local b = R.buildBattle(s)
  local own, foe = {}, {}
  for _, f in ipairs(b.fighters) do
    if f.side == 0 and not f.summoned then own[f.tpl.id] = f elseif f.side == 1 then foe[#foe + 1] = f end
    f.alive, f.stunT = false, 0 -- 증강체로 걸린 시작 기절 별은 이 화면에서 뺀다
  end
  local self = setmetatable({ b = b, t = 0, rec = rec, n = 0, field = field }, M)
  self.ar = Arena.new(b, { zone = 0, x = field.x, y = field.y, w = field.w, h = field.h, s = field.s, sfx = function() end })
  local function put(f, x, y) if f then f.alive, f.x, f.y = true, x, y end; return f end
  self.sw, self.en1 = put(own.swordsman, 1.6, 0.6), put(foe[1], 2.6, 0.6)
  self.rg, self.en2 = put(own.archer, 1.6, 1.65), put(foe[2], 5.2, 1.65)
  self.br, self.en3 = put(own.bear, 1.6, 2.7), put(foe[3], 2.6, 2.7)
  -- 공격하는 셋은 표적과 다음 공격까지 남은 시간(cd)을 실제 전투처럼 둔다 (미리 모으기를 보려고)
  self.sw.target, self.rg.target, self.br.target = self.en1, self.en2, self.en3
  self.cs = put(own.stormcaller, 8.4, 1.65)
  self.wk = put(own.bladedancer, 1.4, 3.7)
  self.d1, self.d2 = put(foe[4] or foe[1], 6.4, 3.7), put(foe[5] or foe[2], 8.4, 3.7)
  self.lanes = { { 0.6, '근접(검객)' }, { 1.65, '원거리(명궁) · 시전' }, { 2.7, '근접(곰)' }, { 3.7, '걸음 · 쓰러짐' } }
  return self
end

-- 걷기만 보기: 네 줄 모두 걸어서 오간다 (걷기 프레임이 있는 유닛은 그 프레임, 없으면 코드 걸음)
function M.walkView(Arena, field, rec)
  local ids = { 'swordsman', 'bear', 'apprentice', 'bladedancer' }
  local s = Demo.build(1, 8, { team = { 'swordsman', 'bear', 'apprentice', 'bladedancer', 'archer' } })
  local b = R.buildBattle(s)
  local own = {}
  for _, f in ipairs(b.fighters) do
    if f.side == 0 and not f.summoned then own[f.tpl.id] = f end
    f.alive, f.stunT = false, 0
  end
  local self = setmetatable({ b = b, t = 0, rec = rec, n = 0, field = field, walkers = {} }, M)
  self.ar = Arena.new(b, { zone = 0, x = field.x, y = field.y, w = field.w, h = field.h, s = field.s, sfx = function() end })
  self.lanes = {}
  for i, id in ipairs(ids) do
    local f = own[id]
    local y = ({ 0.6, 1.65, 2.7, 3.7 })[i]
    f.alive, f.x, f.y = true, 1.2, y
    self.walkers[i] = f
    self.lanes[i] = { y, f.tpl.name }
  end
  return self
end

local function every(t, dt, period, off) local a = (t - dt - (off or 0)) % period; local c = (t - (off or 0)) % period; return c < a end

function M:fx(e) self.b.fx = { e }; self.ar:ingest(); self.b.fx = {} end
function M:hitBy(f, src)
  local a = self.ar:anim(f.uid)
  a.hitT, a.kx, a.ky, a.kt = 0, (f.x > src.x) and 1 or -1, 0, 0.12
end
function M:die(f, from)
  self:hitBy(f, from)
  self:fx({ k = 'death', uid = f.uid, tpl = f.tpl.id, x = f.x, y = f.y, size = f.size, side = f.side, summoned = false })
  f.alive = false
end

function M:update(dt)
  self.t = self.t + dt
  local t = self.t
  if self.walkers then
    -- 1.4~8.6칸을 실제 이동 속도(1.8칸/초)로 오간다
    local ph = (t % 9) / 9
    local k = ph < 0.45 and ph / 0.45 or ph < 0.5 and 1 or ph < 0.95 and 1 - (ph - 0.5) / 0.45 or 0
    for _, f in ipairs(self.walkers) do f.x = 1.2 + 7.2 * k end
    self.ar.clock = self.ar.clock + dt
    self.ar:age(dt, dt)
    self.ar.banners = {}
    return
  end
  -- 근접 0.9초·원거리 0.8초·곰 1.1초마다 공격, 맞은 쪽은 그 순간 밀린다
  for _, j in ipairs({ { self.sw, self.en1, 0.9, 0.5, false }, { self.rg, self.en2, 0.8, 0.3, true }, { self.br, self.en3, 1.1, 0.4, false } }) do
    local f, e, per, off, ranged = j[1], j[2], j[3], j[4], j[5]
    f.cd = per - ((t - off) % per)
    if every(t, dt, per, off) then
      self:fx({ k = 'atk', uid = f.uid, tx = e.x, ty = e.y, ranged = ranged })
      self:hitBy(e, f)
    end
  end
  -- 걸음: 1.4~4.4칸을 오간다 (끝에서 잠깐 선다)
  local ph = (t % 4) / 4
  local k = ph < 0.4 and ph / 0.4 or ph < 0.5 and 1 or ph < 0.9 and 1 - (ph - 0.5) / 0.4 or 0
  self.wk.x = 1.2 + 3.2 * (k * k * (3 - 2 * k))
  -- 시전: 1.3초마다
  if every(t, dt, 1.3) then self:fx({ k = 'cast', uid = self.cs.uid }) end
  -- 쓰러짐: 1.8초마다 둘이 번갈아 쓰러졌다가 다시 선다
  for i, f in ipairs({ self.d1, self.d2 }) do
    if every(t, dt, 1.8, (i - 1) * 0.9) then self:die(f, { x = f.x + (i == 1 and 1 or -1) }) end
    if every(t, dt, 1.8, (i - 1) * 0.9 + 1.1) then f.alive = true; self.ar:anim(f.uid).spawnT = 0 end
  end
  self.ar.clock = self.ar.clock + dt
  self.ar:age(dt, dt)
  self.ar.banners = {} -- 전투 개시·연속 처치 띠는 이 화면에서 빼고 본다
end

function M:draw()
  self.ar:draw()
  for _, l in ipairs(self.lanes) do
    G.txt(l[2], 6, self.field.y + l[1] * self.field.s - 26, 12, '#deeed6', 1, { align = 'left', valign = 'top' })
  end
  G.txt('모션 보기 (전투를 돌리지 않고 동작만)', 320, 14, 12, '#dad45e', 1)
end

-- rec: 15프레임 기다린 뒤 1/60초씩 움직이며 둘째 프레임마다 찍는다
function M:afterDraw()
  if not self.rec then return end
  self.n = self.n + 1
  if self.n > 15 and self.n % 2 == 0 then
    local k = (self.n - 14) / 2
    love.graphics.captureScreenshot(('motion_%d.png'):format(k))
    if k >= (self.walkers and 125 or 96) then love.event.quit(0) end
  end
end

return M
