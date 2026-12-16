-- 지역 지도 화면 (확장, core/map.lua): 갈림길 창 대신 양피지 지도 위의 지점을 고른다. ui/prep.lua 갈림길 창이 부른다(640×360 틀 안).
-- 다음 열은 종류·보너스·적 전투력, 그다음 열은 종류만, 그 뒤는 '?'(core/map.lua sight). 지역 끝 성은 늘 보인다.
-- 고르면 사령관 말이 선을 따라 다음 지점으로 걷는다(prep.lua 고르기 연출 시간 동안). 지역이 바뀌면 이동 장면(drawZoneCut).
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Spr = require 'ui.sprites'
local Tip = require 'ui.tip'
local R = require 'core.run'
local Map = require 'core.map'
local EN = require 'core.data.enemies'
local min, max, floor, sin = math.min, math.max, math.floor, math.sin

local M = {}
local TXT, DIM, GOLD, GOOD, INK, PAPER, LINE = '#deeed6', '#8595a1', '#dad45e', '#6daa2c', '#3b2414', '#d9c49a', '#8a6a44'
local SM = 8
local PX, PY, PW, PH = 24, 74, 592, 268 -- 양피지
local imgs = {}
local function image(p)
  if imgs[p] == nil then imgs[p] = love.filesystem.getInfo(p) and lg.newImage(p) or false end
  return imgs[p] or nil
end

-- 지점 자리: 입구(c=0) · 열 1..n · 성(c=n+1)
local function pos(n, c, row)
  local x = PX + 46 + (PW - 92) * c / (n + 1)
  if c == 0 or c == n + 1 then return x, PY + PH / 2 + 6 end
  return x, PY + 30 + (PH - 92) * (row - 1) / (Map.ROWS - 1) -- 아래 줄 지점 밑에 글 세 줄 (이름·보너스·적 전투력)
end

local function paper(z)
  local im = image(('assets/art/map_%s.png'):format(({ 'forest', 'ruins', 'abyss' })[z]))
  if im then lg.setColor(1, 1, 1); lg.draw(im, PX, PY, 0, PW / im:getWidth(), PH / im:getHeight()); return end
  G.color('#5a3d22'); lg.rectangle('fill', PX - 3, PY - 3, PW + 6, PH + 6)
  G.color(PAPER); lg.rectangle('fill', PX, PY, PW, PH)
  G.color('#c4ab7c'); lg.rectangle('line', PX + 6.5, PY + 6.5, PW - 13, PH - 13)
end

local function line(x1, y1, x2, y2, done)
  if done then G.color(INK, 0.95); lg.setLineWidth(3) else G.color(LINE, 0.55); lg.setLineWidth(1.5) end
  lg.line(x1, y1, x2, y2)
  lg.setLineWidth(1)
end

local function node(x, y, icon, a, ring)
  G.color(INK, a); lg.circle('fill', x, y, 13)
  G.color('#efe3c2', a); lg.circle('fill', x, y, 11)
  if ring then G.color(ring, a); lg.setLineWidth(2); lg.circle('line', x, y, 14.5); lg.setLineWidth(1) end
  if icon then lg.setColor(1, 1, 1, a); Spr.icon(icon, x, y, 16)
  else G.txt('?', x, y + 1, 12, LINE, a, { stroke = false }) end
end

