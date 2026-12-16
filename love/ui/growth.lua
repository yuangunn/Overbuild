-- 사령관 성장 (확장, docs/PROGRESSION.md): 왼쪽 사령관 목록 · 가운데 초상·호칭·레벨·호칭 사다리 · 오른쪽 스킬 트리와 유물 칸·보관함.
-- 출정 준비의 '성장'에서 들어오고, 뒤로 가면 출정 준비로 돌아간다.
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local K = require 'ui.kit'
local Sound = require 'ui.sound'
local Page = require 'ui.page'
local Profile = require 'ui.profile'
local Spr = require 'ui.sprites'
local Tip = require 'ui.tip'
local Meta = require 'core.meta'
local Story = require 'core.story'
local C = require 'core.data.commanders'
local RK = require 'core.data.ranks'
local RL = require 'core.data.relics'
local SC = require 'core.data.scenes'

local M = {}
local VW, VH = Page.VW, Page.VH
local TXT, DIM, GOLD, GOOD, BAD, SKY = Page.TXT, Page.DIM, Page.GOLD, Page.GOOD, Page.BAD, Page.SKY
local LOCK = '#4e4a4e'
local cmd, back

local function has(l, x) for _, v in ipairs(l) do if v == x then return true end end return false end
local cache = {}
local function image(p)
  if cache[p] == nil then
    cache[p] = love.filesystem.getInfo(p) and lg.newImage(p) or false
    if cache[p] then cache[p]:setFilter('nearest', 'nearest') end
  end
  return cache[p] or nil
end

function M.enter(id, from)
  cmd, back = id or Profile.get().lastCmd or Story.HERO, from
  UI.toasts = {}
end

function M.act(r)
  local a, v = r.act, r.arg
  local m = Profile.get()
  if a == 'back' then
    Sound.sfx('click')
    Game = back or require 'ui.muster'
    if Game.enter then Game.enter() end
    return
  end
  local err
  if a == 'cmd' then cmd = v; Sound.sfx('click'); return
  elseif a == 'skill' then err = Meta.pickSkill(m, cmd, v[1], v[2])
  elseif a == 'relic' then err = Meta.toggleRelic(m, cmd, v) end
  if err then UI.toast(err) else Profile.save(); Sound.sfx('place') end
end

function M.update(dt) UI.updateToasts(dt); Sound.update(dt) end

-- 유물 아이콘: 그림이 없으면 등급 색 마름모
function M.relicIcon(id, x, y, size, a)
  local r = RL.RELIC[id]
  lg.setColor(1, 1, 1, a or 1)
  if Spr.icon(id, x, y, size) then return end
  local col = RL.RARITY[r.rarity].color
  G.color(col, 0.25 * (a or 1)); lg.polygon('fill', x, y - size / 2, x + size / 2, y, x, y + size / 2, x - size / 2, y)
  G.color(col, a or 1); lg.polygon('line', x, y - size / 2, x + size / 2, y, x, y + size / 2, x - size / 2, y)
  G.txt(r.name:sub(1, 3), x, y, 12, col, a or 1)
