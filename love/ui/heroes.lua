-- 나만의 영웅: 외형(DawnLike 칸)·이름·특성 2개·능력치 8개를 정하고 스킬·패시브는 게임 속 것을 고른다. 샌드박스에서만 쓴다.
-- 영웅 목록은 진행 데이터의 heroes (Hero.cleanHero로 정리). 공유 코드는 5단계(저장)에서
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Spr = require 'ui.sprites'
local Page = require 'ui.page'
local Profile = require 'ui.profile'
local Hero = require 'core.heroes'
local U = require 'core.data.units'
local T = require 'core.data.traits'
local fmt = require('ui.arena').fmt
local utf8 = require 'utf8' -- LÖVE에 들어 있는 utf8 (LuaJIT에는 전역 utf8이 없다)

local H = {}
local VW, VH = Page.VW, Page.VH
local TXT, DIM, GOLD, BAD, SKY = Page.TXT, Page.DIM, Page.GOLD, Page.BAD, Page.SKY
local floor, min, max = math.floor, math.min, math.max

-- 외형 시트: 그림이 있는 칸 (웹판 sprites.ts CELLS, 8열)
local SHEETS = {
  { 'Humanoid', '사람', '111111111110000011111111111111111111111011111110111111001111100011111000111110001111000011110000111100001111000011100000111000001110000011100000111000001110000011000000110000001100000011000000110000001100000010000000' },
  { 'Undead', '언데드', '11111111111111111111111111110000111100001110000011100000111000001100000011000000' },
  { 'Demon', '악마', '111111111111111111111110111000001110000011000000110000001100000011000000' },
  { 'Dog', '개', '11111100111111001110000011100000111000001110000000000000' },
  { 'Pest', '벌레', '1111111111111100111111001111100011110000111100001110000011110000110000001100000011000000' },
  { 'Quadraped', '네발', '111111111111111011111100111111001111000011110000111000001110000011000000110000001100000011000000' },
  { 'Elemental', '정령', '1111111111111100111111001111100011110000111000001110000011100000111000001100000011000000' },
  { 'Avian', '새', '11111111111111111111110011111111111111111111111111111111111111001111110011110000111100001111100011000000' },
  { 'Slime', '슬라임', '1111110011100000111000001110000011000000' },
  { 'Reptile', '파충류', '111111111111111111111111111111001111111111111111110000001111000011100000110000001111000011100000000111001111111111111111' },
  { 'East', '동방', '1111111111111000' },
}
local CELLS = {}
for _, s in ipairs(SHEETS) do
  local list = {}
  for i = 1, #s[3] do if s[3]:sub(i, i) == '1' then list[#list + 1] = { (i - 1) % 8, floor((i - 1) / 8) } end end
  CELLS[s[1]] = list
end

local STATS = {
  { 'hp', '체력', function(v) return tostring(floor(v)) end }, { 'atk', '공격력', function(v) return tostring(floor(v)) end },
  { 'as', '공격 속도', function(v) return ('%.2f/초'):format(v) end }, { 'range', '사거리', function(v) return v .. '칸' end },
  { 'armor', '방어력', function(v) return tostring(floor(v)) end }, { 'crit', '치명타', function(v) return floor(v * 100 + 0.5) .. '%' end },
  { 'mana', '스킬 마나', function(v) return tostring(floor(v)) end }, { 'size', '몸집', function(v) return ('%.2f'):format(v) end },
}

local editing, sheet, scroll, focus, comp, delArm, slide = nil, 'Humanoid', 0, false, '', nil, nil

