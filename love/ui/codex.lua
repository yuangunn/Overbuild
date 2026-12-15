-- 도감: 공명(짝은 공개, 효과는 찾아야 보임) · ★3 진화표 · 아이템 전부(유물·찬란한 아이템은 얻기 전엔 흐리게) · 조합표
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local K = require 'ui.kit'
local Sound = require 'ui.sound'
local Spr = require 'ui.sprites'
local Page = require 'ui.page'
local Profile = require 'ui.profile'
local A = require 'core.data.augments'
local I = require 'core.data.items'
local U = require 'core.data.units'
local EVOS = require 'core.data.evolutions'
local BD = require('core.extra').on and require 'core.data.bonds' or nil
local LORE = BD and require 'core.data.lore' or nil -- 유닛 한 줄 소개 (확장)
local Tip = require 'ui.tip'
local Deck = require 'core.deck'
local Meta = require 'core.meta'
local Story = require 'core.story'

local C = {}
local VW = Page.VW
local TXT, DIM, GOLD = Page.TXT, Page.DIM, Page.GOLD
local tab = 'res'

local function has(list, id) for _, v in ipairs(list) do if v == id then return true end end return false end

local selU -- 유닛 탭에서 고른 유닛
function C.enter() tab = 'res'; selU = nil; UI.toasts = {} end

function C.act(r)
  if r.act == 'back' then return Page.toTitle() end
  if r.act == 'tab' then tab = r.arg; Sound.sfx('click') end
  if r.act == 'unit' then selU = r.arg; Sound.sfx('click') end
end

function C.update(dt) UI.updateToasts(dt); Sound.update(dt) end

local function note(s) G.txt(s, 24, 108, 12, DIM, 1, { align = 'left', bold = false }) end

-- 공명: 3열 카드
local function resonances(m)
  note('두 증강체를 함께 가지면 숨은 효과가 깨어납니다. 짝은 공개, 효과는 찾아야 보입니다.')
  for i, r in ipairs(A.RESONANCES) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local x, y, w, h = 24 + col * 308, 124 + row * 102, 296, 94
    local f = has(m.found, r.id)
    G.color(f and '#30346d' or '#140c1c', f and 0.85 or 0.7); lg.rectangle('fill', x, y, w, h)
    G.color(f and GOLD or '#30346d'); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, h - 1)
    -- 짝 (아이콘 + 이름)
    local px = x + 10
    for k, p in ipairs(r.pair) do
      lg.setColor(1, 1, 1); Spr.icon(p, px + 12, y + 16, 24)
      UI.hit({ x = px, y = y + 4, w = 24, h = 24, tip = { 'a', p }, key = 'rp:' .. i .. k })
      px = px + 28 + G.txt(G.fit(A.AUG[p].name, 92), px + 28, y + 16, 12, TXT, 1, { align = 'left' })
      if k == 1 then px = px + 4; G.txt('+', px + 4, y + 16, 12, DIM, 1); px = px + 14 end
    end
    if f then
      lg.setColor(1, 1, 1); Spr.icon(r.id, x + 22, y + 46, 24)
      G.txt(r.name, x + 40, y + 46, 12, GOLD, 1, { align = 'left' })
      G.para(r.desc, x + 10, y + 60, w - 20, 12, TXT, 1, { lead = 14, bold = false })
      UI.hit({ x = x, y = y + 34, w = w, h = h - 34, tip = { 'r', r.id }, key = 'res:' .. r.id })
    else
      G.txt('？？？', x + 12, y + 46, 12, DIM, 1, { align = 'left' })
      G.txt('아직 발견하지 못했습니다.', x + 12, y + 66, 12, DIM, 1, { align = 'left', bold = false })
    end
  end
end

