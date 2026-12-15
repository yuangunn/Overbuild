-- 덱 편집 (확장): 모은 기본 유닛을 눌러 사령관의 덱에 넣고 뺀다. 가격별 종류 수 범위(core/deck.lua)에 맞을 때마다 저장한다
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local K = require 'ui.kit'
local Sound = require 'ui.sound'
local Page = require 'ui.page'
local Profile = require 'ui.profile'
local Spr = require 'ui.sprites'
local LORE = require 'core.data.lore' -- 유닛 한 줄 소개
local Tip = require 'ui.tip'
local U = require 'core.data.units'
local C = require 'core.data.commanders'
local T = require 'core.data.traits'
local Deck = require 'core.deck'

local M = {}
local VW, VH = Page.VW, Page.VH
local TXT, DIM, GOLD, BAD, GOOD = Page.TXT, Page.DIM, Page.GOLD, Page.BAD, Page.GOOD
local cmd, seed, tab, draft

local function idx(l, x) for i, v in ipairs(l) do if v == x then return i end end end

function M.enter(c, sd)
  cmd, seed, tab = c, sd, 1
  UI.toasts = {}
  local d = Deck.of(Profile.get(), cmd)
  draft = {}
  for i, id in ipairs(d) do draft[i] = id end
end

local function save()
  local m = Profile.get()
  if Deck.check(m, draft) then return end
  m.decks = m.decks or {}
  local l = {}
  for i, id in ipairs(draft) do l[i] = id end
  m.decks[cmd] = l
  Profile.save()
end

function M.act(r)
  local a, v = r.act, r.arg
  local m = Profile.get()
  if a == 'back' or a == 'done' then
    local why = Deck.check(m, draft)
    if why then UI.toast('덱이 규칙에 맞지 않습니다: ' .. why); Sound.sfx('click'); return end
    Sound.sfx('click')
    Game = require 'ui.muster'
    Game.enter(seed)
    return
  end
  Sound.sfx('click')
  if a == 'tab' then tab = v
  elseif a == 'card' then
    local i = idx(draft, v)
    if i then table.remove(draft, i)
    else
      local t = U.UNIT[v]
      if Deck.counts(draft)[t.cost] >= Deck.RANGE[t.cost][2] then UI.toast(('%d골드 유닛은 %d종까지입니다'):format(t.cost, Deck.RANGE[t.cost][2])); return end
      draft[#draft + 1] = v
    end
    save()
  elseif a == 'reset' then
    draft = Deck.default(m)
    if m.decks then m.decks[cmd] = nil end
    Profile.save()
  end
end

function M.update(dt) UI.updateToasts(dt); Sound.update(dt) end

local CW, CH = 100, 128
local function card(t, x, y, on)
  local key = 'card:' .. t.id
  local a = on and 1 or 0.45
  lg.setColor(a, a, a)
  K.shopCard(t.cost, x, y)
  local art = Spr.card(t.id)
  lg.setColor(a, a, a)
  if art then lg.draw(art, x + 7, y + 6) else Spr.draw(t.id, 0, x + 50, y + 84, 72, false) end
  G.txt(G.fit(t.name, CW - 10), x + CW / 2, y + 96, 12, on and TXT or DIM, 1)
  for k, tr in ipairs(t.traits) do lg.setColor(a, a, a); Spr.icon(tr, x + CW / 2 + (k - 1.5) * 18, y + 113, 16) end
  if on then
    G.color(GOLD); lg.setLineWidth(2); lg.rectangle('line', x + 2, y + 2, CW - 4, CH - 4); lg.setLineWidth(1)
  elseif UI.isHover(key) then
    G.color('#597dce'); lg.rectangle('line', x + 2.5, y + 2.5, CW - 5, CH - 5)
  end
  UI.hit({ x = x, y = y, w = CW, h = CH, act = 'card', arg = t.id, key = key,
    rows = Tip.unitRows(t, 1, { { t = 'p', s = LORE[t.id] or '', c = '#c2b8a3' }, { t = 'p', s = on and '눌러서 덱에서 빼기' or '눌러서 덱에 넣기', c = DIM } }) })
end

function M.draw()
  UI.begin()
  local m = Profile.get()
  Page.backdrop()
  local cnt = Deck.counts(draft)
  Page.header('덱 편집 · ' .. C.CMD[cmd].name, { { #draft .. '종', TXT } })
  -- 가격 탭
  for c = 1, 5 do
    local lo, hi = Deck.RANGE[c][1], Deck.RANGE[c][2]
    local bad = cnt[c] < lo or cnt[c] > hi
    Page.tab('tab:' .. c, 24 + (c - 1) * 148, 66, 140, 26, ('%d골드 %d (%d~%d)'):format(c, cnt[c], lo, hi), tab == c, 'tab', c, bad and BAD or nil)
  end
  -- 모은 유닛 (이 가격)
  local list = {}
  for _, t in ipairs(Deck.owned(m)) do if t.cost == tab then list[#list + 1] = t end end
  for i, t in ipairs(list) do
    local col, row = (i - 1) % 7, math.floor((i - 1) / 7)
    card(t, 24 + col * 104, 104 + row * 136, idx(draft, t.id) ~= nil)
  end
  -- 오른쪽: 검사 · 특성 수
  local x0 = 772
  local why = Deck.check(m, draft)
  G.para(why or '덱 규칙에 맞습니다. 바꾼 덱은 바로 저장됩니다.', x0, 108, 164, 12, why and BAD or GOOD, 1, { lead = 14 })
  local tr = {}
  for _, id in ipairs(draft) do for _, x in ipairs(U.UNIT[id].traits) do tr[x] = (tr[x] or 0) + 1 end end
  local tl = {}
  for k, n in pairs(tr) do tl[#tl + 1] = { k, n } end
  table.sort(tl, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)
  G.txt('덱의 특성', x0, 170, 12, GOLD, 1, { align = 'left' })
  for i, e in ipairs(tl) do
    if i > 16 then break end
    local cx, cy = x0 + ((i - 1) % 2) * 84, 190 + math.floor((i - 1) / 2) * 20
    lg.setColor(1, 1, 1); Spr.icon(e[1], cx + 8, cy + 8, 16)
    -- 숫자는 칸 오른쪽 끝에, 이름은 남은 폭에 맞춘다 (긴 이름의 숫자가 옆 칸 아이콘 밑으로 들어가지 않게)
    G.txt(G.fit(T.TRAITS[e[1]].name, 80 - 19 - G.tw(tostring(e[2])) - 4), cx + 19, cy + 8, 12, TXT, 1, { align = 'left', bold = false })
    G.txt(tostring(e[2]), cx + 80, cy + 8, 12, TXT, 1, { align = 'right', bold = false })
  end
  UI.button('reset', x0, VH - 80, 164, '처음 덱으로')
  UI.button('done', x0, VH - 44, 164, '완료')
  Page.tips(m)
  UI.drawToasts(VW - 4, 64)
end

Page.input(M)

return M