-- 진행 데이터의 영웅을 정리해 게임에 등록한다 (유닛 표·스프라이트). 타이틀·샌드박스에 들어갈 때 부른다
function H.register()
  local m = Profile.get()
  local list = {}
  for _, h in ipairs(type(m.heroes) == 'table' and m.heroes or {}) do
    local c = Hero.cleanHero(h)
    if c then list[#list + 1] = c end
  end
  m.heroes = list
  Hero.registerHeroes(list)
  for _, h in ipairs(list) do Spr.SPR[h.id] = { h.spr[1], h.spr[2], h.spr[3] } end
  return list
end

local function heroes() return Profile.get().heroes end
local function cur()
  for _, h in ipairs(heroes()) do if h.id == editing then return h end end
end
local function commit(h)
  local c = Hero.cleanHero(h)
  if not c then return end
  for k, v in pairs(c) do h[k] = v end
  H.register()
  Profile.save()
end

function H.enter()
  H.register()
  editing = heroes()[1] and heroes()[1].id or nil
  local h = cur()
  sheet, scroll, focus, comp, delArm, slide = h and h.spr[1] or 'Humanoid', 0, false, '', nil, nil
  UI.toasts = {}
  love.keyboard.setTextInput(false)
end

local function setFocus(on)
  focus, comp = on, ''
  love.keyboard.setTextInput(on)
  local h = cur()
  if not on and h and h.name == '' then commit(h) end
end

-- 스킬 후보: 아군 스킬 다음 적 스킬 (없음 포함)
local function skillList()
  local list = { '' }
  for _, t in ipairs(Hero.SKILL_SRC) do if U.UNIT[t.id] and not U.UNIT[t.id].custom then list[#list + 1] = t.id end end
  for _, t in ipairs(Hero.SKILL_SRC) do if not U.UNIT[t.id] then list[#list + 1] = t.id end end
  return list
end
local function srcOf(id) for _, t in ipairs(Hero.SKILL_SRC) do if t.id == id then return t end end end
local function cycle(list, v, d)
  local i = 1
  for k, x in ipairs(list) do if x == v then i = k end end
  return list[(i - 1 + d) % #list + 1]
end

function H.act(r)
  local a, v = r.act, r.arg
  if a == 'back' then return Page.toTitle() end
  if a ~= 'field' then setFocus(false) end
  if a ~= 'hDel' then delArm = nil end
  Sound.sfx('click')
  local h = cur()
  if a == 'field' then setFocus(true)
  elseif a == 'hNew' then
    local n = Hero.newHero()
    local list = heroes()
    list[#list + 1] = n
    editing, sheet, scroll = n.id, n.spr[1], 0
    commit(n)
  elseif a == 'hImport' then -- 클립보드의 공유 코드를 새 영웅으로
    local n = Hero.fromCode(love.system.getClipboardText(), function(x) return love.data.decode('string', 'base64', x) end)
    if not n then UI.toast('클립보드에 영웅 코드(OBH1.…)가 없습니다'); return end
    n.name = G.keepGlyphs(n.name) -- 글꼴에 없는 글자는 빼고 받는다
    if n.name == '' then n.name = '이름 없음' end
    local list = heroes()
    list[#list + 1] = n
    editing, sheet, scroll = n.id, n.spr[1], 0
    commit(n)
    UI.toast('불러왔습니다: ' .. n.name)
  elseif a == 'hEdit' then editing = v; local x = cur(); sheet, scroll = x and x.spr[1] or sheet, 0
  elseif a == 'toSand' or a == 'hUse' then
    love.keyboard.setTextInput(false)
    Game = require 'ui.prep'
    Game.startSandbox(a == 'hUse' and h and h.id or nil)
  elseif not h then return
  elseif a == 'hCode' then
    love.system.setClipboardText(Hero.shareCode(h, function(x) return love.data.encode('string', 'base64', x) end))
    UI.toast('영웅 코드를 복사했습니다. 붙여 넣어 나누세요')
  elseif a == 'hDup' then
    local c = {}
    for k, x in pairs(h) do c[k] = x end
    c.id = Hero.newHero().id
    c.name = h.name .. ' 2'
    local list = heroes()
    list[#list + 1] = c
    editing = c.id
    commit(c)
  elseif a == 'hDel' then
    if delArm == h.id then
      local list = {}
      for _, x in ipairs(heroes()) do if x.id ~= h.id then list[#list + 1] = x end end
      Profile.get().heroes = list
      editing = list[1] and list[1].id or nil
      delArm = nil
      H.register(); Profile.save()
    else delArm = h.id end
  elseif a == 'hTrait' then
    local t, out, had = v, {}, false
    for _, x in ipairs(h.traits) do if x == t then had = true else out[#out + 1] = x end end
    if not had then out[#out + 1] = t; while #out > 2 do table.remove(out, 1) end end
    h.traits = out
    commit(h)
  elseif a == 'hSkill' then h.skill = cycle(skillList(), h.skill, v); commit(h)
  elseif a == 'hPassive' then h.passive = cycle(Hero.PASSIVE_IDS, h.passive, v); commit(h)
  elseif a == 'hSheet' then sheet, scroll = v, 0
  elseif a == 'hSpr' then h.spr = { sheet, v[1], v[2] }; commit(h)
  end
end

-- 슬라이더: 누른 곳·끄는 곳의 값으로 (LIMITS의 간격에 맞춘다). BAR[능력치] = { 막대 x, 넓이 } (그릴 때 적는다)
local BAR = {}
local function slideTo(k, mx)
  local h = cur()
  if not h or not BAR[k] then return end
  local lim = Hero.LIMITS[k]
  local p = max(0, min(1, (mx - BAR[k][1]) / BAR[k][2]))
  local v = lim[1] + p * (lim[2] - lim[1])
  h[k] = lim[1] + floor((v - lim[1]) / lim[3] + 0.5) * lim[3]
  commit(h)
end

function H.textinput(t)
  local h = cur()
  if not focus or not h then return end
  local ok, dropped = G.keepGlyphs(t)
  if dropped > 0 then UI.toast('이 글자는 쓸 수 없습니다 (글꼴에 없음)') end
  local name = h.name .. ok
  if utf8.len(name) and utf8.len(name) <= 12 then h.name = name; commit(h) end
  comp = ''
end
function H.textedited(t) comp = t or '' end -- 한글 조합 중인 글자
function H.keypressed(k)
  local h = cur()
  if focus and h and k == 'backspace' then
    local n = utf8.len(h.name)
    if n and n > 0 then
      h.name = h.name:sub(1, utf8.offset(h.name, n) - 1)
      if h.name ~= '' then commit(h) end -- 빈 이름은 정리가 기본 이름으로 바꾸므로 입력 중에는 두다가 떼면 정리
    end
  elseif focus and (k == 'return' or k == 'kpenter') then setFocus(false) end
end
function H.wheelmoved(_, y) scroll = max(0, scroll - (y > 0 and 1 or y < 0 and -1 or 0)) end

function H.update(dt)
  UI.updateToasts(dt)
  Sound.update(dt)
  if slide and UI.down then slideTo(slide, UI.mx) elseif not UI.down then slide = nil end
end

local function chip(key, x, y, w, label, on, act, arg, col)
  local hov = UI.isHover(key)
  G.color(on and '#30346d' or '#140c1c', on and 1 or 0.75); lg.rectangle('fill', x, y, w, 22)
  G.color(on and (col or GOLD) or (hov and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, 21)
  G.txt(label, x + w / 2, y + 11, 12, on and (col or GOLD) or (hov and TXT or DIM), 1, { bold = on })
  UI.hit({ x = x, y = y, w = w, h = 22, act = act, arg = arg, key = key })
  return w + 4
end

local function list(m)
  local x, y = 12, 70
  UI.button('hNew', x, y, 180, '+ 새 영웅', { red = true })
  y = y + 34
  UI.button('hImport', x, y, 180, '코드로 불러오기')
  y = y + 38
  if #m.heroes == 0 then G.para('아직 없습니다.', x + 4, y, 172, 12, DIM, 1) end
  for _, h in ipairs(m.heroes) do
    if y > VH - 44 then break end
    local on = h.id == editing
    local key = 'hEdit:' .. h.id
    G.color(on and '#30346d' or '#140c1c', on and 1 or 0.7); lg.rectangle('fill', x, y, 180, 40)
    G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, 179, 39)
    lg.setColor(1, 1, 1); Spr.drawCell(h.spr[1], h.spr[2], h.spr[3], x + 4, y + 4, 2)
    G.txt(G.fit(h.name, 76), x + 42, y + 20, 12, on and GOLD or TXT, 1, { align = 'left' })
    local t = U.UNIT[h.id]
    if t then local _, grade = Hero.powerGrade(t); G.txt(grade, x + 172, y + 20, 12, DIM, 1, { align = 'right' }) end
    UI.hit({ x = x, y = y, w = 180, h = 40, act = 'hEdit', arg = h.id, key = key })
    y = y + 44
  end
end

local function editor(h)
  local t = U.UNIT[h.id]
  local x0, y, W = 208, 70, 412
  -- 미리보기
  local src = srcOf(h.skill)
  local p = Hero.PASSIVES[h.passive]
  local sd = src and (src.skillName .. ' (마나 ' .. floor(h.mana) .. ') — ' .. Hero.skillDesc(src)) or '스킬 없음 (기본 공격만)'
  sd = sd .. ((h.passive ~= 'none' and p) and ('  ·  ' .. p.name .. ': ' .. p.desc) or '')
  local bh = math.max(140, 94 + G.paraH(sd, W - 24, 12, { lead = 14 }) + 6) -- 스킬 설명이 길면 상자를 늘린다
  G.color('#140c1c', 0.75); lg.rectangle('fill', x0, y, W, bh)
  lg.setColor(1, 1, 1); Spr.drawCell(h.spr[1], h.spr[2], h.spr[3], x0 + 12, y + 14, 4)
  local tx = x0 + 88
  G.txt(G.fit(h.name, W - 96, 18), tx, y + 14, 18, GOLD, 1, { align = 'left' })
  local cx = tx
  for _, tr in ipairs(h.traits) do
    local d = T.TRAITS[tr]
    lg.setColor(1, 1, 1); Spr.icon(tr, cx + 8, y + 36, 16)
    cx = cx + 20 + G.txt(d.name, cx + 18, y + 36, 12, d.color, 1, { align = 'left' }) + 6
  end
  if #h.traits == 0 then G.txt('특성 없음', tx, y + 36, 12, DIM, 1, { align = 'left', bold = false }) end
  -- 능력치 두 줄 + 전투력 한 줄 (전투력을 방어·치명 뒤에 이으면 상자 오른끝을 넘는다)
  G.txt(('체력 %s · 공격 %s · 공속 %.2f · 사거리 %d'):format(fmt(h.hp), fmt(h.atk), h.as, h.range), tx, y + 54, 12, DIM, 1, { align = 'left', bold = false })
  G.txt(('방어 %d · 치명 %d%%'):format(h.armor, floor(h.crit * 100 + 0.5)), tx, y + 68, 12, DIM, 1, { align = 'left', bold = false })
  if t then
    local gx, grade = Hero.powerGrade(t)
    G.txt(G.fit(('전투력 %s (3골드 평균의 %s배)'):format(grade, gx < 10 and ('%.1f'):format(gx) or tostring(floor(gx + 0.5))), x0 + W - 12 - tx), tx, y + 82, 12, GOLD, 1, { align = 'left' })
  end
  G.para(sd, x0 + 12, y + 94, W - 24, 12, TXT, 1, { lead = 14, bold = false })
  y = y + bh + 8
  -- 이름
  G.txt('이름', x0, y + 14, 12, DIM, 1, { align = 'left' })
  local fx, fw = x0 + 56, 220
  G.color('#140c1c', 0.95); lg.rectangle('fill', fx, y, fw, 28)
  G.color(focus and GOLD or '#597dce'); lg.rectangle('line', fx + 0.5, y + 0.5, fw - 1, 27)
  local caret = focus and (floor(love.timer.getTime() * 2) % 2 == 0 and '_' or ' ') or ''
  G.txt(h.name .. comp .. caret, fx + 8, y + 14, 12, TXT, 1, { align = 'left' })
  UI.hit({ x = fx, y = y, w = fw, h = 28, act = 'field', key = 'field' })
  G.txt('눌러서 입력 · 12자까지', fx + fw + 8, y + 14, 12, DIM, 1, { align = 'left', bold = false })
  y = y + 36
  -- 특성 (2개까지)
  G.txt('특성', x0, y + 11, 12, DIM, 1, { align = 'left' })
  local cx2, cy2 = x0 + 56, y
  for _, tr in ipairs(T.TRAIT_IDS) do if not T.TRAITS[tr].unique then -- 5골드 고유 특성은 그 유닛 것이라 뺀다
    local d = T.TRAITS[tr]
    local on = false
    for _, x in ipairs(h.traits) do if x == tr then on = true end end
    local w = G.tw(d.name, true) + 18
    if cx2 + w > x0 + W then cx2, cy2 = x0 + 56, cy2 + 26 end
    cx2 = cx2 + chip('hTrait:' .. tr, cx2, cy2, w, d.name, on, 'hTrait', tr, d.color)
  end end
  y = cy2 + 32
  -- 능력치: 2열
  for i, st in ipairs(STATS) do
    local k = st[1]
    local lim = Hero.LIMITS[k]
    local cx3, yy = x0 + ((i - 1) % 2) * 210, y + floor((i - 1) / 2) * 22
    G.txt(st[2], cx3, yy + 8, 12, DIM, 1, { align = 'left' })
    local bx, bw = cx3 + 60, 84
    BAR[k] = { bx, bw }
    local pp = (h[k] - lim[1]) / (lim[2] - lim[1])
    G.color('#30346d'); lg.rectangle('fill', bx, yy + 4, bw, 8) -- 빈 부분이 배경과 구분되게
    G.color('#597dce'); lg.rectangle('fill', bx, yy + 4, floor(bw * pp + 0.5), 8)
    G.color(GOLD); lg.rectangle('fill', bx + floor(bw * pp + 0.5) - 2, yy, 4, 16)
    G.txt(st[3](h[k]), bx + bw + 6, yy + 8, 12, TXT, 1, { align = 'left' })
    UI.hit({ x = bx - 4, y = yy - 2, w = bw + 8, h = 20, act = 'slide', arg = k, key = 'slide:' .. k })
  end
  y = y + 4 * 22 + 8
  -- 스킬 · 패시브 (◀ ▶로 넘긴다)
  local function picker(label, key, text)
    G.txt(label, x0, y + 11, 12, DIM, 1, { align = 'left' })
    UI.button(key .. '-', x0 + 56, y - 3, 28, '◀', { act = key, arg = -1 })
    G.txt(G.fit(text, W - 136), x0 + 92, y + 11, 12, TXT, 1, { align = 'left' })
    UI.button(key .. '+', x0 + W - 28, y - 3, 28, '▶', { act = key, arg = 1 })
    y = y + 30
  end
  picker('스킬', 'hSkill', src and (src.skillName .. ' — ' .. src.name) or '없음')
  picker('패시브', 'hPassive', p and p.name or '없음')
  UI.button('hUse', x0, y + 4, 160, '샌드박스에서 쓰기', { red = true })
  UI.button('hDup', x0 + 166, y + 4, 66, '복제')
  UI.button('hCode', x0 + 238, y + 4, 92, '코드 복사')
  UI.button('hDel', x0 + 336, y + 4, W - 336, delArm == h.id and '한 번 더 누르면 삭제' or '삭제', { red = delArm == h.id })
end

local function sprites(h)
  local x0, y = 636, 70
  G.txt('외형', x0, y + 8, 12, GOLD, 1, { align = 'left' })
  G.txt('휠로 넘기기', x0 + 34, y + 8, 12, DIM, 1, { align = 'left', bold = false })
  y = y + 22
  local cx = x0
  for _, s in ipairs(SHEETS) do
    local w = G.tw(s[2], true) + 14
    if cx + w > VW - 8 then cx, y = x0, y + 26 end
    cx = cx + chip('hSheet:' .. s[1], cx, y, w, s[2], sheet == s[1], 'hSheet', s[1])
  end
  y = y + 30
  local cells = CELLS[sheet]
  local cs, cols = 38, 8
  local rows = floor((VH - 8 - y) / cs)
  local maxScroll = max(0, math.ceil(#cells / cols) - rows)
  scroll = min(scroll, maxScroll)
  for i = scroll * cols + 1, min(#cells, (scroll + rows) * cols) do
    local c = cells[i]
    local k = i - 1 - scroll * cols
    local x, yy = x0 + (k % cols) * cs, y + floor(k / cols) * cs
    local on = h.spr[1] == sheet and h.spr[2] == c[1] and h.spr[3] == c[2]
    local key = 'hSpr:' .. c[1] .. ':' .. c[2]
    G.color(on and '#30346d' or '#4e4a4e', on and 1 or 0.55); lg.rectangle('fill', x, yy, cs - 4, cs - 4) -- 어두운 외형이 묻히지 않게 회색 바탕
    G.color(on and GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, yy + 0.5, cs - 5, cs - 5)
    lg.setColor(1, 1, 1); Spr.drawCell(sheet, c[1], c[2], x + 1, yy + 1, 2)
    UI.hit({ x = x, y = yy, w = cs - 4, h = cs - 4, act = 'hSpr', arg = c, key = key })
  end
end

function H.draw()
  UI.begin()
  local m = Profile.get()
  Page.backdrop()
  Page.header('나만의 영웅', { { '샌드박스 전용', GOLD } })
  UI.button('toSand', VW - 260, 8, 130, '샌드박스로')
  list(m)
  local h = cur()
  if h then
    editor(h)
    sprites(h)
  else
    G.txt('영웅을 만들어 보세요', 420, 120, 18, GOLD, 1)
    G.para(('외형을 고르고, 특성 2개와 능력치 8개를 정한 뒤, 게임 속 스킬 %d종과 패시브 %d종을 섞습니다. 만든 영웅은 샌드박스에서만 쓸 수 있습니다. 원정 상점·보상에는 나오지 않습니다.'):format(#Hero.SKILL_SRC, #Hero.PASSIVE_IDS - 1),
      260, 150, 320, 12, TXT, 1, { align = 'center', lead = 16 })
  end
  UI.drawToasts(VW - 4, 64)
  Page.tips(m)
end

Page.input(H)
-- 슬라이더는 누르는 순간부터 끄는 동안 값을 바꾼다 (Page.input의 누름은 뗄 때 처리하므로 따로)
local pressed = H.mousepressed
function H.mousepressed(x, y, b)
  pressed(x, y, b)
  local r = UI.at(x, y)
  if b == 1 and r and r.act == 'slide' then slide = r.arg; slideTo(slide, x) end
end
local act0 = H.act
function H.act(r) if r.act == 'slide' then return end return act0(r) end

return H
