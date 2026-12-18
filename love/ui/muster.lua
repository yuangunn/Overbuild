-- 출정 준비 (확장): 사령관·덱·테마를 고르고 원정을 시작한다.
-- 타이틀 '원정 시작'·위험도 계약 '출발'·끝 화면 '한 판 더'가 P.start를 거쳐 여기로 온다 (ui/prep.lua)
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Page = require 'ui.page'
local Profile = require 'ui.profile'
local Spr = require 'ui.sprites'
local Tip = require 'ui.tip'
local R = require 'core.run'
local U = require 'core.data.units'
local C = require 'core.data.commanders'
local A = require 'core.data.augments'
local T = require 'core.data.traits'
local Deck = require 'core.deck'
local Story = require 'core.story'

local M = {}
local VW, VH = Page.VW, Page.VH
local TXT, DIM, GOLD, BAD, GOOD = Page.TXT, Page.DIM, Page.GOLD, Page.BAD, Page.GOOD
local seed -- 위험도 계약에서 시드로 출발할 때

local function has(l, x) for _, v in ipairs(l) do if v == x then return true end end return false end

function M.enter(sd)
  seed = sd
  UI.toasts = {}
  Sound.bgm('title') -- 메뉴 곡 (이야기 장면에서 넘어오면 장면 곡에서 넘긴다)
  local m = Profile.get()
  if not (m.lastCmd and has(Story.cmds(m), m.lastCmd)) then m.lastCmd = Story.HERO end
  if m.lastTheme and not (Story.feat(m, 'theme') and has(Deck.themes(m), m.lastTheme)) then m.lastTheme = nil end
end

function M.act(r)
  local a, v = r.act, r.arg
  local m = Profile.get()
  if a == 'back' then return Page.toTitle() end
  Sound.sfx('click')
  if a == 'cmd' then m.lastCmd = v; Profile.save()
  elseif a == 'theme' then m.lastTheme = v or nil; Profile.save()
  elseif a == 'growth' then -- 사령관 성장: 스킬 트리·유물 (출발 전에만 바꾼다)
    Game = require 'ui.growth'
    Game.enter(m.lastCmd, M)
  elseif a == 'edit' then
    Game = require 'ui.deckedit'
    Game.enter(m.lastCmd, seed)
  elseif a == 'go' then
    local ch = Story.current(m)
    local s = R.newRun(m, seed, { cmd = m.lastCmd, deck = Deck.of(m, m.lastCmd), theme = m.lastTheme,
      easy = ch and ch.easy, noAug = not Story.feat(m, 'augment'), noShopRoom = not Story.feat(m, 'shoproom'),
      echoes = Story.feat(m, 'echo') and require('core.hall').echoes(m, 3, love.math.random) or nil })
    Game = require 'ui.prep'
    Game.start(nil, s)
  end
end

function M.update(dt) UI.updateToasts(dt); Sound.update(dt) end

