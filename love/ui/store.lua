-- 상점: 뽑기 · 교환소 · 해금 (확장: 유물 상자 탭이 더 있다). 진행 데이터는 ui/profile.lua 하나를 쓰고, 바뀔 때마다 저장한다.
-- 뽑기 확률·천장(core/data/gacha.lua)은 확률표에 그대로 보인다.
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local UI = require 'ui.ui'
local Spr = require 'ui.sprites'
local Sound = require 'ui.sound'
local Profile = require 'ui.profile'
local Page = require 'ui.page'
local Meta = require 'core.meta'
local GA = require 'core.data.gacha'
local U = require 'core.data.units'
local EXTRA = require('core.extra').on
local RL = EXTRA and require 'core.data.relics' or nil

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
function S.enter(from, first)
  back, press, result, rates = from, nil, nil, false
  tab = first or 'gacha'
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
  if a == 'close' or a == 'back' then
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
  elseif a == 'relicDraw' then
    local res, err = Meta.drawRelic(m, v, rnd)
    if not res then UI.toast(err); return end
    save()
    result = { list = res, t0 = clock, relic = true }
    Sound.sfx('reroll')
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

-- 위 띠·탭: 도감·계약·영웅과 같은 틀 (Page.header: 뒤로 단추·제목·오른쪽 알약)
local function topBar(m)
  Page.header('상점', { { '증표 ' .. m.tokens, GOLD }, { '별조각 ' .. m.shards, GOLD } })
  local tabs = EXTRA and { { 'gacha', '뽑기' }, { 'exchange', '교환소' }, { 'relic', '유물' }, { 'unlock', '해금' } }
    or { { 'gacha', '뽑기' }, { 'exchange', '교환소' }, { 'unlock', '해금' } }
  for i, tb in ipairs(tabs) do Page.tab('tab:' .. tb[1], 24 + (i - 1) * 118, 66, 112, 26, tb[2], tab == tb[1], 'tab', tb[1]) end
end
local function note(s) G.txt(s, 24, 108, 12, DIM, 1, { align = 'left', bold = false }) end

local function owned(m)
  local n = 0
  for _, id in ipairs(GA.POOL) do if Meta.owns(m, id) then n = n + 1 end end
  return n
end

