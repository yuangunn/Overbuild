-- 상점: 뽑기 · 교환소 · 해금. 진행 데이터는 ui/profile.lua 하나를 쓰고, 바뀔 때마다 저장한다.
-- 뽑기 확률·천장(core/data/gacha.lua)은 확률표에 그대로 보인다.
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local UI = require 'ui.ui'
local Spr = require 'ui.sprites'
local Sound = require 'ui.sound'
local Profile = require 'ui.profile'
local Meta = require 'core.meta'
local GA = require 'core.data.gacha'
local U = require 'core.data.units'

local S = {}
local VW, VH = 960, 540
local MW, MH = 640, 360 -- 확률표 창은 640×360으로 짜서 1.5배로 화면 전체에 깐다
local MX, MY, MS = 0, 0, 1.5
local TXT, DIM, GOLD, GOOD, SKY = '#deeed6', '#8595a1', '#dad45e', '#6daa2c', '#6dc2ca'
local floor, min, max = math.floor, math.min, math.max
local tab, back, press, result, rates, clock = 'gacha', nil, nil, nil, false, 0
local exTier = 1 -- 교환소에서 보는 등급

local function txt(s, x, y, col, o) return G.txt(s, x, y, 12, col or TXT, 1, o) end
local function ltxt(s, x, y, col, bold) return G.txt(s, x, y, 12, col or TXT, 1, { align = 'left', bold = bold ~= false }) end
local function rnd() return love.math.random() end

-- back: 닫으면 돌아갈 화면 (타이틀 또는 원정 끝 화면)
function S.enter(from)
  back, press, result, rates = from, nil, nil, false
  tab = 'gacha'
  UI.toasts = {}
end

local function save() Profile.save() end

function S.act(r)
  local a, v = r.act, r.arg
  local m = Profile.get()
  if result then -- 결과 창: 다 펼쳐졌으면 닫고, 아니면 바로 다 펼친다
    if clock - result.t0 < #result.list * 0.12 + 0.3 then result.t0 = clock - 99 else result = nil end
    return
  end
  if rates then rates = false; return end
  if a == 'close' then
    Sound.sfx('click')
    Game = back or require 'ui.title'
    if Game.enter and Game ~= require 'ui.prep' then Game.enter() end
  elseif a == 'tab' then tab = v; Sound.sfx('click')
  elseif a == 'exTier' then exTier = v; Sound.sfx('click')
  elseif a == 'rates' then rates = true; Sound.sfx('click')
  elseif a == 'draw' then
    local res, err = Meta.draw(m, v, rnd)
    if not res then UI.toast(err); return end
    save()
    result = { list = res, t0 = clock }
    Sound.sfx('reroll')
  elseif a == 'ex' then
    local err = Meta.exchange(m, v)
    if err then UI.toast(err) else save(); Sound.sfx('coin'); UI.toast(U.UNIT[v].name .. ' 해금!', true) end
  elseif a == 'unlock' then
    local err = Meta.buyUnlock(m, v)
    if err then UI.toast(err) else save(); Sound.sfx('coin') end
  end
end

-- 카드 한 장(100×128): 가격 등급 틀 + 일러스트(없으면 도트) + 카드 안 등급, 이름은 카드 아래(넓게). dim이면 흐리게(미해금)
local function unitCard(id, x, y, dim)
  local t = U.UNIT[id]
  K.shopCard(t.cost, x, y)
  lg.setColor(1, 1, 1, dim and 0.4 or 1)
  local art = Spr.card(id)
  if art then lg.draw(art, x + 7, y + 6)
  else Spr.draw(id, 0, x + 50, y + 84, max(48, Spr.cell(id)), false) end
  lg.setColor(1, 1, 1)
  local d = GA.RARITY[GA.rarity(id)]
  txt(d.name, x + 50, y + 104, dim and DIM or d.color)
  txt(G.fit(t.name, 140), x + 50, y + 140, dim and DIM or TXT)