local CW, CH, CG = 96, 136, 6 -- 사령관 카드 (주인공 + 동료 8)
local function commanders(m)
  local list = { C.CMD[Story.HERO] } -- 주인공, 그다음 장 순서대로 동료
  for _, ch in ipairs(Story.CHAPTERS) do if ch.cmd then list[#list + 1] = C.CMD[ch.cmd] end end
  local own = Story.cmds(m)
  local n = #list
  local x0 = math.floor(VW / 2 - (n * CW + (n - 1) * CG) / 2)
  for i, c in ipairs(list) do
    local x, y = x0 + (i - 1) * (CW + CG), 70
    local key = 'cmd:' .. c.id
    if not has(own, c.id) then -- 아직 합류하지 않은 동료: 몇 장에서 합류하는지만
      local at
      for k, ch in ipairs(Story.CHAPTERS) do if ch.cmd == c.id then at = ch.name end end
      G.color('#140c1c', 0.6); lg.rectangle('fill', x, y, CW, CH)
      G.color('#30346d'); lg.rectangle('line', x + 0.5, y + 0.5, CW - 1, CH - 1)
      G.txt('?', x + CW / 2, y + 44, 24, '#30346d', 1)
      G.txt(at .. ' 합류', x + CW / 2, y + 112, 12, DIM, 1, { bold = false })
      goto continue
    end
    local on = m.lastCmd == c.id
    G.color(on and '#30346d' or '#140c1c', on and 1 or 0.75); lg.rectangle('fill', x, y, CW, CH)
    G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.setLineWidth(on and 2 or 1)
    lg.rectangle('line', x + 0.5, y + 0.5, CW - 1, CH - 1); lg.setLineWidth(1)
    local lv = m.cmds and require('core.meta').cmdLevel(m, c.id)
    local RK = require 'core.data.ranks'
    local im = Tip.portrait(Tip.cmdArt(c.id, lv and RK.tier(lv) or 1))
    if im then lg.setColor(1, 1, 1); lg.draw(im, x + CW / 2 - 32, y + 10, 0, 64 / im:getWidth(), 64 / im:getHeight()) end
    if not im then G.txt('리안', x + CW / 2, y + 42, 24, '#30346d', 1) end -- 초상 그리기 전
    G.txt(G.fit((c.person or c.name) .. (lv and ('  Lv ' .. lv) or ''), CW - 8), x + CW / 2, y + 92, 12, on and GOLD or TXT, 1)
    G.txt(G.fit(lv and RK.title(c.id, lv) or c.person and c.name or (c.active and '능력' or '패시브'), CW - 8, 12, false), x + CW / 2, y + 112, 12, DIM, 1, { bold = false })
    UI.hit({ x = x, y = y, w = CW, h = CH, act = 'cmd', arg = c.id, key = key,
      rows = { { t = 'head', portrait = Tip.cmdArt(c.id, lv and RK.tier(lv) or 1), title = Tip.cmdLabel(c.id, m), tc = TXT, tag = c.active and '능력' or '패시브', tagc = DIM }, { t = 'p', s = c.desc },
        Tip.originRow(c) or { t = 'p', s = '출신 넷 모두 판마다 무작위', c = GOLD } } })
    ::continue::
  end
end

local function deckPanel(m)
  local x0, y0 = 52, 226
  local c = C.CMD[m.lastCmd]
  local deck = Deck.of(m, m.lastCmd)
  local mine = m.decks and m.decks[m.lastCmd] and not Deck.check(m, m.decks[m.lastCmd])
  local title = (c.person or c.name) .. '의 덱'
  G.txt(title, x0, y0, 12, GOLD, 1, { align = 'left' })
  G.txt(mine and ('%d종'):format(#deck) or ('처음 덱 · %d종'):format(#deck), x0 + G.tw(title, true) + 10, y0, 12, DIM, 1, { align = 'left', bold = false })
  local byCost = { {}, {}, {}, {}, {} }
  for _, id in ipairs(deck) do local t = U.UNIT[id]; local l = byCost[t.cost]; l[#l + 1] = t end
  for cost = 1, 5 do
    local y = y0 + 16 + (cost - 1) * 44
    local l = byCost[cost]
    local lo, hi = Deck.RANGE[cost][1], Deck.RANGE[cost][2]
    G.txt(cost .. '골드', x0, y + 20, 12, GOLD, 1, { align = 'left' })
    G.txt(('%d종 (%d~%d)'):format(#l, lo, hi), x0, y + 34, 12, (#l < lo or #l > hi) and BAD or DIM, 1, { align = 'left', bold = false })
    for i, t in ipairs(l) do
      local ux = x0 + 92 + (i - 1) * 40
      lg.setColor(1, 1, 1); Spr.draw(t.id, 0, ux + 18, y + 40, 40, false)
      UI.hit({ x = ux, y = y, w = 38, h = 42, key = 'du:' .. t.id, rows = Tip.unitRows(t, 1) })
    end
  end
end

local function themePanel(m)
  local x0, y0, w = 640, 226, 268
  G.txt('테마', x0, y0, 12, GOLD, 1, { align = 'left' })
  if not Story.feat(m, 'theme') then
    G.para(Story.CHAPTERS[Story.featAt('theme')].name .. '을 끝내면 열립니다. 테마 유닛을 모두 모은 테마를 원정에 더할 수 있습니다.', x0, y0 + 18, w, 12, DIM, 1, { bold = false, lead = 14 })
    return
  end
  local done, got, need = Deck.themes(m)
  local y = y0 + 16
  local function chip(key, label, icon, on, arg)
    G.color(on and '#30346d' or '#140c1c', on and 1 or 0.75); lg.rectangle('fill', x0, y, w, 26)
    G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x0 + 0.5, y + 0.5, w - 1, 25)
    if icon then lg.setColor(1, 1, 1); Spr.icon(icon, x0 + 16, y + 13, 16) end
    G.txt(label, x0 + (icon and 30 or 10), y + 13, 12, on and GOLD or TXT, 1, { align = 'left' })
    UI.hit({ x = x0, y = y, w = w, h = 26, act = 'theme', arg = arg, key = key })
    y = y + 30
  end
  chip('theme:none', '테마 없음', nil, not m.lastTheme, false)
  for _, th in ipairs(done) do chip('theme:' .. th, A.AUG['gate_' .. th].name, th, m.lastTheme == th, th) end
  -- 아직 다 모으지 못한 테마: 모은 수
  local rest = {}
  for th, n in pairs(need) do if got[th] < n then rest[#rest + 1] = th end end
  table.sort(rest)
  if #rest > 0 then
    y = y + 6
    for i, th in ipairs(rest) do
      local cx, cy = x0 + ((i - 1) % 2) * 134, y + math.floor((i - 1) / 2) * 20
      lg.setColor(1, 1, 1, 0.6); Spr.icon(th, cx + 8, cy + 8, 16)
      G.txt(('%s %d/%d'):format(T.TRAITS[th].name, got[th], need[th]), cx + 20, cy + 8, 12, DIM, 1, { align = 'left', bold = false })
    end
  end
end

function M.draw()
  UI.begin()
  local m = Profile.get()
  Page.backdrop()
  Page.header('출정 준비', seed and { { '시드 ' .. R.seedCode(seed), DIM } } or nil)
  local ch = Story.current(m)
  if ch then G.txt(ch.name .. ' · ' .. ch.goal, VW - 16, 22, 12, GOLD, 1, { align = 'right' }) end
  commanders(m)
  deckPanel(m)
  themePanel(m)
  local deckOk = Story.feat(m, 'deck')
  UI.button('edit', 52, VH - 44, 140, deckOk and '덱 편집' or ('덱 편집 · ' .. Story.CHAPTERS[Story.featAt('deck')].name), { off = not deckOk })
  if m.cmds then UI.button('growth', 206, VH - 44, 140, '성장 · Lv ' .. require('core.meta').cmdLevel(m, m.lastCmd)) end
  UI.frame(VW - 252, VH - 56, 1.5)
  UI.button('go', 0, 0, 160, '출발', { red = true })
  UI.unframe()
  Page.tips(m)
  UI.drawToasts(VW - 4, 64)
end

Page.input(M)

return M