-- ctx = { door = 문 표, power = prep.lua POWER, picking = 고르는 중, title = 창 제목 함수 }
function M.draw(s, ctx)
  local first = s.paths[1]
  local z, c = first.mz, first.mc
  local zm = s.map[z]
  local cols, n = zm.cols, #zm.cols
  local r = Map.ZONES[z][c]
  ctx.title(Map.NAME[z] .. ' — ' .. r .. '라운드')
  -- 지역 띠
  local x = PX
  for i, name in ipairs(Map.NAME) do
    local col = i < z and DIM or i == z and GOLD or '#4e4a4e'
    x = x + G.txt(name, x, 62, 12, col, 1, { align = 'left', bold = i == z }) + 6
    if i < 3 then x = x + G.txt('—', x, 62, 12, '#4e4a4e', 1, { align = 'left', bold = false }) + 6 end
  end
  paper(z)
  local cur = zm.at and zm.at.c == c - 1 and zm.at or nil -- 지금 선 지점 (입구면 nil)
  local reach = {}
  for i, d in ipairs(s.paths) do reach[d.mi] = i end
  -- 선: 입구 → 첫 열, 열 → 열, 끝 열 → 성. 지나온 길은 진하게
  local ex, ey = pos(n, 0)
  local cx, cy = pos(n, n + 1)
  for i, nd in ipairs(cols[1]) do local x2, y2 = pos(n, 1, nd.row); line(ex, ey, x2, y2, nd.v) end
  for k = 1, n do
    for _, nd in ipairs(cols[k]) do
      local x1, y1 = pos(n, k, nd.row)
      if k < n then for _, j in ipairs(nd.nx) do local x2, y2 = pos(n, k + 1, cols[k + 1][j].row); line(x1, y1, x2, y2, nd.v and cols[k + 1][j].v) end
      else line(x1, y1, cx, cy, false) end
    end
  end
  -- 입구 · 성
  node(ex, ey, z == 1 and 'wave' or 'elite', 1, INK)
  G.txt(z == 1 and '1R' or (Map.CASTLE[z - 1] .. 'R'), ex, ey + 22, SM, INK, 1, { bold = false, stroke = PAPER })
  local cr = Map.CASTLE[z]
  local eid = (s.elites or {})[cr]
  G.color(INK); lg.circle('fill', cx, cy, 19)
  G.color('#442434'); lg.circle('fill', cx, cy, 17)
  if eid then lg.setColor(1, 1, 1); Spr.draw(eid, 0, cx, cy + 12, 26, true) end
  G.txt(cr .. 'R ' .. (eid and EN.ENEMIES[eid] and EN.ENEMIES[eid].name or ''), cx, cy + 30, SM, INK, 1, { stroke = PAPER })
  -- 지점
  local now = love.timer.getTime()
  local tx, ty, gx, gy -- 말이 선 곳 · 가는 곳
  if cur then tx, ty = pos(n, cur.c, cols[cur.c][cur.i].row) else tx, ty = ex, ey end
  for k = 1, n do
    local d = k - (cur and cur.c or 0)
    for i, nd in ipairs(cols[k]) do
      local x1, y1 = pos(n, k, nd.row)
      local sight = d <= 0 and 2 or Map.sight(s, d)
      local door = ctx.door[nd.k]
      local p = k == c and reach[i]
      local a = d <= 0 and (nd.v and 1 or 0.45) or (k == c and not p) and 0.45 or 1
      local ring = p and (UI.isHover('pickPath:' .. p) and TXT or GOLD) or nd.v and INK or nil
      if p then a = 0.8 + 0.2 * sin(now * 4) end
      node(x1, y1, sight > 0 and door.ic or nil, a, ring)
      if p then
        local j = ctx.power and ctx.power.doors.list[p]
        local pr = j and ctx.power.lib.winRate(j)
        local yy = y1 + 21
        G.txt(door.name, x1, yy, SM, INK, 1, { stroke = PAPER })
        if nd.bonus then yy = yy + 10; G.txt(R.bonusText(nd.bonus), x1, yy, SM, '#2f6a1c', 1, { stroke = PAPER }) end
        if j then yy = yy + 10; G.txt(('적 %s · %s'):format(ctx.power.lib.fmt(j.e), pr and (floor(pr * 100 + 0.5) .. '%') or '…'), x1, yy, SM, pr and ({ up = '#2f6a1c', even = '#8a6a1c', down = '#a02828' })[ctx.power.lib.grade(pr)] or '#6b5a40', 1, { stroke = PAPER }) end
        local rows = { { t = 'head', title = door.name, tc = GOLD }, { t = 'p', s = door.desc, c = TXT } }
        if nd.bonus then rows[#rows + 1] = { t = 'p', s = '보너스: ' .. R.bonusText(nd.bonus), c = GOOD } end
        UI.hit({ x = x1 - 16, y = y1 - 16, w = 32, h = 32, act = 'pickPath', arg = p, key = 'pickPath:' .. p, rows = rows })
        if ctx.picking and ctx.picking.key == 'pickPath:' .. p then gx, gy = x1, y1 end
      elseif sight == 2 and d > 0 and nd.bonus then
        G.txt(R.bonusText(nd.bonus), x1, y1 + 21, SM, '#6b5a40', 1, { stroke = PAPER })
      end
    end
  end
  -- 사령관 말: 고르는 중이면 선을 따라 걷는다
  if gx then
    local e = min(1, ctx.picking.t / 0.43)
    e = e * e * (3 - 2 * e)
    tx, ty = tx + (gx - tx) * e, ty + (gy - ty) * e
  end
  local im = s.cmd and Tip.portrait(Tip.cmdArt(s.cmd))
  local bob = gx and floor(sin(now * 18) * 1.5) or 0
  G.color(INK); lg.rectangle('fill', tx - 11, ty - 37 + bob, 22, 22)
  if im then lg.setColor(1, 1, 1); lg.draw(im, tx - 10, ty - 36 + bob, 0, 20 / im:getWidth(), 20 / im:getHeight()) end
  G.color(INK); lg.polygon('fill', tx - 4, ty - 15 + bob, tx + 4, ty - 15 + bob, tx, ty - 10 + bob)
end

-- 지역 이동 장면 (960×540, prep.lua 컷인 차례): 다음 지역 배경 위로 사령관이 걸어 들어오고 지역 이름
M.ZONE_CUT = 2.0
function M.drawZoneCut(c, s, VW, VH)
  local t = c.t
  local a = min(1, t / 0.25, (M.ZONE_CUT - t) / 0.3)
  local bg = image(('assets/art/travel_%s.png'):format(({ 'forest', 'ruins', 'abyss' })[c.zone])) or image(('assets/bg/zone%d.png'):format(c.zone - 1))
  G.color('#0b0614', a); lg.rectangle('fill', 0, 0, VW, VH)
  if bg then lg.setColor(1, 1, 1, a); lg.draw(bg, floor(VW / 2 - bg:getWidth() / 2), floor(VH / 2 - bg:getHeight() / 2)) end
  G.grad('bottom', 0, VH - 220, VW, 220, '#0b0614', 0.9 * a)
  local e = min(1, t / 1.3)
  e = 1 - (1 - e) ^ 2
  local x, y = -60 + (VW / 2 - 140 + 60) * e, VH - 150 + floor(sin(t * 16) * 2 * (1 - e))
  local im = s and s.cmd and Tip.portrait(Tip.cmdArt(s.cmd))
  if im then
    G.color('#0b0614', a); lg.rectangle('fill', x - 2, y - 2, 68, 68)
    lg.setColor(1, 1, 1, a); lg.draw(im, x, y, 0, 64 / im:getWidth(), 64 / im:getHeight())
  end
  local p = max(0, min(1, (t - 0.35) / 0.4))
  G.txt(Map.NAME[c.zone], VW / 2 - 50, VH - 132, 36, GOLD, a * p, { align = 'left' })
  local r0, r1 = Map.CASTLE[c.zone - 1] + 1, Map.CASTLE[c.zone]
  G.txt(('%d — %d라운드'):format(r0, r1), VW / 2 - 48, VH - 96, 12, TXT, a * p, { align = 'left', bold = false })
end

return M