-- 왼쪽 패널 24~624, 오른쪽 644~936 (바깥 여백 양쪽 24)
local function gachaTab(m)
  local PY, PH = 124, 300
  K.panel(24, PY, 600, PH)
  txt('상시 모집 · 캐릭터 해금', 324, PY + 28, GOLD)
  local heroes = GA.FEATURED
  for i = 1, min(3, #heroes) do
    local id = heroes[i]
    local x = 48 + (i - 1) * 190 -- 세 장(176 + 14 + …)을 패널 가운데(324)에
    local art = Spr.card(id)
    G.color('#140c1c'); lg.rectangle('fill', x - 2, PY + 46, 176, 164)
    lg.setColor(1, 1, 1)
    if art then lg.draw(art, x, PY + 48, 0, 2, 2) end
    txt(U.UNIT[id].name, x + 86, PY + 224, Meta.owns(m, id) and GOOD or TXT)
  end
  -- 오른쪽: 단추·천장
  local rx, rw = 644, 292
  local cx, bx, bw = rx + rw / 2, rx + rw / 2 - 126, 252
  K.panel(rx, PY, rw, PH)
  txt(('해금 %d / %d'):format(owned(m), #GA.POOL), cx, PY + 28, TXT)
  local left = GA.PITY - m.pity
  txt(('%s 확정까지 %d회'):format(GA.RARITY[#GA.RARITY].name, left), cx, PY + 50, left <= 10 and GOLD or DIM)
  UI.button('draw1', bx, PY + 76, bw, ('1회 뽑기  별조각 %d'):format(GA.COST1), { act = 'draw', arg = 1, off = m.shards < GA.COST1 })
  UI.button('draw10', bx, PY + 116, bw, ('10회 뽑기  별조각 %d'):format(GA.COST10), { act = 'draw', arg = 10, off = m.shards < GA.COST10, red = true })
  txt(('10회: %s 이상 1개 보장'):format(GA.RARITY[GA.FLOOR10].name), cx, PY + 162, DIM, { bold = false })
  UI.button('rates', bx, PY + 186, bw, '확률표 보기', { act = 'rates' })
  txt(('누적 %d회'):format(m.pulls), cx, PY + 252, DIM, { bold = false })
end

local function exchangeTab(m)
  local nr = #GA.RARITY
  for r = 1, nr do -- 등급 탭: 이름 (해금 수 / 인원)
    local ids, own = GA.byRarity(r), 0
    for _, id in ipairs(ids) do if Meta.owns(m, id) then own = own + 1 end end
    local w = 120
    local x = VW / 2 - nr * (w + 6) / 2 + (r - 1) * (w + 6)
    Page.tab('exTier:' .. r, x, 122, w, 26, ('%s  %d/%d'):format(GA.RARITY[r].name, own, #ids), exTier == r, 'exTier', r, GA.RARITY[r].color)
  end
  local ids = GA.byRarity(min(exTier, nr))
  local cols = min(8, #ids)
  for i, id in ipairs(ids) do
    local col, row = (i - 1) % 8, floor((i - 1) / 8)
    local x, y = VW / 2 - cols * 58 + col * 116, 156 + row * 186
    local own = Meta.owns(m, id)
    unitCard(id, x + 8, y, not own)
    if own then txt('해금됨', x + 58, y + 150 + 14, GOOD) -- 옆 단추 글(단추 높이 28의 가운데)과 같은 높이
    else
      local price = GA.RARITY[GA.rarity(id)].price
      UI.button('ex:' .. id, x + 8, y + 150, 100, '증표 ' .. price, { act = 'ex', arg = id, off = m.tokens < price })
    end
  end
end

-- 패널(돌 틀)의 안쪽 선은 바깥에서 11px: 글·단추는 그 안쪽에서 8px 더 띄운다
local function unlockTab(m)
  local W, H, P = 452, 80, 19
  for i, u in ipairs(Meta.SHOP_UNLOCKS) do
    local col, row = (i - 1) % 2, floor((i - 1) / 2)
    local x, y = 24 + col * (W + 8), 124 + row * (H + 8)
    local bx = x + W - P - 100
    K.panel(x, y, W, H)
    local dw = bx - 12 - (x + P + 1)
    local ty = y + floor((H - 14 - G.paraH(u.desc, dw, 12, { lead = 14 })) / 2) -- 이름 + 설명 묶음을 세로 가운데에
    ltxt(u.name, x + P + 1, ty + 7, GOLD)
    G.para(u.desc, x + P + 1, ty + 14, dw, 12, DIM, 1, { bold = false, lead = 14 })
    local has = false
    for _, v in ipairs(m.unlocked) do if v == u.id then has = true end end
    if has then txt('보유', bx + 50, y + H / 2, GOOD)
    else UI.button('un:' .. u.id, bx, y + H / 2 - 14, 100, '별조각 ' .. u.cost, { act = 'unlock', arg = u.id, off = m.shards < u.cost }) end
  end
end

-- ── 유물 (확장, core/data/relics.lua): 왼쪽 보관함 24칸, 오른쪽 유물 상자
local function relicTab(m)
  local Growth = require 'ui.growth'
  local PY, PH = 124, 400
  K.panel(24, PY, 600, PH)
  local n = 0
  for _, r in ipairs(RL.RELICS) do if m.relics[r.id] then n = n + 1 end end
  txt(('보관함 %d / %d'):format(n, #RL.RELICS), 324, PY + 26, GOLD)
  for i, r in ipairs(RL.RELICS) do
    local col, row = (i - 1) % 6, floor((i - 1) / 6)
    local x, y = 44 + col * 94, PY + 46 + row * 86
    local own = m.relics[r.id]
    G.color('#140c1c', 0.8); lg.rectangle('fill', x, y, 88, 80)
    G.color(own and RL.RARITY[r.rarity].color or '#30346d', own and 0.8 or 1); lg.rectangle('line', x + 0.5, y + 0.5, 87, 79)
    Growth.relicIcon(r.id, x + 44, y + 26, 32, own and 1 or 0.25)
    G.txt(G.fit(r.name, 84, 8, false), x + 44, y + 54, 8, own and TXT or '#4e4a4e', 1, { bold = false })
    if own then G.txt(('★'):rep(own.star) .. ('☆'):rep(RL.MAX_STAR - own.star), x + 44, y + 68, 8, GOLD, 1, { bold = false }) end
    UI.hit({ x = x, y = y, w = 88, h = 80, key = 'rl:' .. r.id, rows = Growth.relicRows(r.id, own) })
  end
  local rx, rw = 644, 292
  local cx, bx, bw = rx + rw / 2, rx + rw / 2 - 126, 252
  K.panel(rx, PY, rw, PH)
  lg.setColor(1, 1, 1)
  if not Spr.icon('relicbox', cx, PY + 74, 64) then Spr.icon('chest', cx, PY + 74, 64) end
  txt('유물 상자', cx, PY + 124, GOLD)
  local left = RL.PITY - m.relicPity
  txt(('전설까지 %d회'):format(left), cx, PY + 146, left <= 10 and GOLD or DIM)
  UI.button('rd1', bx, PY + 170, bw, ('1회  별조각 %d'):format(RL.COST1), { act = 'relicDraw', arg = 1, off = m.shards < RL.COST1 })
  UI.button('rd10', bx, PY + 210, bw, ('10회  별조각 %d'):format(RL.COST10), { act = 'relicDraw', arg = 10, off = m.shards < RL.COST10, red = true })
  local rates = {}
  for _, r in ipairs(RL.RARITY) do rates[#rates + 1] = r.name .. ' ' .. r.w .. '%' end
  txt(table.concat(rates, ' · '), cx, PY + 262, DIM, { bold = false })
  txt(('겹치면 조각 · ★2 %d · ★3 %d · ★4 %d'):format(RL.UP[1], RL.UP[2], RL.UP[3]), cx, PY + 282, DIM, { bold = false })
  txt(('누적 %d회'):format(m.relicPulls), cx, PY + 370, DIM, { bold = false })
end

-- 유물 상자 결과: 한 칸씩 펼친다
local function relicResult()
  local Growth = require 'ui.growth'
  UI.block()
  G.color('#140c1c', 0.85); lg.rectangle('fill', 0, 0, VW, VH)
  local list = result.list
  local n = #list
  local cols = min(5, n)
  local W, H = 150, 150
  local x0 = VW / 2 - cols * W / 2
  local y0 = n > 5 and 90 or 190
  for i, x in ipairs(list) do
    if clock - result.t0 >= (i - 1) * 0.12 then
      local r = RL.RELIC[x.id]
      local col, row = (i - 1) % 5, floor((i - 1) / 5)
      local px, py = x0 + col * W, y0 + row * (H + 10)
      local rc = RL.RARITY[x.rarity].color
      G.color('#30346d', 0.9); lg.rectangle('fill', px + 6, py, W - 12, H)
      G.color(rc); lg.rectangle('line', px + 6.5, py + 0.5, W - 13, H - 1)
      Growth.relicIcon(x.id, px + W / 2, py + 48, 48)
      G.txt(G.fit(r.name, W - 20), px + W / 2, py + 92, 12, rc, 1)
      G.txt(('★'):rep(x.star), px + W / 2, py + 110, 12, GOLD, 1)
      local tag = x.new and '새 유물' or x.up and ('★' .. x.star .. ' 승급') or x.max and '최고 등급' or '조각 +1'
      G.txt(tag, px + W / 2, py + 130, 12, (x.new or x.up) and GOOD or DIM, 1, { bold = x.new or x.up })
    end
  end
end

local function ratesModal()
  UI.block()
  G.color('#140c1c', 0.8); lg.rectangle('fill', 0, 0, MW, MH)
  K.panel(110, 30, 420, 300)
  txt('확률표 · 상시 모집', MW / 2, 56, GOLD) -- 틀 안쪽 선(30 + 11)에서 띄운다
  local y = 80
  local nr = #GA.RARITY
  for r = 1, nr do
    local d, ids = GA.RARITY[r], GA.byRarity(r)
    ltxt(d.name, 132, y, d.color)
    G.txt(('%.1f%%'):format(d.rate * 100), 218, y, 12, d.color, 1, { align = 'right' }) -- 퍼센트는 오른쪽 끝을 맞춘 고정 열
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
  local notes = { -- 항목마다 '·' 뒤로 들여 써서 이어지는 줄이 새 항목처럼 보이지 않게
    ('10회 뽑기는 앞 9칸에 %s 이상이 없으면 마지막 칸이 %s 이상입니다.'):format(fl, fl),
    ('%s 없이 %d회째가 되면 그 뽑기는 %s입니다(천장).'):format(top, GA.PITY, top),
    ('중복 시 증표 %s개 · 교환 %s개'):format(table.concat(tk, ' · '), table.concat(pr, ' · ')),
    '별조각은 게임을 해서만 얻습니다(결제 없음).',
  }
  y = y + 4
  for _, s in ipairs(notes) do
    G.txt('·', 132, y, 8, DIM, 1, { align = 'left', valign = 'top', bold = false })
    y = y + G.para(s, 140, y, 372, 8, DIM, 1, { bold = false, lead = 11 })
  end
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
end

function S.update(dt)
  clock = clock + dt
  UI.updateToasts(dt)
  Sound.update(dt)
end

function S.draw()
  UI.begin()
  local m = Profile.get()
  Page.backdrop()
  topBar(m)
  if result then -- 결과 창 뒤에는 탭 내용을 그리지 않는다 (어둡게 깔아도 글이 비쳐 카드 이름과 겹친다)
  elseif tab == 'gacha' then gachaTab(m) elseif tab == 'exchange' then exchangeTab(m)
  elseif tab == 'relic' then relicTab(m) else unlockTab(m) end
  if rates then UI.frame(MX, MY, MS); G.minK = 1 / MS; ratesModal(); UI.unframe(); G.minK = 1 end
  if result then if result.relic then relicResult() else resultModal() end end
  if not result and not rates then Page.tips(m) end
  UI.drawToasts(VW - 4, 64)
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
