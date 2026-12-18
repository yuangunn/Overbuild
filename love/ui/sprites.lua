-- 캐릭터 도트·아이콘: src/ui/sprites.ts와 같은 표.
-- 캐릭터: DawnLike 16x16 (DragonDePlatino, CC-BY 4.0) — 시트마다 0·1 두 장이 2프레임. 사람형·언데드·정령·악마는 오른쪽, 짐승류는 왼쪽을 본다.
-- East = Ninja Adventure(Pixel-Boy, CC0) 오른쪽 걷기 두 프레임을 DawnBringer 16색으로 바꾼 시트.
local lg = love.graphics

local M = {}

-- 템플릿 id → { 시트, 열, 행 } (나만의 영웅은 화면이 실행 중에 더한다)
M.SPR = {
  -- 아군
  shieldbearer = { 'Humanoid', 3, 4 }, apprentice = { 'Humanoid', 3, 10 }, ranger = { 'Humanoid', 1, 5 }, cutthroat = { 'Humanoid', 5, 2 },
  skeleton_w = { 'Undead', 4, 2 }, wolf = { 'Dog', 1, 4 }, frostwitch = { 'Undead', 2, 6 }, sniper = { 'Humanoid', 4, 5 },
  golem = { 'Elemental', 2, 1 }, necromancer = { 'Undead', 7, 2 }, bear = { 'Quadraped', 3, 1 }, stormcaller = { 'Humanoid', 2, 16 },
  bladedancer = { 'Humanoid', 4, 7 }, phoenix = { 'Avian', 3, 2 }, dragonknight = { 'Reptile', 3, 3 }, shadowlord = { 'Undead', 2, 5 },
  monk = { 'East', 0, 0 }, archer = { 'East', 1, 0 }, swordsman = { 'East', 2, 0 }, taoist = { 'East', 3, 0 }, jiangshimaster = { 'East', 4, 0 },
  monkeyking = { 'East', 5, 0 }, general = { 'East', 6, 0 }, jiangshi_s = { 'East', 7, 0 },
  -- 소환수
  skeleton = { 'Undead', 0, 2 }, spirit = { 'Undead', 1, 4 }, shade = { 'Undead', 1, 8 },
  -- 적
  slime = { 'Slime', 0, 3 }, goblin = { 'Humanoid', 4, 8 }, thrower = { 'Humanoid', 1, 2 }, orc = { 'Humanoid', 0, 7 }, bat = { 'Avian', 2, 11 },
  shaman = { 'Reptile', 0, 7 }, skelarcher = { 'Undead', 5, 2 }, demon = { 'Demon', 1, 1 }, spider = { 'Pest', 2, 2 }, troll = { 'Humanoid', 0, 0 },
  scorpion = { 'Pest', 4, 2 }, boss = { 'Demon', 6, 2 },
  dokkaebi = { 'East', 0, 1 }, clubber = { 'East', 1, 1 }, lantern = { 'East', 2, 1 }, wisp = { 'East', 3, 1 }, jiangshi = { 'East', 7, 0 },
  gumiho = { 'East', 4, 1 }, foxclone = { 'East', 4, 1 },
  -- 기믹 적·정예
  kingslime = { 'Slime', 2, 3 }, slimelet = { 'Slime', 1, 3 }, bomber = { 'Humanoid', 1, 8 }, treasure = { 'Humanoid', 0, 8 },
  priest = { 'Undead', 1, 7 }, wraith = { 'Undead', 1, 3 }, goblinking = { 'Humanoid', 3, 8 }, lich = { 'Undead', 6, 2 },
  -- 시작 사령관
  cmd_merchant = { 'Humanoid', 4, 9 }, cmd_seer = { 'Humanoid', 0, 16 }, cmd_smith = { 'Humanoid', 2, 12 }, cmd_lord = { 'Humanoid', 2, 15 },
  cmd_twin = { 'Humanoid', 1, 18 }, cmd_drill = { 'Humanoid', 6, 4 }, cmd_resonator = { 'Humanoid', 2, 18 }, cmd_recruiter = { 'Humanoid', 6, 0 },
  -- 작가 요청: 이 스프라이트를 게임 어딘가에 숨겨 둘 것
  platino = { 'Reptile', 3, 12 },
}
local SPR = M.SPR
local RIGHT = { Humanoid = true, Undead = true, Elemental = true, Demon = true, Slime = true, East = true, file = true }