-- 숨은 인연 (확장): 함께 두면 켜지는 유닛 묶음. 찾기 전에는 유닛도 효과도 ？？？
local function bonds(m)
  note('정해진 유닛들이 함께 판에 있으면 깨어나는 숨은 효과입니다. 찾기 전에는 누구인지도 보이지 않습니다.')
  local found = m.bonds or {}
  for i, bd in ipairs(BD.BONDS) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local x, y, w, h = 24 + col * 308, 124 + row * 102, 296, 94
    local f = has(found, bd.id)
    G.color(f and '#30346d' or '#140c1c', f and 0.85 or 0.7); lg.rectangle('fill', x, y, w, h)
    G.color(f and GOLD or '#30346d'); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, h - 1)
    if f then
      lg.setColor(1, 1, 1); local hasIc = Spr.icon(bd.id, x + 18, y + 14, 16)
      G.txt(bd.name, x + (hasIc and 30 or 10), y + 12, 12, GOLD, 1, { align = 'left' })
      local px = x + w - 10
      for k = #bd.units, 1, -1 do -- 오른쪽 위에 유닛 머리
        local id = bd.units[k]
        px = px - 34
        lg.setScissor(px, y + 4, 32, 30) -- 몸 윗끝(발 - 몸 키)을 칸 위에 맞춰 머리·어깨가 보이게
        lg.setColor(1, 1, 1); Spr.draw(id, 0, px + 16, y + 5 + Spr.bodyH(id, Spr.cell(id)), Spr.cell(id), Spr.flipFor(id, 0))
        lg.setScissor()
        UI.hit({ x = px, y = y + 4, w = 32, h = 30, tip = { 't', id }, key = 'bu:' .. i .. k })
      end
      G.para(bd.desc, x + 10, y + 40, w - 20, 12, TXT, 1, { lead = 14, bold = false })
    else
      G.txt('？？？', x + 12, y + 30, 12, DIM, 1, { align = 'left' })
      G.txt('아직 발견하지 못했습니다.', x + 12, y + 50, 12, DIM, 1, { align = 'left', bold = false })
    end
  end
end

