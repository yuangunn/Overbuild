-- 오버빌드 LÖVE판 (시험 이식): 무작위 편성·웨이브로 전투를 돌려 보는 화면.
-- 규칙은 core/ (TS판과 같은 결과가 나온다), 여기는 Fx 이벤트만 읽어 그린다.
-- love love                    → 전투 보기 (Space 다음 · R 다시 · 1/2/4 속도 · Esc)
-- love love --parity           → TS판 비교 (love/test/cases.lua 필요)
-- love love --shot 초 시드 파일 → 그 시점 화면을 저장 폴더에 찍고 끝낸다
local B = require 'core.battle'
local U = require 'core.data.units'
local T = require 'core.data.traits'
local EN = require 'core.data.enemies'
local R = require 'core.rng'
local lg = love.graphics
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local VW, VH, C, OX, OY = 640, 360, 64, 32, 52 -- 가상 화면, 칸 크기, 전장 왼쪽 위

local function hex(s, a)
  return tonumber(s:sub(2, 3), 16) / 255, tonumber(s:sub(4, 5), 16) / 255, tonumber(s:sub(6, 7), 16) / 255, a or 1
end
local function fmt(v)
  if v >= 1e6 then return ('%.1fM'):format(v / 1e6) end
  if v >= 1e4 then return floor(v / 1e3 + 0.5) .. 'k' end
  if v >= 1e3 then return ('%.1fk'):format(v / 1e3) end
  return tostring(floor(v + 0.5))
end
local function sx(x) return OX + x * C end
local function sy(y) return OY + y * C end

-- ── 도트 (src/ui/sprites.ts의 SPR 표와 같다)
local SPR = {
  shieldbearer = { 'Humanoid', 3, 4 }, apprentice = { 'Humanoid', 3, 10 }, ranger = { 'Humanoid', 1, 5 }, cutthroat = { 'Humanoid', 5, 2 },
  skeleton_w = { 'Undead', 4, 2 }, wolf = { 'Dog', 1, 4 }, frostwitch = { 'Undead', 2, 6 }, sniper = { 'Humanoid', 4, 5 },
  golem = { 'Elemental', 2, 1 }, necromancer = { 'Undead', 7, 2 }, bear = { 'Quadraped', 3, 1 }, stormcaller = { 'Humanoid', 2, 16 },
  bladedancer = { 'Humanoid', 4, 7 }, phoenix = { 'Avian', 3, 2 }, dragonknight = { 'Reptile', 3, 3 }, shadowlord = { 'Undead', 2, 5 },
  monk = { 'East', 0, 0 }, archer = { 'East', 1, 0 }, swordsman = { 'East', 2, 0 }, taoist = { 'East', 3, 0 }, jiangshimaster = { 'East', 4, 0 },
  monkeyking = { 'East', 5, 0 }, general = { 'East', 6, 0 }, jiangshi_s = { 'East', 7, 0 },
  skeleton = { 'Undead', 0, 2 }, spirit = { 'Undead', 1, 4 }, shade = { 'Undead', 1, 8 },
  slime = { 'Slime', 0, 3 }, goblin = { 'Humanoid', 4, 8 }, thrower = { 'Humanoid', 1, 2 }, orc = { 'Humanoid', 0, 7 }, bat = { 'Avian', 2, 11 },
  shaman = { 'Reptile', 0, 7 }, skelarcher = { 'Undead', 5, 2 }, demon = { 'Demon', 1, 1 }, spider = { 'Pest', 2, 2 }, troll = { 'Humanoid', 0, 0 },
  scorpion = { 'Pest', 4, 2 }, boss = { 'Demon', 6, 2 },
  dokkaebi = { 'East', 0, 1 }, clubber = { 'East', 1, 1 }, lantern = { 'East', 2, 1 }, wisp = { 'East', 3, 1 }, jiangshi = { 'East', 7, 0 },
  gumiho = { 'East', 4, 1 }, foxclone = { 'East', 4, 1 },
  kingslime = { 'Slime', 2, 3 }, slimelet = { 'Slime', 1, 3 }, bomber = { 'Humanoid', 1, 8 }, treasure = { 'Humanoid', 0, 8 },
  priest = { 'Undead', 1, 7 }, wraith = { 'Undead', 1, 3 }, goblinking = { 'Humanoid', 3, 8 }, lich = { 'Undead', 6, 2 },
}
-- 사람형·언데드·정령·악마·슬라임·동방은 오른쪽, 짐승류는 왼쪽을 본다
local RIGHT = { Humanoid = true, Undead = true, Elemental = true, Demon = true, Slime = true, East = true }
local imgs, quads = {}, {}
local function img(path)
  if not imgs[path] then
    imgs[path] = lg.newImage(path)
    imgs[path]:setFilter('nearest', 'nearest')
  end
  return imgs[path]