end
local function stars(n) return ('★'):rep(n) .. ('☆'):rep(RL.MAX_STAR - n) end
function M.relicRows(id, own)
  local r = RL.RELIC[id]
  local st = own and own.star or 1
  local rows = { { t = 'head', title = r.name, tc = RL.RARITY[r.rarity].color, tag = RL.RARITY[r.rarity].name .. (own and (' ' .. stars(st)) or ''), tagc = DIM },
    { t = 'p', s = RL.text(r, st), c = TXT } }
  if own and st < RL.MAX_STAR then rows[#rows + 1] = { t = 'p', s = ('★%d: %s · 조각 %d/%d'):format(st + 1, RL.text(r, st + 1), own.shards, RL.UP[st]), c = DIM } end
  return rows
end

local function list(m)
  local y = 72
  for _, id in ipairs(Story.cmds(m)) do
    local on = id == cmd
    local lv = Meta.cmdLevel(m, id)
    local key = 'cmd:' .. id
    G.color(on and '#30346d' or '#140c1c', on and 1 or 0.7); lg.rectangle('fill', 12, y, 104, 46)
    G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', 12.5, y + 0.5, 103, 45)
    local im = Tip.portrait(Tip.cmdArt(id, RK.tier(lv)))
    if im then lg.setColor(1, 1, 1); lg.draw(im, 16, y + 7, 0, 32 / im:getWidth(), 32 / im:getHeight()) end
    G.txt(SC.WHO[id] or id, 54, y + 15, 12, on and GOLD or TXT, 1, { align = 'left' })
    G.txt('Lv ' .. lv, 54, y + 31, 12, DIM, 1, { align = 'left', bold = false })
    UI.hit({ x = 12, y = y, w = 104, h = 46, act = 'cmd', arg = id, key = key })
    y = y + 50
  end
end

local function profile(m)
  local c = Meta.cmdOf(m, cmd)
  local lv, at = RK.levelOf(c.xp)
  local tier = RK.tier(lv)
  local x0 = 132
  K.panel(x0, 66, 300, 466)
  local art = Tip.cmdArt(cmd, tier)
  local im = image('assets/busts/' .. art .. '.png') or Tip.portrait(art)
  if im then lg.setColor(1, 1, 1); lg.draw(im, x0 + 34, 82, 0, 232 / im:getWidth(), 232 / im:getHeight()) end
  G.txt(SC.WHO[cmd] or cmd, x0 + 150, 332, 18, GOLD, 1, { stroke = '#442434' })
  G.txt(RK.title(cmd, lv), x0 + 150, 354, 12, TXT, 1)
  G.txt('Lv ' .. lv, x0 + 22, 378, 12, GOLD, 1, { align = 'left' })
  local bx, bw = x0 + 62, 216
  G.color('#140c1c'); lg.rectangle('fill', bx, 373, bw, 10)
  if lv < RK.MAX_LV then
    local need = RK.need(lv)
    G.color(GOLD); lg.rectangle('fill', bx + 1, 374, (bw - 2) * math.min(1, (c.xp - at) / need), 8)
    G.txt(('%d / %d'):format(c.xp - at, need), bx + bw, 392, 12, DIM, 1, { align = 'right', bold = false })
  else G.color(GOLD); lg.rectangle('fill', bx + 1, 374, bw - 2, 8) end
  -- 호칭 사다리
  local ts = RK.TITLES[cmd]
  for i, name in ipairs(ts) do
    local y = 414 + (i - 1) * 16
    local got = i <= tier
    G.txt(('Lv %d'):format(RK.TITLE_LV[i]), x0 + 22, y, 12, got and DIM or LOCK, 1, { align = 'left', bold = false })
    G.txt(name, x0 + 70, y, 12, i == tier and GOLD or got and TXT or LOCK, 1, { align = 'left', bold = i == tier })
  end
end

local function tree(m)
  local c = Meta.cmdOf(m, cmd)
  local lv = RK.levelOf(c.xp)
  local open = RK.skillTiers(lv)
  local x0 = 448
  G.txt('스킬', x0, 80, 18, GOLD, 1, { align = 'left' })
  for t, pair in ipairs(RK.TREE[cmd] or {}) do
    local y = 98 + (t - 1) * 58
    local unlocked = t <= open
    G.txt('Lv ' .. RK.SKILL_LV[t], x0, y + 26, 12, unlocked and DIM or LOCK, 1, { align = 'left', bold = false })
    for side = 1, 2 do
      local x, w = x0 + 44 + (side - 1) * 228, 222
      local on = c.picks[t] == side
      local key = 'sk:' .. t .. ':' .. side
      G.color(on and '#30346d' or '#140c1c', unlocked and (on and 1 or 0.75) or 0.4); lg.rectangle('fill', x, y, w, 52)
      G.color(on and GOLD or (unlocked and UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, 51)
      G.para(pair[side].name, x + 10, y + 12, w - 20, 12, on and GOLD or unlocked and TXT or LOCK, 1, { lead = 15, bold = on })
      if unlocked then UI.hit({ x = x, y = y, w = w, h = 52, act = 'skill', arg = { t, side }, key = key }) end
    end
  end
end

local function relics(m)
  local c = Meta.cmdOf(m, cmd)
  local n = RK.relicSlots(RK.levelOf(c.xp))
  local x0 = 448
  G.txt('유물', x0, 344, 18, GOLD, 1, { align = 'left' })
  for i = 1, #RK.RELIC_LV do
    local x, y = x0 + 44 + (i - 1) * 90, 330
    local id = c.relics[i]
    G.color('#140c1c', i <= n and 0.85 or 0.4); lg.rectangle('fill', x, y, 84, 52)
    G.color(id and GOLD or '#30346d'); lg.rectangle('line', x + 0.5, y + 0.5, 83, 51)
    if id then
      M.relicIcon(id, x + 42, y + 26, 32)
      UI.hit({ x = x, y = y, w = 84, h = 52, act = 'relic', arg = id, key = 'slot:' .. i, rows = M.relicRows(id, m.relics[id]) })
    elseif i > n then G.txt('Lv ' .. RK.RELIC_LV[i], x + 42, y + 26, 12, LOCK, 1, { bold = false }) end
  end
  -- 보관함: 가진 유물 (끼운 것은 금테)
  local i = 0
  for _, r in ipairs(RL.RELICS) do
    local own = m.relics[r.id]
    if own then
      local col, row = i % 12, math.floor(i / 12)
      local x, y = x0 + 44 + col * 38, 396 + row * 44
      local on = has(c.relics, r.id)
      G.color('#140c1c', 0.8); lg.rectangle('fill', x, y, 34, 40)
      G.color(on and GOLD or (UI.isHover('inv:' .. r.id) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, 33, 39)
      M.relicIcon(r.id, x + 17, y + 16, 24)
      G.txt(('★'):rep(own.star), x + 17, y + 33, 8, GOLD, 1, { bold = false })
      UI.hit({ x = x, y = y, w = 34, h = 40, act = 'relic', arg = r.id, key = 'inv:' .. r.id, rows = M.relicRows(r.id, own) })
      i = i + 1
    end
  end
  if i == 0 then G.txt('보유한 유물 없음', x0 + 44, 410, 12, DIM, 1, { align = 'left', bold = false }) end
end

function M.draw()
  UI.begin()
  local m = Profile.get()
  Page.backdrop()
  Page.header('사령관', { { '별조각 ' .. m.shards, GOLD } })
  list(m)
  profile(m)
  tree(m)
  relics(m)
  Page.tips(m)
  UI.drawToasts(VW - 4, 64)
end

Page.input(M)

return M