end

local function topBar(m)
  G.color('#140c1c', 0.85); lg.rectangle('fill', 0, 0, VW, 26)
  ltxt('상점', 10, 13, GOLD)
  local tabs = { { 'gacha', '뽑기' }, { 'exchange', '교환소' }, { 'unlock', '해금' } }
  for i, tb in ipairs(tabs) do
    local x = 70 + (i - 1) * 84
    local on = tab == tb[1]
    G.color(on and '#30346d' or '#1c2050', on and 1 or 0.7); lg.rectangle('fill', x, 3, 80, 20)
    txt(tb[2], x + 40, 13, on and GOLD or DIM)
    UI.hit({ x = x, y = 3, w = 80, h = 20, key = 'tab:' .. tb[1], act = 'tab', arg = tb[1] })
  end
  local s = ('별조각 %d   증표 %d'):format(m.shards, m.tokens)
  G.txt(s, VW - 90, 13, 12, GOLD, 1, { align = 'right' })
  UI.button('close', VW - 82, 0, 78, '닫기')
end

local function owned(m)
  local n = 0
  for _, id in ipairs(GA.POOL) do if Meta.owns(m, id) then n = n + 1 end end
  return n
end

local function gachaTab(m)
  K.panel(24, 48, 600, 380)
  txt('상시 모집 · 캐릭터 해금', 324, 68, GOLD)
  local heroes = GA.FEATURED
  for i = 1, min(3, #heroes) do
    local id = heroes[i]
    local x = 46 + (i - 1) * 190
    local art = Spr.card(id)
    G.color('#140c1c'); lg.rectangle('fill', x - 2, 84, 176, 164)
    lg.setColor(1, 1, 1)
    if art then lg.draw(art, x, 86, 0, 2, 2) end
    txt(U.UNIT[id].name, x + 86, 262, Meta.owns(m, id) and GOOD or TXT)
  end
  G.para('뽑은 캐릭터는 원정 상점에 나오기 시작합니다. 이미 가진 캐릭터가 또 나오면 증표로 바뀌고, 증표로 교환소에서 원하는 캐릭터를 고를 수 있습니다.',
    48, 292, 552, 12, DIM, 1, { bold = false, lead = 14 })
  -- 오른쪽: 단추·천장
  local x = 652
  K.panel(x - 8, 48, 296, 380)
  txt(('해금 %d / %d'):format(owned(m), #GA.POOL), x + 140, 76, TXT)
  local left = GA.PITY - m.pity
  txt(('%s 확정까지 %d회'):format(GA.RARITY[#GA.RARITY].name, left), x + 140, 98, left <= 10 and GOLD or DIM)
  UI.button('draw1', x + 10, 124, 260, ('1회 뽑기  별조각 %d'):format(GA.COST1), { act = 'draw', arg = 1, off = m.shards < GA.COST1 })
  UI.button('draw10', x + 10, 164, 260, ('10회 뽑기  별조각 %d'):format(GA.COST10), { act = 'draw', arg = 10, off = m.shards < GA.COST10, red = true })
  txt(('10회: %s 이상 1개 보장'):format(GA.RARITY[GA.FLOOR10].name), x + 140, 210, DIM, { bold = false })
  UI.button('rates', x + 10, 234, 260, '확률표 보기', { act = 'rates' })
  txt(('누적 %d회'):format(m.pulls), x + 140, 300, DIM, { bold = false })
  G.txt('별조각은 원정이 끝날 때 받습니다', VW / 2, 460, 12, DIM, 1, { bold = false })
end

local function exchangeTab(m)
  G.txt(('증표로 원하는 캐릭터를 바로 해금합니다 · 보유 증표 %d'):format(m.tokens), VW / 2, 40, 12, DIM, 1, { bold = false })
  local nr = #GA.RARITY
  for r = 1, nr do -- 등급 탭: 이름 (해금 수 / 인원)
    local ids, own = GA.byRarity(r), 0
    for _, id in ipairs(ids) do if Meta.owns(m, id) then own = own + 1 end end
    local w = 120
    local x = VW / 2 - nr * (w + 6) / 2 + (r - 1) * (w + 6)
    local on = exTier == r
    G.color(on and '#30346d' or '#1c2050', on and 1 or 0.7); lg.rectangle('fill', x, 54, w, 22)
    txt(('%s  %d/%d'):format(GA.RARITY[r].name, own, #ids), x + w / 2, 65, on and GA.RARITY[r].color or DIM)
    UI.hit({ x = x, y = 54, w = w, h = 22, key = 'exTier:' .. r, act = 'exTier', arg = r })
  end
  local ids = GA.byRarity(min(exTier, nr))
  local cols = min(8, #ids)
  for i, id in ipairs(ids) do
    local col, row = (i - 1) % 8, floor((i - 1) / 8)
    local x, y = VW / 2 - cols * 58 + col * 116, 88 + row * 196
    local own = Meta.owns(m, id)
    unitCard(id, x + 8, y, not own)
    if own then txt('해금됨', x + 58, y + 166, GOOD)
    else
      local price = GA.RARITY[GA.rarity(id)].price
      UI.button('ex:' .. id, x + 8, y + 154, 100, '증표 ' .. price, { act = 'ex', arg = id, off = m.tokens < price })
    end
  end
end

local function unlockTab(m)
  G.txt('영구 혜택 · 별조각으로 한 번 사면 계속 적용', VW / 2, 44, 12, DIM, 1, { bold = false })
  for i, u in ipairs(Meta.SHOP_UNLOCKS) do
    local col, row = (i - 1) % 2, floor((i - 1) / 2)
    local x, y = VW / 2 - 452 + col * 456, 60 + row * 80
    K.panel(x, y, 448, 72)
    ltxt(u.name, x + 14, y + 18, GOLD)
    G.para(u.desc, x + 14, y + 32, 310, 12, DIM, 1, { bold = false, lead = 13 })
    local has = false
    for _, v in ipairs(m.unlocked) do if v == u.id then has = true end end
    if has then txt('보유', x + 388, y + 36, GOOD)
    else UI.button('un:' .. u.id, x + 336, y + 22, 100, '별조각 ' .. u.cost, { act = 'unlock', arg = u.id, off = m.shards < u.cost }) end
  end
end

local function ratesModal()
  UI.block()
  G.color('#140c1c', 0.8); lg.rectangle('fill', 0, 0, MW, MH)
  K.panel(110, 30, 420, 300)
  txt('확률표 · 상시 모집', MW / 2, 50, GOLD)
  local y = 72
  local nr = #GA.RARITY
  for r = 1, nr do
    local d, ids = GA.RARITY[r], GA.byRarity(r)
    ltxt(('%s  %.1f%%'):format(d.name, d.rate * 100), 132, y, d.color)
    local each = d.rate * 100 / #ids
    local names = {}
    for _, id in ipairs(ids) do names[#names + 1] = U.UNIT[id].name end
    local who = #ids <= 6 and table.concat(names, ', ') or (#ids .. '명 (교환소에서 볼 수 있음)') -- 많으면 이름 대신 인원
    G.para(who .. (' · 한 명 %.2f%%'):format(each), 232, y - 6, 280, 8, TXT, 1, { bold = false, lead = 10 })
    y = y + (nr > 3 and 26 or r == 3 and 46 or 34)
  end
  local tk, pr = {}, {}
  for r = 1, nr do tk[r] = GA.RARITY[r].name .. ' ' .. GA.RARITY[r].token; pr[r] = GA.RARITY[r].price end
  local top, fl = GA.RARITY[nr].name, GA.RARITY[GA.FLOOR10].name
  G.para(('· 10회 뽑기는 앞 9칸에 %s 이상이 없으면 마지막 칸이 %s 이상입니다.\n· %s 없이 %d회째가 되면 그 뽑기는 %s입니다(천장).\n· 겹치면 증표: %s개. 교환소에서 %s개로 원하는 캐릭터를 해금합니다.\n· 별조각은 게임을 해서만 얻습니다(결제 없음).'):format(
    fl, fl, top, GA.PITY, top, table.concat(tk, ' · '), table.concat(pr, ' · ')),
    132, y + 4, 380, 8, DIM, 1, { bold = false, lead = 11 })
  G.txt('눌러서 닫기', MW / 2, 314, 8, DIM, 1, { bold = false })
end

local function resultModal()
  UI.block()
  G.color('#140c1c', 0.85); lg.rectangle('fill', 0, 0, VW, VH)
  local list = result.list
  local n = #list
  local cols = min(5, n)
  local W, H = 150, 200
  local x0 = VW / 2 - cols * W / 2
  local y0 = n > 5 and 50 or 170
  for i, x in ipairs(list) do
    local col, row = (i - 1) % 5, floor((i - 1) / 5)
    local cx, cy = x0 + col * W + W / 2, y0 + row * H
    local p = min(1, max(0, (clock - result.t0 - (i - 1) * 0.12) / 0.25))
    if p > 0 then
      lg.push(); lg.translate(cx, cy + 64); lg.scale(p, 1); lg.translate(-50, -64)
      if x.rarity == #GA.RARITY then lg.setBlendMode('add'); G.color(GA.RARITY[x.rarity].color, 0.35 + 0.15 * math.sin(clock * 6)); lg.rectangle('fill', -6, -6, 112, 140); lg.setBlendMode('alpha') end
      unitCard(x.id, 0, 0, false)
      lg.pop()
      if p >= 1 then
        if x.new then txt('NEW!', cx, cy + 160, GOLD) else txt('증표 +' .. x.tokens, cx, cy + 160, SKY, { bold = false }) end
      end
    end
  end
  local done = clock - result.t0 >= n * 0.12 + 0.3
  local dup = false
  for _, x in ipairs(list) do if not x.new then dup = true end end
  if done and dup then -- 겹친 캐릭터가 바뀐 증표의 쓰임새
    local pr = {}
    for r = 1, #GA.RARITY do pr[r] = GA.RARITY[r].name .. ' ' .. GA.RARITY[r].price end
    txt('이미 가진 캐릭터는 증표로 바뀝니다 · 증표로 교환소에서 원하는 캐릭터를 해금 (' .. table.concat(pr, ' · ') .. '개)', VW / 2, VH - 40, SKY, { bold = false })
  end
  txt(done and '눌러서 닫기' or '누르면 모두 펼치기', VW / 2, VH - 20, DIM, { bold = false })
end

function S.update(dt)
  clock = clock + dt
  UI.updateToasts(dt)
  Sound.update(dt)
end

function S.draw()
  UI.begin()
  local m = Profile.get()
  G.color('#1c2050'); lg.rectangle('fill', 0, 0, VW, VH)
  topBar(m)
  if tab == 'gacha' then gachaTab(m) elseif tab == 'exchange' then exchangeTab(m) else unlockTab(m) end
  if rates then UI.frame(MX, MY, MS); G.minK = 1 / MS; ratesModal(); UI.unframe(); G.minK = 1 end
  if result then resultModal() end
  UI.drawToasts(VW - 4, 30)
end

function S.mousemoved(x, y) UI.mx, UI.my = x, y end
function S.mousepressed(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = true
  press = UI.at(x, y) or { key = 'none' }
end
function S.mousereleased(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = false
  local p = press
  press = nil
  if not p then return end
  if result or rates then S.act({}); return end
  local r = UI.at(x, y)
  if r and r.key == p.key and p.act then S.act(p) end
end
function S.keypressed(k)
  if result or rates then S.act({}); return end
  if k == 'escape' then S.act({ act = 'close' }) end
end

return S
