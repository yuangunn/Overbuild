-- 전당 (확장, core/hall.lua): 끝낸 원정의 마지막 빌드. 왼쪽 목록(전당·최근) · 오른쪽 그 판의 배치와 기록 · 명예 기록 · 빌드 코드
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Spr = require 'ui.sprites'
local Page = require 'ui.page'
local Tip = require 'ui.tip'
local Profile = require 'ui.profile'
local Hall = require 'core.hall'
local R = require 'core.run'
local U = require 'core.data.units'
local I = require 'core.data.items'
local T = require 'core.data.traits'
local C = require 'core.data.commanders'
local Arena = require 'ui.arena'

local M = {}
local VW = Page.VW
local TXT, DIM, GOLD, BAD, SKY = Page.TXT, Page.DIM, Page.GOLD, Page.BAD, Page.SKY
local PER = 9 -- 목록 한 쪽
local tab, page, selId, armed = 'keep', 1, nil, nil
local backs -- 아래에서 정의

local function list(m)
  local out = {}
  for _, r in ipairs(m.hall or {}) do if (tab == 'keep') == (r.keep == true) then out[#out + 1] = r end end
  return out
end
local function b64(x) return love.data.encode('string', 'base64', x) end
local function unb64(x) return love.data.decode('string', 'base64', x) end

function M.enter()
  tab, page, selId, armed = 'keep', 1, nil, nil
  local m = Profile.get()
  if #list(m) == 0 then tab = 'recent' end
  UI.toasts = {}
end

function M.act(r)
  local a, v = r.act, r.arg
  if a == 'back' then return Page.toTitle() end
  Sound.sfx('click')
  local m = Profile.get()
  if a ~= 'del' then armed = nil end
  if a == 'tab' then tab, page, selId = v, 1, nil
  elseif a == 'page' then page = page + v
  elseif a == 'pick' then selId = v
  elseif a == 'cback' then -- 카드 뒷면 고르기 (열린 것만)
    if v <= Hall.rank(m) then m.cardBack = v; Profile.save(); UI.toast('카드 뒷면을 바꿨습니다') end
  elseif a == 'keep' then
    local e = Hall.keep(m, selId)
    if e then UI.toast(e) else Profile.save(); UI.toast('전당에 올렸습니다') end
  elseif a == 'del' then
    if armed ~= selId then armed = selId; return end -- 한 번 더 눌러야 지운다
    Hall.remove(m, selId); Profile.save()
    selId, armed = nil, nil
    UI.toast('기록을 지웠습니다')
  elseif a == 'copy' then
    local rec = Hall.find(m, selId)
    if rec then love.system.setClipboardText(Hall.code(rec, b64)); UI.toast('빌드 코드를 복사했습니다') end
  elseif a == 'paste' then
    local rec = Hall.fromCode(love.system.getClipboardText(), unb64, 'f' .. os.time() .. math.random(1000))
    if not rec then UI.toast('빌드 코드가 아닙니다 (OBR1.로 시작)'); return end
    rec.keep = true
    local n = 0
    for _, x in ipairs(m.hall or {}) do if x.keep then n = n + 1 end end
    if n >= Hall.KEEP then UI.toast('전당이 가득 찼습니다 (' .. Hall.KEEP .. '개)'); return end
    m.hall = m.hall or {}
    table.insert(m.hall, 1, rec)
    Profile.save()
    tab, page, selId = 'keep', 1, rec.id
    UI.toast('친구 기록을 전당에 올렸습니다')
  end
end

function M.update(dt) UI.updateToasts(dt); Sound.update(dt) end

local function sub(r)
  local parts = {}
  if r.date then parts[#parts + 1] = r.date:sub(6):gsub('-', '/') end
  parts[#parts + 1] = r.endless and ('무한 ' .. r.round .. 'R') or r.win and '클리어' or (r.round .. 'R')
  if r.heat > 0 then parts[#parts + 1] = '위험도 ' .. r.heat end
  return table.concat(parts, ' · ')
end

local function row(r, x, y, w)
  local on = r.id == selId
  local key = 'pick:' .. r.id
  G.color(on and '#30346d' or '#140c1c', on and 1 or 0.7); lg.rectangle('fill', x, y, w, 42)
  G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, 41)
  local im = r.cmd and Tip.portrait('cmd_' .. r.cmd)
  if im then lg.setColor(1, 1, 1); lg.draw(im, x + 5, y + 5, 0, 32 / im:getWidth(), 32 / im:getHeight()) end
  G.txt(G.fit(r.name, w - 120), x + 44, y + 13, 12, r.restored and SKY or TXT, 1, { align = 'left' })
  G.txt(sub(r), x + 44, y + 30, 12, DIM, 1, { align = 'left', bold = false })
  local tag = r.friend and '친구' or r.restored and '되찾음' or nil
  if tag then G.txt(tag, x + w - 8, y + 13, 12, r.friend and '#ff9d3c' or SKY, 1, { align = 'right' }) end
  G.txt(#r.units .. '명', x + w - 8, y + 30, 12, DIM, 1, { align = 'right', bold = false })
  UI.hit({ x = x, y = y, w = w, h = 42, act = 'pick', arg = r.id, key = key })
end

-- 배치: 3열 × 4행, 왼쪽이 후열 (준비 화면과 같은 방향)
local CS = 64
local function board(r, x0, y0)
  for cell = 0, 11 do
    local x, y = x0 + math.floor(cell / 4) * CS, y0 + (cell % 4) * CS
    G.color('#140c1c', 0.6); lg.rectangle('fill', x + 1, y + 1, CS - 2, CS - 2)
    G.color('#30346d'); lg.rectangle('line', x + 1.5, y + 1.5, CS - 3, CS - 3)
  end
  for _, u in ipairs(r.units) do
    local x, y = x0 + math.floor(u.p / 4) * CS, y0 + (u.p % 4) * CS
    local t = U.UNIT[u.t]
    lg.setColor(1, 1, 1); Spr.draw(u.t, 0, x + CS / 2, y + CS - 8, 52, false)
    G.txt(('★'):rep(u.s), x + 4, y + 8, 12, u.s == 3 and GOLD or u.s == 2 and '#dfefef' or '#d27d2c', 1, { align = 'left' })
    for k, it in ipairs(u.i) do lg.setColor(1, 1, 1); Spr.icon(it, x + 8 + (k - 1) * 12, y + CS - 8, 16) end
    local extra = {}
    for _, it in ipairs(u.i) do extra[#extra + 1] = { t = 'p', s = I.ITEM[it].name, icon = it, c = GOLD } end
    UI.hit({ x = x, y = y, w = CS, h = CS, key = 'u:' .. u.p, rows = Tip.unitRows(t, u.s, extra, R.evoOf({ tpl = u.t, star = u.s, items = u.i }) ~= nil) })
  end
end

local function detail(m, r, x, y, w)
  G.color('#140c1c', 0.75); lg.rectangle('fill', x, y, w, 432)
  G.color('#30346d'); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, 431)
  if not r then
    G.txt('왼쪽에서 기록을 고르세요.', x + w / 2, y + 200, 12, DIM, 1, { bold = false })
    return
  end
  G.txt(G.fit(r.name, w - 24), x + 14, y + 18, 18, GOLD, 1, { align = 'left' })
  local who = r.cmd and C.label(r.cmd) or '사령관 없음'
  if r.theme and T.TRAITS[r.theme] then who = who .. ' · ' .. T.TRAITS[r.theme].name .. ' 테마' end
  G.txt(G.fit(who, w - 24), x + 14, y + 40, 12, TXT, 1, { align = 'left', bold = false })
  board(r, x + 14, y + 58)
  local ix, iy = x + 14 + CS * 3 + 16, y + 62
  local function line(s, c) G.txt(s, ix, iy, 12, c or TXT, 1, { align = 'left', bold = false }); iy = iy + 20 end
  line(r.endless and ('무한 원정 ' .. r.round .. '라운드') or r.win and '원정 성공' or (r.round .. '라운드에서 쓰러짐'), r.win and GOLD or TXT)
  line('최대 일격 ' .. Arena.fmt(r.hit))
  line('위험도 ' .. r.heat)
  if r.date then line(r.date, DIM) end
  if r.friend then line('친구에게 받은 기록', '#ff9d3c') end
  if r.restored then line('심연에서 되찾은 기록', SKY) end
  -- 증강체
  iy = iy + 6
  local per, step = math.floor((x + w - 14 - ix) / 28), 28
  for k, id in ipairs(r.augs) do
    local ax, ay = ix + ((k - 1) % per) * step, iy + math.floor((k - 1) / per) * step
    lg.setColor(1, 1, 1); Spr.icon(id, ax + 12, ay + 12, 24)
    UI.hit({ x = ax, y = ay, w = 24, h = 24, tip = { 'a', id }, key = 'aug:' .. k })
  end
  -- 켜진 시너지 (그 판의 배치로 다시 센다. 증강체로 더한 특성은 빠진다)
  iy = iy + math.ceil(#r.augs / per) * step + 10
  local fake = { augments = {}, units = {} }
  for _, u in ipairs(r.units) do fake.units[#fake.units + 1] = { tpl = u.t, pos = u.p, items = u.i } end
  local col = 0
  for _, sy in ipairs(R.synergies(fake)) do
    if sy.tier > 0 then
      local d = T.TRAITS[sy.id]
      local sx, sy2 = ix + (col % 2) * 104, iy + math.floor(col / 2) * 30
      if sy2 + 26 > y + 432 - 48 then break end
      G.color('#140c1c', 0.85); lg.rectangle('fill', sx, sy2, 26, 26)
      G.color(d.color); lg.rectangle('line', sx + 0.5, sy2 + 0.5, 25, 25)
      lg.setColor(1, 1, 1); Spr.icon(sy.id, sx + 13, sy2 + 13, 24)
      G.txt(G.fit(d.name, 66), sx + 32, sy2 + 7, 12, TXT, 1, { align = 'left' })
      G.txt(tostring(sy.count), sx + 32, sy2 + 20, 12, d.color, 1, { align = 'left', bold = false })
      UI.hit({ x = sx, y = sy2, w = 100, h = 26, tip = { 's', sy.id }, key = 'syn:' .. sy.id })
      col = col + 1
    end
  end
  -- 단추
  local by = y + 432 - 40
  local n = r.keep and 2 or 3 -- 단추는 패널 안쪽 폭을 같은 너비로 나눈다
  local bw = math.floor((w - 28 - (n - 1) * 8) / n)
  local bx = x + 14
  if not r.keep then UI.button('keep', bx, by, bw, '전당에 올리기', { red = true }); bx = bx + bw + 8 end
  UI.button('copy', bx, by, bw, '코드 복사')
  bx = bx + bw + 8
  UI.button('del', bx, by, bw, armed == r.id and '한 번 더 누르면 지움' or '지우기')
end

-- 카드 뒷면: 칭호마다 하나. 상점에서 산 빈 칸과 새로고침에 보인다
backs = function(m, k)
  G.para('전당 칭호가 오를 때마다 카드 뒷면이 하나씩 열립니다. 상점에서 카드를 사고 남은 빈 칸과, 새로고침할 때 카드가 뒤집히는 순간에 보입니다.',
    24, 132, VW - 48, 12, DIM, 1, { lead = 16, bold = false })
  local cur = Hall.back(m)
  for i, rk in ipairs(Hall.RANKS) do
    local x, y = 24 + (i - 1) * 130, 176
    local open = i <= k
    local im = Spr.back(i)
    lg.setColor(1, 1, 1, open and 1 or 0.25)
    if im then lg.draw(im, x + 7, y, 0, 100 / im:getWidth(), 128 / im:getHeight()) end
    if i == cur then G.color(GOLD); lg.setLineWidth(2); lg.rectangle('line', x + 5, y - 2, 104, 132, 4, 4); lg.setLineWidth(1) end
    G.txt(rk[2], x + 57, y + 144, 12, open and rk[3] or DIM, 1, { bold = open })
    G.txt(open and (i == cur and '사용 중' or '눌러서 고르기') or (rk[1] .. '점에 열림'), x + 57, y + 162, 12, i == cur and GOLD or DIM, 1, { bold = false })
    if open then UI.hit({ x = x + 5, y = y - 2, w = 104, h = 178, act = 'cback', arg = i, key = 'cback:' .. i }) end
  end
end

function M.draw()
  UI.begin()
  local m = Profile.get()
  Page.backdrop()
  local k, rk, nx = Hall.rank(m)
  local pts = m.hallPts or 0
  Page.header('전당', { { nx and ('다음 등급까지 ' .. (nx[1] - pts)) or '최고 등급', DIM }, { rk[2] .. ' · ' .. pts .. '점', rk[3] } })
  -- 명예 기록
  local h = Hall.honors(m)
  local hon = ('명예 기록  최대 일격 %s%s · 무한 원정 최고 %s · 가장 높은 위험도 클리어 %s'):format(
    h.hit and Arena.fmt(h.hit.hit) or '-', h.hit and (' (' .. h.hit.name .. ')') or '', h.endless > 0 and (h.endless .. '라운드') or '-', h.heat > 0 and tostring(h.heat) or '-')
  G.txt(G.fit(hon, VW - 48), 24, 78, 12, GOLD, 1, { align = 'left', bold = false })
  -- 목록
  local nk = 0
  for _, r in ipairs(m.hall or {}) do if r.keep then nk = nk + 1 end end
  Page.tab('tab:keep', 24, 94, 100, 26, ('전당 %d/%d'):format(nk, Hall.KEEP), tab == 'keep', 'tab', 'keep')
  Page.tab('tab:recent', 130, 94, 100, 26, '최근 ' .. (#(m.hall or {}) - nk), tab == 'recent', 'tab', 'recent')
  Page.tab('tab:backs', 236, 94, 104, 26, '카드 뒷면', tab == 'backs', 'tab', 'backs')
  UI.button('paste', 346, 94, 104, '코드 붙여넣기')
  if tab == 'backs' then backs(m, k); UI.drawToasts(VW - 4, 64); Page.tips(m); return end
  local l = list(m)
  local pages = math.max(1, math.ceil(#l / PER))
  page = math.min(math.max(1, page), pages)
  for i = (page - 1) * PER + 1, math.min(#l, page * PER) do row(l[i], 24, 128 + ((i - 1) % PER) * 44, 426) end
  if #l == 0 then
    G.para(tab == 'keep' and '아직 전당에 올린 기록이 없습니다. 최근 기록에서 골라 올리거나, 친구의 빌드 코드를 붙여 넣으세요.'
      or '원정을 끝내면 마지막 빌드가 여기에 남습니다.', 24, 150, 426, 12, DIM, 1, { lead = 16, bold = false })
  end
  if pages > 1 then
    UI.button('prev', 24, 524 - 26, 60, '◀', { act = 'page', arg = -1, off = page <= 1 })
    G.txt(page .. ' / ' .. pages, 237, 524 - 14, 12, DIM, 1, { bold = false })
    UI.button('next', 390, 524 - 26, 60, '▶', { act = 'page', arg = 1, off = page >= pages })
  end
  detail(m, selId and Hall.find(m, selId), 470, 94, 466)
  UI.drawToasts(VW - 4, 64)
  Page.tips(m)
end

Page.input(M)
return M