local imgs, quads = {}, {}
local function img(path)
  local im = imgs[path]
  if not im then
    im = lg.newImage(path)
    im:setFilter('nearest', 'nearest')
    imgs[path] = im
  end
  return im
end
M.img = img
-- cell: 칸 크기 (DawnLike 16px, 생성 스프라이트는 32·48·64·80px)
local function quad(im, c, r, cell)
  cell = cell or 16
  local q = quads[im]
  if not q then q = {}; quads[im] = q end
  local k = (c * 1000 + r) * 100 + cell
  if not q[k] then q[k] = lg.newQuad(c * cell, r * cell, cell, cell, im:getDimensions()) end
  return q[k]
end
M.quad = quad
local DIR = { East = 'sprites/east/' }
local function sheet(name, fr) return img((DIR[name] or 'sprites/dawnlike/') .. name .. fr .. '.png') end
-- 스프라이트 한 칸의 픽셀 수 (SPR 항목의 네 번째 값, 없으면 16).
-- 낱장 그림은 { 'file', '경로_%d.png'(프레임 번호), 0, 칸 }
function M.cell(id) local m = SPR[id]; return m and m[4] or 16 end

-- 몸 키(px, 무기 제외): assets/units/meta.lua(install.py가 만든다). 그려지는 크기 size에 맞춰 늘린다. 없으면 그림 크기로 어림
local UNIT_META = love.filesystem.getInfo('assets/units/meta.lua') and love.filesystem.load('assets/units/meta.lua')() or {}
function M.bodyH(id, size)
  local m, c = UNIT_META[id], M.cell(id)
  if m and c > 16 then return m.h * size / c end
  return size * 0.85
end

-- 한 가지 색 실루엣 (피격 섬광·잔상·둔화): 색·알파는 setColor로
M.tint = lg.newShader [[ vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return vec4(c.rgb, Texel(t, uv).a * c.a); } ]]

function M.has(id) return SPR[id] ~= nil end
-- DawnLike 시트 한 칸(16px)을 (x, y) 왼쪽 위에 k배로 (나만의 영웅 외형 고르기)
function M.drawCell(name, c, r, x, y, k, fr)
  local im = sheet(name, fr or 0)
  lg.draw(im, quad(im, c, r, 16), math.floor(x), math.floor(y), 0, k, k)
end
-- 아군(0)은 오른쪽, 적(1)은 왼쪽을 보도록 뒤집을지
function M.flipFor(id, side)
  local m = SPR[id]
  local right = not m or RIGHT[m[1]] == true
  if side == 0 then return not right end
  return right
end

-- 발밑 가운데 (x, feet)에 한 변 size 픽셀로. sx·sy는 찌그러짐 배율, tint면 한 색 실루엣
-- lean: 발을 붙인 채 머리 쪽을 옆으로 미는 정도(키에 대한 비율, + = 오른쪽). 휘두르기·반동·쓰러짐 동작에 쓴다
-- step: 걸음(-1~1). 그림 아래쪽(다리)을 세로 가운데에서 갈라 두 쪽을 엉덩이 높이를 축으로 서로 반대로 민다
local HIP = 0.7 -- 칸 높이에서 다리가 시작하는 곳
local subQ = setmetatable({}, { __mode = 'k' })
local function sub(im, q, part)
  local t = subQ[q]
  if not t then
    local x, y, w, h = q:getViewport()
    local hy = math.floor(h * HIP)
    local iw, ih = im:getDimensions()
    t = { lg.newQuad(x, y, w, hy, iw, ih), lg.newQuad(x, y + hy, w / 2, h - hy, iw, ih), lg.newQuad(x + w / 2, y + hy, w / 2, h - hy, iw, ih), hy }
    subQ[q] = t
  end
  return t