end
local function sheet(name, fr) return img((name == 'East' and 'sprites/east/' or 'sprites/dawnlike/') .. name .. fr .. '.png') end
local function quad(c, r, im)
  local k = c * 100 + r + im:getHeight() * 10000
  if not quads[k] then quads[k] = lg.newQuad(c * 16, r * 16, 16, 16, im:getDimensions()) end
  return quads[k]
end
-- 발밑 가운데 (x, feet) 기준. 아군은 오른쪽, 적은 왼쪽을 보게
local function drawSpr(id, fr, x, feet, sc, side)
  local m = SPR[id]
  if not m then return false end
  local im = sheet(m[1], fr)
  local flip = (side == 0) ~= (RIGHT[m[1]] == true)
  lg.draw(im, quad(m[2], m[3], im), floor(x), floor(feet), 0, flip and -sc or sc, sc, 8, 16)
  return true
end

local tint -- 한 색 실루엣 (피격 섬광·둔화)
local font, big
local canvas, floorCv = nil, {}

-- 구역 바닥: Floor.png 묶음의 [기본, 섞을 타일] (arena.ts FLOOR)
local FLOOR = { { { 8, 7 }, { 8, 10 } }, { { 1, 7 }, { 1, 10 } }, { { 8, 13 }, { 1 , 13 } }, { { 15, 10 }, { 15, 13 } } }
local function zoneFloor(z)
  if floorCv[z] then return floorCv[z] end
  local fl = img('sprites/dawnlike/Floor.png')
  local tw, th = VW / 32 + 1, VH / 32 + 1
  local cv = lg.newCanvas(tw * 16, th * 16)
  cv:setFilter('nearest', 'nearest')
  lg.setCanvas(cv)
  local seed = 7 + z * 13
  local a, b = FLOOR[z + 1][1], FLOOR[z + 1][2]
  for y = 0, th - 1 do
    for x = 0, tw - 1 do
      seed = (seed * 16807) % 2147483647
      local t = seed / 2147483647 < 0.18 and b or a
      lg.draw(fl, lg.newQuad(t[1] * 16, t[2] * 16, 16, 16, fl:getDimensions()), x * 16, y * 16)
    end
  end
  lg.setColor(20 / 255, 12 / 255, 28 / 255, 0.38)
  lg.rectangle('fill', 0, 0, tw * 16, th * 16)
  lg.setColor(1, 1, 1)
  lg.setCanvas()
  floorCv[z] = cv
  return cv
end

-- ── 전투 하나
local S -- { b, wave, r, seed, syn, zone, anims, nums, rings, shots, lines, texts, banners, corpses, shake }