-- 유닛 (확장): 왼쪽 격자에서 고르면 오른쪽에 능력과 한 줄 소개. 아직 만나지 못한 유닛은 그림자로
local function owns(m, t) return Deck.ownsBase(m, t) or (t.theme ~= nil and Meta.owns(m, t.id)) end
local function units(m)
  note('문 너머에서 리안을 따라온 이들. 아직 만나지 못한 유닛은 그림자로 보입니다.')
  local list = {}
  for _, t in ipairs(U.UNITS) do if not t.custom then list[#list + 1] = t end end
  local n = 0
  for i, t in ipairs(list) do
    local x, y = 24 + ((i - 1) % 10) * 46, 124 + math.floor((i - 1) / 10) * 40
    local own = owns(m, t)
    if own then n = n + 1 end
    local key = 'unit:' .. t.id
    local on = selU == t.id
    G.color(on and '#30346d' or '#140c1c', on and 1 or 0.7); lg.rectangle('fill', x, y, 44, 38)
    G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, 43, 37)
    lg.setScissor(x + 1, y + 1, 42, 36)
    if own then lg.setColor(1, 1, 1) else G.color('#30346d', 0.9) end
    Spr.draw(t.id, 0, x + 22, y + 36, 40, false, 1, 1, not own)
    lg.setScissor()
    UI.hit({ x = x, y = y, w = 44, h = 38, act = 'unit', arg = t.id, key = key })
  end
  local px, py = 536, 124
  G.txt(('모은 유닛 %d/%d'):format(n, #list), px, 108, 12, GOLD, 1, { align = 'left' })
  local t = selU and U.UNIT[selU]
  if not t then
    G.txt('왼쪽에서 유닛을 고르세요.', px + 200, py + 180, 12, DIM, 1, { bold = false })
    return
  end
  if owns(m, t) then
    local rows = Tip.unitRows(t, 1)
    local _, h = Tip.size(rows)
    Tip.draw(rows, px, py)
    G.para(LORE[t.id] or '', px + 4, py + h + 14, 396, 12, TXT, 1, { lead = 16, bold = false })
  else
    G.txt(t.name, px, py + 10, 18, DIM, 1, { align = 'left' })
    local at = Story.CARD_AT[t.id]
    local how = t.theme and '별조각 뽑기로 만날 수 있습니다.' or (at and Story.on(m) and (Story.CHAPTERS[at].name .. '을 끝내면 합류합니다.')) or '아직 만나지 못했습니다.'
    G.txt(how, px, py + 38, 12, DIM, 1, { align = 'left', bold = false })
  end
end

-- ★3 진화: 유닛 표 순서로 2열
local function evolutions(m)
  note('★3 유닛이 짝 아이템을 들면 스킬이 바뀝니다. 그 아이템이 재료로 들어간 조합 아이템이어도 됩니다.')
  local list = {}
  for _, u in ipairs(U.UNITS) do
    if EVOS[u.id] and (not u.locked or has(m.unlocked, 'u_' .. u.id)) then list[#list + 1] = u end
  end
  local rows = math.ceil(#list / 2)
  local rh = math.floor((540 - 124) / rows) -- 7줄 59 · 8줄(모두 해금) 52
  local TW, LH = 316, 14
  for i, u in ipairs(list) do
    local e = EVOS[u.id]
    local col, row = math.floor((i - 1) / rows), (i - 1) % rows
    local x, y = 24 + col * 462, 122 + row * rh
    local c = Spr.cell(u.id)
    lg.setScissor(x, y, 40, rh - 4) -- 72px 유닛 그림의 머리·상반신: 몸 윗끝(발 - 몸 키)을 칸 위 2px에
    lg.setColor(1, 1, 1); Spr.draw(u.id, 0, x + 20, y + 2 + Spr.bodyH(u.id, c), c, Spr.flipFor(u.id, 0))
    lg.setScissor()
    -- 글: 진화 이름 + 유닛 이름 한 줄, 설명은 줄을 바꿔 전부. 칸에 다 안 들어가면 마지막 줄을 '…'로 줄이고 올리면 전문
    local lines = G.wrap(G.font, e.desc, TW)
    local fit = math.max(1, math.floor((rh - 4) / LH) - 1)
    if #lines > fit then
      local cut = {}
      for k = 1, fit do cut[k] = lines[k] end
      cut[fit] = G.fit(cut[fit] .. '…', TW, 12, false)
      lines = cut
    end
    local ty = y + math.floor((rh - 4 - (#lines + 1) * LH) / 2) -- 글 묶음을 칸 가운데에
    local cy = y + (rh - 4) / 2
    G.txt('★3 +', x + 44, cy, 12, DIM, 1, { align = 'left' })
    lg.setColor(1, 1, 1); Spr.icon(e.item, x + 96, cy, 24)
    UI.hit({ x = x + 84, y = cy - 12, w = 24, h = 24, tip = { 'i', e.item }, key = 'ev:' .. u.id })
    G.txt('→', x + 114, cy, 12, DIM, 1, { align = 'left' })
    local nw = G.txt(e.name, x + 132, ty + LH / 2, 12, GOLD, 1, { align = 'left' })
    G.txt(u.name, x + 140 + nw, ty + LH / 2, 12, DIM, 1, { align = 'left', bold = false })
    for k, l in ipairs(lines) do G.txt(l, x + 132, ty + LH * k + LH / 2, 12, TXT, 1, { align = 'left', bold = false }) end
    UI.hit({ x = x + 128, y = y, w = TW + 8, h = rh - 4, key = 'evd:' .. u.id,
      rows = { { t = 'head', icon = e.item, title = e.name, tc = GOLD, tag = u.name .. ' ★3 진화', tagc = DIM }, { t = 'p', s = e.desc } } })
  end
end

-- 조합표: 기본 9종 × 9종 (찬란한 강화판을 찾은 칸은 그 그림). 칸에 올리면 그 줄·칸을 밝히고 오른쪽에 결과를 크게
local function recipes(m)
  note('기본 아이템 두 개를 한 유닛에 끼우면 합쳐져 한 칸만 씁니다. 가로줄과 세로줄이 만나는 칸이 결과입니다. 찬란한 강화판을 찾은 칸은 금테입니다.')
  local n, cs = #I.ITEMS, 40
  local x0, y0 = 24, 126
  local hi, hj = (UI.hoverKey or ''):match('^rx:(%d+):(%d+)$')
  hi, hj = tonumber(hi), tonumber(hj)
  local hr = (UI.hoverKey or ''):match('^rr:(.+)$') or (UI.hoverKey or ''):match('^rc:(.+)$')
  for i, a in ipairs(I.ITEMS) do
    local on = hi == i or hj == i or hr == a.id
    for _, p in ipairs({ { x0 + i * cs, y0, 'rc:' }, { x0, y0 + i * cs, 'rr:' } }) do
      G.color(on and '#854c30' or '#140c1c', 0.9); lg.rectangle('fill', p[1] + 1, p[2] + 1, cs - 2, cs - 2, 3, 3)
      if on then G.color(GOLD); lg.rectangle('line', p[1] + 1.5, p[2] + 1.5, cs - 3, cs - 3, 3, 3) end
      lg.setColor(1, 1, 1); Spr.icon(a.id, p[1] + cs / 2, p[2] + cs / 2, 32)
      UI.hit({ x = p[1], y = p[2], w = cs, h = cs, tip = { 'i', a.id }, key = p[3] .. a.id })
    end
    for j, b in ipairs(I.ITEMS) do
      local c = I.recipeOf(a.id, b.id)
      local cx, cy = x0 + j * cs, y0 + i * cs
      local rad = c and has(m.seen, 'rad_' .. c.id)
      local line = hi == i or hj == j or hr == a.id or hr == b.id
      local here = hi == i and hj == j
      G.color(here and '#854c30' or (line and '#3f3f74' or ((i + j) % 2 == 0 and '#30346d' or '#1c2050')), 0.95)
      lg.rectangle('fill', cx + 1, cy + 1, cs - 2, cs - 2)
      if rad or here then G.color(GOLD, here and 1 or 0.8); lg.rectangle('line', cx + 1.5, cy + 1.5, cs - 3, cs - 3) end
      if c then
        lg.setColor(1, 1, 1, (hi or hr) and not line and 0.45 or 1); Spr.icon(c.id, cx + cs / 2, cy + cs / 2, 32)
        UI.hit({ x = cx, y = cy, w = cs, h = cs, key = 'rx:' .. i .. ':' .. j })
      end
    end
  end
  -- 오른쪽: 고른 칸의 결과
  local px, py, pw = x0 + (n + 1) * cs + 24, y0, VW - 24 - (x0 + (n + 1) * cs + 24)
  K.tooltip(px, py, pw, (n + 1) * cs)
  local c = hi and I.recipeOf(I.ITEMS[hi].id, I.ITEMS[hj].id)
  if not c then
    G.para('칸에 올리면 그 조합 아이템의 효과가 여기 나옵니다. 왼쪽·위의 기본 아이템에 올리면 그 아이템이 들어가는 줄이 밝아집니다.', px + 16, py + 16, pw - 32, 12, DIM, 1, { lead = 16, bold = false })
    return
  end
  local id = has(m.seen, 'rad_' .. c.id) and ('rad_' .. c.id) or c.id
  local it = I.ITEM[id]
  lg.setColor(1, 1, 1); Spr.icon(id, px + 48, py + 48, 64)
  G.txt(it.name, px + 92, py + 34, 18, GOLD, 1, { align = 'left' })
  G.txt(id ~= c.id and '찬란한 강화판' or '조합 아이템', px + 92, py + 58, 12, DIM, 1, { align = 'left', bold = false })
  local yy = py + 96
  yy = yy + G.para(it.desc, px + 16, yy, pw - 32, 12, '#deeed6', 1, { lead = 18 }) + 16
  G.txt('재료', px + 16, yy, 12, DIM, 1, { align = 'left', bold = false })
  for k, fid in ipairs(c.from) do
    local fy = yy + 18 + (k - 1) * 30
    lg.setColor(1, 1, 1); Spr.icon(fid, px + 32, fy + 12, 24)
    G.txt(I.ITEM[fid].name, px + 52, fy + 12, 12, '#deeed6', 1, { align = 'left', bold = false })
  end
end

-- 아이템: 기본·조합·유물·찬란한 아이템 전부. 얻지 못한 유물·찬란한 아이템은 흐리게, 올리면 설명창은 늘 보인다
local function items(m)
  note('아이템에 올리면 효과와 조합이 보입니다. 유물·찬란한 아이템은 조합으로 만들 수 없고 보물 창고·사건·무한 원정에서 얻습니다 (흐린 것은 아직 얻지 못한 것).')
  local per, step = math.floor((VW - 48) / 38), 38
  local y = 138
  local function section(title, sub, list, seen)
    local tw = G.txt(title, 24, y, 18, GOLD, 1, { align = 'left' })
    G.txt(sub, 24 + tw + 12, y, 12, DIM, 1, { align = 'left', bold = false })
    for i, it in ipairs(list) do
      local x, yy = 24 + ((i - 1) % per) * step, y + 16 + math.floor((i - 1) / per) * step
      local got = not seen or has(m.seen, it.id)
      G.color(got and (seen and '#442434' or '#30346d') or '#140c1c', 0.85); lg.rectangle('fill', x, yy, 34, 34, 3, 3)
      if got and seen then G.color(GOLD, 0.8); lg.rectangle('line', x + 0.5, yy + 0.5, 33, 33, 3, 3) end
      lg.setColor(1, 1, 1, got and 1 or 0.3); Spr.icon(it.id, x + 17, yy + 17, 32)
      UI.hit({ x = x, y = yy, w = 34, h = 34, tip = { 'i', it.id, not got and 'unseen' or nil }, key = 'item:' .. it.id })
    end
    y = y + 16 + math.ceil(#list / per) * step + 14
  end
  local nr, nd = 0, 0
  for _, r in ipairs(I.RELICS) do if has(m.seen, r.id) then nr = nr + 1 end end
  for _, r in ipairs(I.RADIANTS) do if has(m.seen, r.id) then nd = nd + 1 end end
  section(('기본 아이템 %d'):format(#I.ITEMS), '두 개를 한 유닛에 끼우면 조합 아이템이 됩니다', I.ITEMS)
  section(('조합 아이템 %d'):format(#I.COMBOS), '재료와 결과는 조합표 탭에서 한눈에', I.COMBOS)
  section(('유물 %d/%d'):format(nr, #I.RELICS), '다른 아이템과 합쳐지지 않는 고유 아이템', I.RELICS, true)
  section(('찬란한 아이템 %d/%d'):format(nd, #I.RADIANTS), '조합 아이템의 효과가 모두 두 배인 강화판', I.RADIANTS, true)
end

function C.draw()
  UI.begin()
  local m = Profile.get()
  local nr, nd = 0, 0
  for _, r in ipairs(I.RELICS) do if has(m.seen, r.id) then nr = nr + 1 end end
  for _, r in ipairs(I.RADIANTS) do if has(m.seen, r.id) then nd = nd + 1 end end
  Page.backdrop()
  local badges = { { ('숨은 아이템 %d/%d'):format(nr + nd, #I.RELICS + #I.RADIANTS) }, { ('공명 %d/%d'):format(#m.found, #A.RESONANCES), GOLD } }
  local tabs = { { 'res', '공명' }, { 'evo', '★3 진화' }, { 'items', '아이템' }, { 'recipe', '조합표' } }
  if BD then
    table.insert(badges, 1, { ('인연 %d/%d'):format(#(m.bonds or {}), #BD.BONDS), '#ff9d3c' })
    tabs[#tabs + 1] = { 'bond', '인연' }
    tabs[#tabs + 1] = { 'units', '유닛' }
  end
  Page.header('도감', badges)
  for i, t in ipairs(tabs) do Page.tab('tab:' .. t[1], 24 + (i - 1) * 118, 66, 112, 26, t[2], tab == t[1], 'tab', t[1]) end
  if tab == 'res' then resonances(m) elseif tab == 'evo' then evolutions(m) elseif tab == 'recipe' then recipes(m) elseif tab == 'bond' then bonds(m) elseif tab == 'units' then units(m) else items(m) end
  UI.drawToasts(VW - 4, 64)
  Page.tips(m)
end

Page.input(C)
return C