end
function M.draw(id, fr, x, feet, size, flip, sx, sy, tint, lean, step)
  local m = SPR[id]
  if not m then return false end
  local cell = m[4] or 16
  local im, q
  if m[1] == 'file' then
    im = img(m[2]:format(fr))
    q = quad(im, 0, 0, cell)
  else
    im = sheet(m[1], fr)
    q = quad(im, m[2], m[3], cell)
  end
  local k = size / cell
  local kx, ky = (flip and -k or k) * (sx or 1), k * (sy or 1)
  local n = M.snap or 1 -- 캔버스 화소에 맞춘다
  x, feet = math.floor(x * n + 0.5) / n, math.floor(feet * n + 0.5) / n
  local shrink = k < 1
  if shrink then im:setFilter('linear', 'linear') end -- 줄여 그릴 때만 (nearest로 줄이면 줄·점이 빠진다)
  if tint then lg.setShader(M.tint) end
  if step and step ~= 0 then
    local t = sub(im, q)
    local hy = t[4]
    lg.push(); lg.translate(x, feet); if lean and lean ~= 0 then lg.shear(-lean, 0) end
    lg.draw(im, t[1], 0, 0, 0, kx, ky, cell / 2, cell)
    for i = 2, 3 do -- 두 다리: 엉덩이 높이로 옮겨 반대 방향으로 민다
      lg.push(); lg.translate(0, -(cell - hy) * ky); lg.shear((i == 2 and step or -step) * 0.45, 0)
      lg.draw(im, t[i], 0, 0, 0, kx, ky, i == 2 and cell / 2 or 0, 0)
      lg.pop()
    end
    lg.pop()
  elseif lean and lean ~= 0 then
    lg.push(); lg.translate(x, feet); lg.shear(-lean, 0)
    lg.draw(im, q, 0, 0, 0, kx, ky, cell / 2, cell)
    lg.pop()
  else
    lg.draw(im, q, x, feet, 0, kx, ky, cell / 2, cell)
  end
  if tint then lg.setShader() end
  if shrink then im:setFilter('nearest', 'nearest') end
  return true
end