local function newBattle(seed)
  local g = R.mkRng(seed)
  local r = 1 + floor(R.rand(g) * 15)
  local wave = EN.makeWave(r, g, EN.pickElites(g))
  local n = min(8, 3 + floor(r / 3) + floor(R.rand(g) * 2))
  local team = {}
  for i = 1, n do
    local st = 1
    if R.rand(g) < r / 18 then st = 2 end
    if R.rand(g) < r / 70 then st = 3 end
    team[i] = { tpl = R.pick(g, U.UNITS), star = st }
  end
  -- 근접은 앞줄(col 2)부터, 원거리는 뒷줄
  B.sort(team, function(a, b) return a.tpl.range - b.tpl.range end)
  local cells = {}
  for col = 2, 0, -1 do for _, row in ipairs(R.shuffle(g, { 0, 1, 2, 3 })) do cells[#cells + 1] = col * 4 + row end end
  -- 시너지: 같은 유닛은 특성마다 한 번만 센다 (run.ts synergies)
  local seen, cnt = {}, {}
  for _, u in ipairs(team) do
    if not seen[u.tpl.id] then
      seen[u.tpl.id] = true
      for _, t in ipairs(u.tpl.traits) do cnt[t] = (cnt[t] or 0) + 1 end
    end
  end
  local mods, syn = {}, {}
  for _, id in ipairs(T.TRAIT_IDS) do
    local c, def = cnt[id] or 0, T.TRAITS[id]
    local tier = (c >= def.tiers[1] and 1 or 0) + (c >= def.tiers[2] and 1 or 0)
    if c > 0 then syn[#syn + 1] = { def = def, count = c, tier = tier } end
    if tier > 0 then mods[#mods + 1] = def.mod(tier, 1) end
  end
  table.sort(syn, function(a, b) return a.tier > b.tier or a.tier == b.tier and a.count > b.count end)
  local b = B.new({ [0] = mods, [1] = {} }, floor(R.rand(g) * 2 ^ 31))
  for i, u in ipairs(team) do local x, y = B.cellXY(cells[i], 0); b:add(u.tpl, u.star, 0, x, y) end
  for _, sp in ipairs(wave.spawns) do
    local x, y = B.cellXY(sp.cell, 1)
    local f = b:add(EN.ENEMIES[sp.tpl], sp.star or 1, 1, x, y, sp.mult)
    if sp.aff then EN.applyAffix(f, sp.aff) end
    if sp.armor then f.armor = f.armor + sp.armor end
  end
  b.keepFx = true
  b:start()
  S = {
    b = b, wave = wave, r = r, seed = seed, syn = syn, zone = wave.kind == 'boss' and 3 or r < 5 and 0 or r < 10 and 1 or 2,
    anims = {}, nums = {}, rings = {}, shots = {}, lines = {}, texts = {}, banners = {}, corpses = {}, shake = 0, acc = 0, clock = 0,
  }
end

local function anim(uid)
  local a = S.anims[uid]
  if not a then a = { lt = 0, lx = 0, ly = 0, hitT = 9, castT = 9, spawnT = 9, hpLag = 1 }; S.anims[uid] = a end
  return a
end
local function push(list, e, cap) if #list < (cap or 150) then list[#list + 1] = e end end

local NUMC = { atk = '#deeed6', skill = '#c9b6ff', proc = '#dad45e' }
local function readFx()
  local b = S.b
  for _, e in ipairs(b.fx) do
    local k = e.k
    if k == 'hit' then
      anim(e.uid).hitT = 0
      if e.v >= 1 then push(S.nums, { x = e.x + (love.math.random() - 0.5) * 0.4, y = e.y - 0.55 + (love.math.random() - 0.5) * 0.3, v = e.v, crit = e.crit, color = e.side == 0 and '#ff8a80' or e.crit and '#ffd166' or NUMC[e.kind], t = 0 }) end
    elseif k == 'heal' then push(S.nums, { x = e.x, y = e.y - 0.6, v = e.v, heal = true, color = '#6daa2c', t = 0 })
    elseif k == 'shot' then push(S.shots, { x1 = e.x1, y1 = e.y1, x2 = e.x2, y2 = e.y2, color = e.color, big = e.style ~= nil, t = 0 })
    elseif k == 'line' then push(S.lines, { x1 = e.x1, y1 = e.y1, x2 = e.x2, y2 = e.y2, color = e.color, t = 0 })
    elseif k == 'ring' then push(S.rings, { x = e.x, y = e.y, r = e.r, color = e.color, t = 0 })
    elseif k == 'text' then push(S.texts, { x = e.x, y = e.y, text = e.text, color = e.color, t = 0 })
    elseif k == 'banner' then S.banners = { { text = e.text, color = e.color, t = 0 } }
    elseif k == 'shake' then S.shake = max(S.shake, e.v)
    elseif k == 'atk' then
      local a, f = anim(e.uid), nil
      for _, x in ipairs(b.fighters) do if x.uid == e.uid then f = x end end
      if f and not e.ranged then
        local dx, dy = e.tx - f.x, e.ty - f.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 0 then a.lt, a.lx, a.ly = 0.2, dx / d, dy / d end
      end
    elseif k == 'cast' then anim(e.uid).castT = 0
    elseif k == 'spawn' then anim(e.uid).spawnT = 0
    elseif k == 'death' then push(S.corpses, { id = e.tpl, x = e.x, y = e.y, side = e.side, size = e.size, t = 0 })
    elseif k == 'tele' then push(S.rings, { x = e.x1, y = e.y1, r = 0.4, color = '#c9b6ff', t = 0 })
    end
  end
  b.fx = {}
end

local function age(list, dt, life)
  local out = {}
  for _, e in ipairs(list) do e.t = e.t + dt; if e.t < (e.life or life) then out[#out + 1] = e end end
  return out
end

local speed, shot = 1, nil
local function update(dt)
  S.clock = S.clock + dt
  local b = S.b
  S.acc = S.acc + dt * speed
  local n = 0
  while S.acc >= B.STEP and not b.done and n < 40 do
    b:step(B.STEP)
    readFx()
    S.acc = S.acc - B.STEP
    n = n + 1
  end
  for _, a in pairs(S.anims) do
    a.lt = max(0, a.lt - dt); a.hitT = a.hitT + dt; a.castT = a.castT + dt; a.spawnT = a.spawnT + dt
  end
  S.nums = age(S.nums, dt, 0.8)
  S.shots = age(S.shots, dt, 0.18)
  S.lines = age(S.lines, dt, 0.25)
  S.rings = age(S.rings, dt, 0.4)
  S.texts = age(S.texts, dt, 1.0)
  S.banners = age(S.banners, dt, 1.6)
  S.corpses = age(S.corpses, dt, 0.55)
  S.shake = max(0, S.shake - dt * 30)
end

-- ── 그리기
local function teamColor(f)
  if f.boss then return '#ffcc4d' end
  if f.side == 1 then return '#ff5d6c' end
  if f.summoned then return '#7fffd4' end
  return ({ '#4fd1ff', '#dfe7f2', '#ffcc4d' })[f.star]
end

local function text(s, x, y, color, fnt, align, w)
  fnt = fnt or font
  lg.setFont(fnt)
  local r, g, bb = hex(color or '#deeed6')
  w = w or 400
  local ox = align == 'center' and -w / 2 or align == 'right' and -w or 0
  lg.setColor(20 / 255, 12 / 255, 28 / 255)
  for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 }, { 1, 1 } }) do lg.printf(s, floor(x + ox + d[1]), floor(y + d[2]), w, align or 'left') end
  lg.setColor(r, g, bb)
  lg.printf(s, floor(x + ox), floor(y), w, align or 'left')
  lg.setColor(1, 1, 1)
end

local function drawUnit(f)
  local a = anim(f.uid)
  local sc = max(2, floor(f.size * (f.summoned and 0.8 or 1) * 4 + 0.5))
  local size = 16 * sc
  local X, feet = sx(f.x), sy(f.y) + size * 0.5
  if a.lt > 0 then
    local p = 1 - a.lt / 0.2
    local kk = p < 0.35 and p / 0.35 or 1 - (p - 0.35) / 0.65
    X = X + a.lx * kk * size * 0.3; feet = feet + a.ly * kk * size * 0.3
  end
  -- 그림자 + 발밑 받침 (팀·별 색)
  lg.setColor(0, 0, 0, 0.6)
  lg.ellipse('fill', sx(f.x), sy(f.y) + size * 0.5, size * 0.4, size * 0.13)
  if not f.summoned then
    local r, g, bb = hex(teamColor(f))
    lg.setColor(r, g, bb, 0.18)
    lg.ellipse('fill', sx(f.x), sy(f.y) + size * 0.5, size * 0.37, size * 0.12)
    lg.setColor(r, g, bb, 0.9)
    lg.setLineWidth(f.star >= 2 and f.side == 0 and 2 or 1)
    lg.ellipse('line', sx(f.x), sy(f.y) + size * 0.5, size * 0.37, size * 0.12)
  end
  if f.glow ~= '' or f.tpl.flee then
    local r, g, bb = hex(f.glow ~= '' and f.glow or '#dad45e')
    lg.setColor(r, g, bb, 0.22 + 0.08 * math.sin(S.clock * 6 + f.uid))
    lg.circle('fill', X, feet - size * 0.45, size * 0.55)
  end
  local fr = floor(S.clock * 2.2 + f.uid * 0.37) % 2
  local ssc = sc
  if a.spawnT < 0.3 then ssc = max(1, floor(sc * a.spawnT / 0.3 + 0.5)) end
  lg.setColor(1, 1, 1, f.invulnT > 0 and 0.5 or 1)
  if not drawSpr(f.tpl.id, fr, X, feet, ssc, f.side) then
    lg.setColor(hex(teamColor(f)))
    lg.rectangle('fill', X - size * 0.3, feet - size * 0.8, size * 0.6, size * 0.8)
  end
  lg.setShader(tint)
  if a.hitT < 0.09 then lg.setColor(1, 1, 1, (1 - a.hitT / 0.09) * (f.boss and 0.4 or 0.8)); drawSpr(f.tpl.id, fr, X, feet, ssc, f.side) end
  if a.castT < 0.3 then lg.setColor(0.79, 0.71, 1, (1 - a.castT / 0.3) * 0.6); drawSpr(f.tpl.id, fr, X, feet, ssc, f.side) end
  if f.slowT > 0 then lg.setColor(0.56, 0.89, 1, 0.4); drawSpr(f.tpl.id, fr, X, feet, ssc, f.side) end
  lg.setShader()
  lg.setColor(1, 1, 1)
  local top = feet - size * 0.95
  if f.stunT > 0 then
    for i = 0, 2 do
      local ang = S.clock * 5 + i * math.pi * 2 / 3
      text('★', X + math.cos(ang) * size * 0.3 - 4, top - 10 + math.sin(ang) * 3, '#dad45e')
    end
  end
  if f.boss or (f.summoned and f.hp >= f.maxHp) then return end
  -- 체력·보호막·마나
  local bw = floor(size * (f.summoned and 0.6 or 0.8)); local bh = 3
  local bx, by = floor(X - bw / 2), floor(top - bh - 3)
  local tot = max(f.maxHp, f.hp + f.shield)
  local ratio = f.hp / f.maxHp
  a.hpLag = a.hpLag > ratio and max(ratio, a.hpLag - 0.6 * (1 / 60)) or ratio
  lg.setColor(hex('#140c1c')); lg.rectangle('fill', bx - 1, by - 1, bw + 2, bh + 2 + (f.maxMana > 0 and 3 or 0))
  lg.setColor(hex('#442434')); lg.rectangle('fill', bx, by, bw, bh)
  lg.setColor(hex('#deeed6')); lg.rectangle('fill', bx, by, floor(bw * a.hpLag * f.maxHp / tot + 0.5), bh)
  lg.setColor(hex(f.side == 1 and '#d04648' or f.summoned and '#6dc2ca' or '#6daa2c'))
  lg.rectangle('fill', bx, by, floor(bw * f.hp / tot + 0.5), bh)
  if f.shield > 0 then lg.setColor(hex('#8595a1')); lg.rectangle('fill', bx + floor(bw * f.hp / tot + 0.5), by, floor(bw * f.shield / tot + 0.5), bh) end
  if f.maxMana > 0 then
    lg.setColor(hex(f.mana >= f.maxMana * 0.95 and '#6dc2ca' or '#597dce'))
    lg.rectangle('fill', bx, by + bh + 1, floor(bw * min(1, f.mana / f.maxMana) + 0.5), 1)
  end
  if f.side == 0 and not f.summoned then
    text(('★'):rep(f.star), bx - 2, by - 6, ({ '#d27d2c', '#deeed6', '#dad45e' })[f.star], font, 'right', 60)
  end
  lg.setColor(1, 1, 1)
end

local function drawWorld()
  local b = S.b
  -- 바닥 (전장 밖까지 깔고 진영 칸 표시)
  lg.draw(zoneFloor(S.zone), 0, 0, 0, 2, 2)
  for side = 0, 1 do
    lg.setColor(hex(side == 1 and '#d04648' or '#597dce', 0.55))
    for c = 0, 2 do for row = 0, 3 do
      local x, y = B.cellXY(c * 4 + row, side)
      lg.rectangle('line', floor(sx(x)) - 27.5, floor(sy(y)) - 27.5, 55, 55)
    end end
  end
  lg.setColor(1, 1, 1)
  for _, c in ipairs(S.corpses) do
    local p = c.t / 0.55
    lg.setColor(1, 1, 1, 1 - p)
    drawSpr(c.id, 0, sx(c.x), sy(c.y) + 24 - p * 8, max(2, floor(c.size * 4 + 0.5)), c.side)
  end
  local fs = {}
  for _, f in ipairs(b.fighters) do if f.alive then fs[#fs + 1] = f end end
  table.sort(fs, function(p, q) return p.y < q.y or p.y == q.y and p.uid < q.uid end)
  for _, f in ipairs(fs) do drawUnit(f) end
  -- 효과: 고리 · 궤적 · 선
  lg.setLineWidth(2)
  for _, e in ipairs(S.rings) do
    local p = e.t / 0.4
    lg.setColor(hex(e.color, 0.9 * (1 - p)))
    lg.circle('line', sx(e.x), sy(e.y), e.r * C * (0.4 + 0.6 * p))
    lg.setColor(hex(e.color, 0.18 * (1 - p)))
    lg.circle('fill', sx(e.x), sy(e.y), e.r * C * (0.4 + 0.6 * p))
  end
  for _, e in ipairs(S.shots) do
    local p = min(1, e.t / 0.12)
    local x, y = e.x1 + (e.x2 - e.x1) * p, e.y1 + (e.y2 - e.y1) * p
    local tx, ty = e.x1 + (e.x2 - e.x1) * max(0, p - 0.25), e.y1 + (e.y2 - e.y1) * max(0, p - 0.25)
    lg.setColor(hex(e.color))
    lg.setLineWidth(e.big and 3 or 2)
    lg.line(sx(tx), sy(ty) - 20, sx(x), sy(y) - 20)
  end
  for _, e in ipairs(S.lines) do
    lg.setColor(hex(e.color, 1 - e.t / 0.25))
    lg.setLineWidth(2)
    lg.line(sx(e.x1), sy(e.y1) - 20, sx(e.x2), sy(e.y2) - 20)
  end
  lg.setLineWidth(1)
  -- 숫자 · 글자
  for _, e in ipairs(S.nums) do
    local p = e.t / 0.8
    local s = (e.heal and '+' or '') .. fmt(e.v)
    text(s, sx(e.x), sy(e.y) - p * 18 - 10, e.color, e.crit and big or font, 'center', 120)
  end
  for _, e in ipairs(S.texts) do text(e.text, sx(e.x), sy(e.y) - 24 - e.t * 12, e.color, font, 'center', 200) end
  lg.setColor(1, 1, 1)
end

local function drawHud()
  local b = S.b
  lg.setColor(hex('#140c1c', 0.85)); lg.rectangle('fill', 0, 0, VW, 40)
  text(('R%d · %s'):format(S.r, S.wave.label), 10, 6, S.wave.kind == 'normal' and '#deeed6' or '#ffcc4d', big)
  text(('%.1f초  ×%d  시드 %d'):format(b.t, speed, S.seed), VW - 10, 10, '#8595a1', font, 'right', 300)
  if S.wave.hint then text(S.wave.hint, 10, 26, '#8595a1', font, 'left', 620) end
  lg.setColor(hex('#140c1c', 0.85)); lg.rectangle('fill', 0, VH - 26, VW, 26)
  local x = 10
  for _, s in ipairs(S.syn) do
    local label = ('%s %d'):format(s.def.name, s.count)
    text(label, x, VH - 20, s.tier > 0 and s.def.color or '#5a5a6a')
    x = x + font:getWidth(label) + 12
  end
  text('Space 다음 · R 다시 · 1 2 4 속도', VW - 10, VH - 20, '#5a5a6a', font, 'right', 300)
  for _, e in ipairs(S.banners) do
    local p = e.t / 1.6
    local a = p < 0.1 and p / 0.1 or p > 0.8 and (1 - p) / 0.2 or 1
    lg.setColor(hex('#140c1c', 0.7 * a)); lg.rectangle('fill', 0, VH / 2 - 22, VW, 44)
    text(e.text, VW / 2, VH / 2 - 12, e.color, big, 'center', VW)
  end
  if b.done then
    lg.setColor(hex('#140c1c', 0.6)); lg.rectangle('fill', 0, VH / 2 - 30, VW, 60)
    text(b.win and '승리' or '패배', VW / 2, VH / 2 - 22, b.win and '#6daa2c' or '#d04648', big, 'center', VW)
    text('Space 다음 전투', VW / 2, VH / 2 + 4, '#deeed6', font, 'center', VW)
  end
end

-- ── LÖVE 콜백
function love.load(args)
  for i, a in ipairs(args) do
    if a == '--parity' then
      arg = { [1] = args[i + 1] or 'love/test/cases.lua' }
      require 'test.parity'
      love.event.quit(0)
      return
    elseif a == '--shot' then
      shot = { t = tonumber(args[i + 1]) or 5, seed = tonumber(args[i + 2]) or 1, file = args[i + 3] or 'shot.png', n = 0 }
    end
  end
  lg.setDefaultFilter('nearest', 'nearest')
  font = lg.newFont('fonts/Galmuri11.ttf', 12, 'mono')
  big = lg.newFont('fonts/Galmuri11-Bold.ttf', 12, 'mono')
  font:setFilter('nearest', 'nearest'); big:setFilter('nearest', 'nearest')
  tint = lg.newShader [[ vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return vec4(c.rgb, Texel(t, uv).a * c.a); } ]]
  canvas = lg.newCanvas(VW, VH)
  canvas:setFilter('nearest', 'nearest')
  newBattle(shot and shot.seed or os.time())
end

function love.update(dt)
  if not S then return end
  if shot then
    -- 찍기: 실제 시간과 상관없이 정해진 시점까지 고정 스텝으로
    -- 창이 뜬 직후 몇 프레임은 검게 찍혀서 15프레임째에 찍는다
    shot.n = shot.n + 1
    if shot.n == 1 then
      while S.b.t < shot.t and not S.b.done do update(B.STEP) end
    elseif shot.n < 15 then update(1 / 120)
    elseif shot.n == 15 then lg.captureScreenshot(shot.file)
    elseif shot.n > 18 then print(love.filesystem.getSaveDirectory() .. '/' .. shot.file); love.event.quit(0) end
    return
  end
  update(min(dt, 0.1))
end

function love.draw()
  if not S then return end
  lg.setCanvas(canvas)
  lg.clear(hex('#140c1c'))
  lg.push()
  if S.shake > 0 then lg.translate(floor((love.math.random() - 0.5) * S.shake), floor((love.math.random() - 0.5) * S.shake)) end
  drawWorld()
  lg.pop()
  drawHud()
  lg.setCanvas()
  local w, h = lg.getDimensions()
  local s = max(1, min(floor(w / VW), floor(h / VH)))
  lg.clear(0, 0, 0)
  lg.setColor(1, 1, 1)
  lg.draw(canvas, floor((w - VW * s) / 2), floor((h - VH * s) / 2), 0, s, s)
end

function love.keypressed(k)
  if k == 'escape' then love.event.quit()
  elseif k == 'space' then newBattle(os.time() + floor(love.math.random() * 1e6))
  elseif k == 'r' then newBattle(S.seed)
  elseif k == '1' or k == '2' or k == '4' then speed = tonumber(k) end
end