-- 공격 동작 프레임: assets/atk/<id>.png = 칸(w×h)을 가로로 이은 시트, 유닛 그림과 같은 몸 키 비율(1:1), 발은 칸 가운데 아래.
-- assets/atk/meta.lua = { [id] = { hit = 맞히는 프레임 번호(0부터), w, h = 칸 크기(없으면 80×60) } } — 모으기가 그 앞, 돌아오기가 그 뒤
local ATK, AW, AH = {}, 80, 60
local ATK_META = love.filesystem.getInfo('assets/atk/meta.lua') and love.filesystem.load('assets/atk/meta.lua')() or {}
function M.atk(id)
  if ATK[id] == nil then
    local p = 'assets/atk/' .. id .. '.png'
    ATK[id] = false
    if love.filesystem.getInfo(p) then
      local im = lg.newImage(p)
      im:setFilter('nearest', 'nearest')
      local m = ATK_META[id] or {}
      local w, h, qs = m.w or AW, m.h or AH, {}
      for i = 0, im:getWidth() / w - 1 do qs[#qs + 1] = lg.newQuad(i * w, 0, w, h, im:getDimensions()) end
      ATK[id] = { im = im, qs = qs, w = w, h = h, hit = m.hit or math.floor(#qs / 2) }
    end
  end
  return ATK[id] or nil
end
-- p: 동작 진행 0~1, size: 그 유닛이 그려지는 크기(유닛 그림 칸과 같으면 1:1)
function M.drawAtk(id, p, x, feet, size, flip, sx, sy, tint, lean)
  local a = M.atk(id)
  local q = a.qs[math.min(#a.qs, 1 + math.floor(p * #a.qs))]
  local k = size / M.cell(id)
  if tint then lg.setShader(M.tint) end
  lg.push(); lg.translate(x, feet); if lean and lean ~= 0 then lg.shear(-lean, 0) end
  lg.draw(a.im, q, 0, 0, 0, (flip and -k or k) * (sx or 1), k * (sy or 1), a.w / 2, a.h)
  lg.pop()
  if tint then lg.setShader() end
end

-- 걷기 프레임: assets/walk/<id>.png = 공격 시트와 같은 4:3 칸 시트(몸 키 비율 1:1), 두 걸음(한 바퀴). 걸은 거리로 프레임을 고른다
local WALK = {}
function M.walk(id)
  if WALK[id] == nil then
    local p = 'assets/walk/' .. id .. '.png'
    WALK[id] = false
    if love.filesystem.getInfo(p) then
      local im = lg.newImage(p)
      im:setFilter('nearest', 'nearest')
      local h = im:getHeight()
      local w, qs = math.floor(h * 4 / 3 + 0.5), {} -- 칸은 4:3 (공격 시트와 같은 몸 키 비율)
      for i = 0, im:getWidth() / w - 1 do qs[#qs + 1] = lg.newQuad(i * w, 0, w, h, im:getDimensions()) end
      WALK[id] = { im = im, qs = qs, w = w, h = h }
    end
  end
  return WALK[id] or nil
end
-- ph: 걸음 위상 (1 = 한 바퀴)
function M.drawWalk(id, ph, x, feet, size, flip, sx, sy, tint)
  local w = M.walk(id)
  local q = w.qs[1 + math.floor((ph % 1) * #w.qs)]
  local k = size / M.cell(id)
  if tint then lg.setShader(M.tint) end
  lg.draw(w.im, q, x, feet, 0, (flip and -k or k) * (sx or 1), k * (sy or 1), w.w / 2, w.h)
  if tint then lg.setShader() end
end

-- ── 아이콘: DawnLike 아이템·GUI·장식 시트 (16px 칸). { 시트, 열, 행 }
local TRAIT_ICON = {
  guard = { 'Shield', 4, 0 }, arcane = { 'Tool', 1, 0 }, hunter = { 'Ammo', 0, 1 }, shadow = { 'ShortWep', 0, 0 }, undead = { 'Decor', 2, 17 }, beast = { 'Flesh', 1, 3 }, east = { 'Scroll', 4, 0 },
}
M.ICON = {
  -- 아이템
  sword = { 'LongWep', 0, 1 }, feather = { 'Tool', 4, 0 }, helm = { 'Hat', 1, 0 }, crystal = { 'Money', 1, 2 }, dice = { 'ShortWep', 4, 0 },
  fang = { 'Amulet', 3, 1 }, charm = { 'Amulet', 0, 0 }, rune = { 'Scroll', 3, 1 }, ring = { 'Ring', 2, 0 },
  -- 조합 아이템
  execblade = { 'MedWep', 4, 0 }, stormrune = { 'Wand', 0, 0 }, bastion = { 'Shield', 4, 0 }, infinity = { 'Ring', 6, 3 }, bloodthirst = { 'LongWep', 4, 1 },
  luckyring = { 'Ring', 2, 1 }, oath = { 'Amulet', 1, 2 }, arcburst = { 'Amulet', 7, 0 }, titan = { 'Armor', 2, 6 }, quickdraw = { 'LongWep', 0, 0 },
  twinblade = { 'MedWep', 5, 0 }, spellspear = { 'LongWep', 4, 4 }, lastblade = { 'LongWep', 2, 1 }, flameblade = { 'MedWep', 2, 0 }, awaken = { 'LongWep', 1, 1 },
  charger = { 'Armor', 5, 6 }, thunderdagger = { 'ShortWep', 7, 0 }, hunterfang = { 'ShortWep', 3, 0 }, brokenwing = { 'Amulet', 1, 1 }, arcarrow = { 'Ammo', 3, 2 },
  sagehelm = { 'Hat', 1, 2 }, stoneheart = { 'Armor', 7, 6 }, regen = { 'Armor', 3, 0 }, sunfire = { 'Armor', 0, 0 }, quakeshield = { 'Shield', 3, 0 },
  sagestone = { 'Money', 3, 2 }, salvation = { 'Potion', 6, 0 }, hymn = { 'Music', 1, 3 }, vampdice = { 'Ring', 2, 4 }, luckcharm = { 'Shield', 1, 0 }, emberdice = { 'Rock', 3, 0 },
  bloodrune = { 'Scroll', 2, 1 }, lifering = { 'Ring', 0, 2 }, bombcharm = { 'Amulet', 4, 0 }, guardring = { 'Ring', 1, 1 }, manarune = { 'Scroll', 3, 0 },
  bloodsword = { 'LongWep', 1, 6 }, crossbow = { 'Ammo', 5, 1 }, thornmail = { 'Armor', 6, 8 }, wellspring = { 'Potion', 5, 2 }, fatedice = { 'Money', 6, 1 },
  hungryfang = { 'Amulet', 3, 0 }, angelcharm = { 'Amulet', 0, 1 }, chainbomb = { 'Scroll', 4, 3 }, bondring = { 'Ring', 5, 3 },
  -- 보물 (판 안 고유 아이템, 찬란한 아이템은 원래 조합 아이템 그림을 쓴다)
  lantern = { 'Music', 1, 4 }, cloak = { 'Armor', 7, 7 }, gloves = { 'Glove', 3, 0 }, prism = { 'Money', 0, 2 }, cursed = { 'LongWep', 5, 1 }, angel = { 'Scroll', 2, 5 },
  scope = { 'Tool', 3, 0 }, bigpotion = { 'Potion', 4, 2 }, bloodvial = { 'Potion', 7, 4 }, spring = { 'Tool', 2, 2 }, crown = { 'Hat', 1, 3 }, trident = { 'LongWep', 6, 0 },
  gate_east = { 'Scroll', 4, 1 }, gourd = { 'Potion', 6, 3 }, seal = { 'Money', 5, 4 }, talisman = { 'Scroll', 2, 5 },
  -- 증강체
  echo = { 'Music', 0, 4 }, chain = { 'LongWep', 1, 5 }, soulpact = { 'Scroll', 0, 0 }, frenzy = { 'Potion', 1, 4 }, laststand = { 'Shield', 0, 0 },
  manasurge = { 'Potion', 7, 0 }, vamp = { 'Potion', 0, 0 }, giant = { 'Rock', 2, 1 }, executioner = { 'MedWep', 1, 1 }, corpse = { 'Potion', 2, 3 },
  lonehero = { 'LongWep', 3, 1 }, growth = { 'Food', 4, 0 }, midas = { 'Glove', 2, 0 }, multishot = { 'Ammo', 2, 2 }, overload = { 'Wand', 2, 0 },
  martyr = { 'Decor', 2, 8 }, duplicate = { 'Tool', 0, 0 }, armory = { 'Chest0', 1, 0 }, smite = { 'Wand', 1, 1 }, timewarp = { 'GUI', 10, 4 }, splitsoul = { 'Potion', 4, 3 },
  -- 공명
  res_infinite = { 'Ring', 3, 0 }, res_storm = { 'Potion', 3, 3 }, res_bomb = { 'Potion', 0, 4 }, res_bloodfrenzy = { 'Ring', 6, 4 }, res_titan = { 'Armor', 6, 0 },
  res_execution = { 'Decor', 6, 10 }, res_shotgun = { 'Ammo', 0, 0 }, res_legend = { 'Hat', 2, 3 }, res_march = { 'Decor', 0, 17 }, res_thunder = { 'GUI', 12, 4 },
  -- 영구 성장
  gold = { 'Money', 0, 0 }, augroll = { 'Tool', 2, 0 }, shop6 = { 'Chest0', 0, 0 }, life = { 'GUI', 0, 1 }, startaug = { 'Boot', 1, 0 },
  -- 화면 요소
  heart = { 'GUI', 0, 1 }, heart0 = { 'GUI', 4, 1 }, coin = { 'Money', 0, 0 }, shard = { 'Rock', 2, 0 }, codex = { 'Book', 1, 0 }, wave = { 'MedWep', 0, 0 },
  elite = { 'GUI', 11, 3 }, boss = { 'Hat', 2, 3 }, train = { 'Scroll', 4, 0 }, slot = { 'Key', 0, 0 },
}
for k, v in pairs(TRAIT_ICON) do M.ICON[k] = v; M.ICON['crest_' .. k] = v end

-- 세미도트 아이콘: assets/icons/<id>.png(32px)와 크기별 <id>@16·@20·@24·@48·@64.png(아이템은 다 있다). 문장 증강체는 특성 그림, 보스 표시는 bossmark
local ALIAS = { boss = 'bossmark', drillbook = 'train' }
local iconFile = {}
local function semiIcon(id, size)
  local key = id .. '@' .. size
  if iconFile[key] == nil then
    local base = ALIAS[id] or id:gsub('^crest_', '')
    local found = false
    -- 24px는 16px 그림을 1.5배(유닛과 같은 도트 크기)로
    local tries = { ('assets/icons/%s@%d.png'):format(base, size) }
    if size == 24 then tries[#tries + 1] = ('assets/icons/%s@16.png'):format(base) end
    tries[#tries + 1] = ('assets/icons/%s.png'):format(base) -- 목록에 nil을 끼우면 ipairs가 거기서 멈춘다
    for _, p in ipairs(tries) do
      if love.filesystem.getInfo(p) then found = p; break end
    end
    iconFile[key] = found
  end
  return iconFile[key] and img(iconFile[key]) or nil
end

-- (x, y) 가운데에 size 크기로. 찬란한 아이템(rad_)은 원래 조합 아이템 그림
function M.icon(id, x, y, size)
  if id:sub(1, 4) == 'rad_' then id = id:sub(5) end
  local im = semiIcon(id, size)
  if im then
    local k = size / im:getWidth()
    lg.draw(im, math.floor(x - size / 2), math.floor(y - size / 2), 0, k, k)
    return true
  end
  local m = M.ICON[id]
  if not m then return false end
  im = img('sprites/dawnlike/items/' .. m[1] .. '.png')
  lg.draw(im, quad(im, m[2], m[3]), x - size / 2, y - size / 2, 0, size / 16, size / 16)
  return true
end

-- 상점 카드 일러스트: assets/cards/<id>.png(58×55, 카드 안) · <id>@wide.png(192×96, 설명창 배너). 없으면 nil
local cardHas = {}
function M.card(id, wide)
  local p = 'assets/cards/' .. id .. (wide and '@wide' or '') .. '.png'
  if cardHas[p] == nil then cardHas[p] = love.filesystem.getInfo(p) ~= nil end
  return cardHas[p] and img(p) or nil
end

-- 세미도트 유닛: assets/units/<id>_0·1.png가 있으면 그 유닛은 이 그림 (칸 크기 = 그림 너비). 강시 소환수는 적 강시 그림
function M.useSemi()
  local dir = 'assets/units'
  if not love.filesystem.getInfo(dir) then return 0 end
  local n = 0
  for _, f in ipairs(love.filesystem.getDirectoryItems(dir)) do
    local id = f:match('^(.+)_0%.png$')
    if id then
      SPR[id] = { 'file', dir .. '/' .. id .. '_%d.png', 0, img(dir .. '/' .. f):getWidth() }
      n = n + 1
    end
  end
  if SPR.jiangshi and SPR.jiangshi[1] == 'file' and not (SPR.jiangshi_s and SPR.jiangshi_s[1] == 'file') then SPR.jiangshi_s = SPR.jiangshi end
  -- 확장 유닛·소환물은 그림이 나오기 전까지 ph(비슷한 기존 유닛)의 그림을 빌린다
  local Ud = require 'core.data.units'
  local list = {}
  for _, t in ipairs(Ud.UNITS) do list[#list + 1] = t end
  for _, t in ipairs(Ud.XSUMMONS or {}) do list[#list + 1] = t end
  for _, t in ipairs(list) do if t.ph and not SPR[t.id] and SPR[t.ph] then SPR[t.id] = SPR[t.ph] end end
  return n
end
M.useSemi()

-- 카드 뒷면 (전당 칭호마다 하나, core/hall.lua M.back): assets/ui/back_<순번>.png, 100×128
local backs = {}
function M.back(i)
  if backs[i] == nil then
    local p = 'assets/ui/back_' .. i .. '.png'
    backs[i] = love.filesystem.getInfo(p) and love.graphics.newImage(p) or false
    if backs[i] then backs[i]:setFilter('nearest', 'nearest') end
  end
  return backs[i] or nil
end

return M
