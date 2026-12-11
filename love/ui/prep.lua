-- 원정 화면: 준비(상점·보드·대기석·끌어 놓기·설명창·시너지·증강체·아이템)와 창(사령관·증강체·전리품·갈림길·상인·휴식·사건·결과·원정 끝),
-- 전투(ui/arena.lua). src/ui/app.ts의 runScreen·modal·act·끌어 놓기를 옮겼다. 규칙은 전부 core/run.lua를 부른다.
-- 화면 640×360: 위 띠 26 · 가운데 보드(칸 46) · 왼쪽 시너지 · 오른쪽 증강체·아이템 · 아래 대기석 8칸 · 상점.
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local UI = require 'ui.ui'
local Tip = require 'ui.tip'
local Spr = require 'ui.sprites'
local Sound = require 'ui.sound'
local Arena = require 'ui.arena'
local R = require 'core.run'
local Meta = require 'core.meta'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local I = require 'core.data.items'
local T = require 'core.data.traits'
local EN = require 'core.data.enemies'
local C = require 'core.data.commanders'
local H = require 'core.data.heat'
local EV = require 'core.data.events'
local floor, min, max, sin = math.floor, math.min, math.max, math.sin

local P = {}
local VW, VH = 640, 360
local TXT, DIM, GOLD, GOOD, BAD, SKY = '#deeed6', '#8595a1', '#dad45e', '#6daa2c', '#d04648', '#6dc2ca'
local RAR_C = Tip.RAR_C
local stars = Tip.stars
local cardName, eventOpen

-- 배치
local TOP = 26
local CP = 46                         -- 보드 칸
local BX, BY = 116, 30                -- 아군 칸 왼쪽 위 (3열 × 4행)
local GAP = 132
local EX = BX + 3 * CP + GAP          -- 적 칸
local BENCH_X, BENCH_Y = 116, 216
local SHOP_Y = 266
local COL_X, COL_W = 466, 170         -- 상점 오른쪽 단추 줄
local FIELD = { x = 0, y = 40, w = 640, h = 290, s = 64 } -- 전투 화면

-- 상태
local meta, run, battle, arena, battleSyn
local sel = {}
local press, drag
local showSummary, earned = false, 0
local picking               -- { key, t, apply }
local cuts = {}             -- 공명 컷인 차례 { r, isNew, t }
local anims, ghosts, synUp = {}, {}, {}
local tokPos = {}           -- 유닛 id → 지난 프레임 화면 위치 (승급 연출)
local clock = 0
local drawnModal, drawnBattle = 'none', false -- 지난 프레임에 그린 창 종류·전투 여부 (영역이 그 화면 것)

-- ── 그림 도우미
local imgs = {}
local function image(p)
  if imgs[p] == nil then
    imgs[p] = love.filesystem.getInfo(p) and lg.newImage(p) or false
    if imgs[p] then imgs[p]:setFilter('nearest', 'nearest') end
  end
  return imgs[p] or nil
end
local function zoneOf(s)
  local boss = s.wave.kind == 'boss'
  for _, sp in ipairs(s.wave.spawns) do if EN.ENEMIES[sp.tpl] and EN.ENEMIES[sp.tpl].boss then boss = true end end
  return boss and 3 or s.round <= 5 and 0 or s.round <= 10 and 1 or 2
end
local function bgmOf(s, zone)
  if zone == 3 then return 'boss' end
  if s.wave.kind == 'elite' then return 'elite' end
  return ({ [0] = 'battle_forest', 'battle_ruins', 'battle_abyss' })[zone]
end
local function frameOf(id) return floor(clock * 2.2 + id * 0.37) % 2 end
local function sprSize(id) local c = Spr.cell(id); return c > 16 and c or 48 end
local function white(a) lg.setColor(1, 1, 1, a or 1) end
local function txt(s, x, y, col, o) return G.txt(s, x, y, 12, col or TXT, 1, o) end
local function ltxt(s, x, y, col, bold) return G.txt(s, x, y, 12, col or TXT, 1, { align = 'left', bold = bold ~= false }) end

-- ── 창 종류 (app.ts modal과 같은 순서)
local function modalKind(s)
  if battle or not s then return nil end
  if showSummary and s.last then return 'summary' end
  if s.over then return 'end' end
  local q = s.queue[1]
  if q == 'commander' then return 'cmd' end
  if q == 'path' then return 'path' end
  if q == 'room' then return 'room' end
  if R.isAugQ(q) then return 'aug' end
  if q == 'reward' then return 'reward' end
end
P.modalKind = function() return modalKind(run) end
P.busy = function() return picking ~= nil end
P.cutting = function() return #cuts > 0 end

eventOpen = function() return modalKind(run) == 'room' and run.room and run.room.kind == 'event' end

local function prepBgm()
  local k = run.room and run.room.kind
  Sound.bgm((k and R.includes(R.PEACE, k) and #run.wave.spawns == 0) and 'peace' or 'prep')
end

-- ── 시작
function P.start(seed)
  meta = meta or Meta.default()
  run = R.newRun(meta, seed)
  battle, arena, sel, showSummary, picking, cuts = nil, nil, {}, false, nil, {}
  anims, ghosts, synUp = {}, {}, {}
  UI.toasts = {}
  prepBgm()
end
function P.state() return run, meta, battle end

-- ── 연출: 행동 전후를 견줘 승급·등장·시너지 상승을 보여 준다
local function snapshot()
  local units, syn = {}, {}
  for _, u in ipairs(run.units) do units[u.id] = { star = u.star, tpl = u.tpl, pos = tokPos[u.id] } end
  for _, s in ipairs(R.synergies(run)) do syn[s.id] = s.tier end
  return { units = units, syn = syn }
end
local function animateDiff(before)
  local now = {}
  for _, u in ipairs(run.units) do now[u.id] = u end
  local gone = {}
  for id, v in pairs(before.units) do if not now[id] then gone[#gone + 1] = v end end
  local merged = false
  for id, u in pairs(now) do
    local old = before.units[id]
    local fed = {}
    for _, g in ipairs(gone) do if g.tpl == u.tpl and g.star < u.star then fed[#fed + 1] = g end end
    if (old and u.star > old.star) or (not old and #fed > 0) then
      anims[id] = { k = 'merge', t = 0 }
      for _, g in ipairs(fed) do if g.pos then ghosts[#ghosts + 1] = { tpl = g.tpl, x = g.pos[1], y = g.pos[2], to = id, t = 0 } end end
      merged = true
    elseif not old then anims[id] = { k = 'appear', t = 0 } end
  end
  if merged then Sound.sfx('merge') end
  for _, s in ipairs(R.synergies(run)) do if s.tier > (before.syn[s.id] or 0) then synUp[s.id] = 0 end end
end

-- 숨은 아이템을 처음 손에 넣으면 도감에 기록
local function discover(ids)
  for _, id in ipairs(ids) do
    if I.ITEM[id] and I.ITEM[id].tier and not R.includes(meta.seen, id) then
      meta.seen[#meta.seen + 1] = id
      UI.toast('새로 발견! ' .. I.ITEM[id].name, true, id)
    end
  end
end
local function celebrate(fresh)
  for _, id in ipairs(fresh or {}) do
    local isNew = not R.includes(meta.found, id)
    if isNew then meta.found[#meta.found + 1] = id; run.stats.fresh = run.stats.fresh + 1 end
    cuts[#cuts + 1] = { r = Tip.resOf(id), isNew = isNew, t = 0 }
    Sound.sfx('augment')
  end
end

local function after(before)
  for _, n in ipairs(run.notes) do
    UI.toast(n)
    if n:find('지휘 레벨') then Sound.sfx('levelup') end
  end
  run.notes = {}
  if before then animateDiff(before) end
  if not battle then prepBgm() end
end
local function err(e) if e then UI.toast(e); Sound.sfx('click') end return e end

-- ── 전투
local function startBattle()
  if not run or battle or run.over or #run.queue > 0 or #R.boardOf(run) == 0 or #run.wave.spawns == 0 then return end
  battle = R.buildBattle(run)
  sel = {}
  local zone = zoneOf(run)
  local res = {}
  for _, x in ipairs(R.activeRes(run)) do res[#res + 1] = { id = x.id, name = x.name, ids = { x.pair[1], x.pair[2], x.id } } end
  battleSyn = R.synergies(run)
  arena = Arena.new(battle, { zone = zone, res = res, x = FIELD.x, y = FIELD.y, w = FIELD.w, h = FIELD.h, s = FIELD.s,
    bg = image(('assets/bg/zone%d.png'):format(zone)), sfx = function(n) if not P.quiet then Sound.sfx(n) end end })
  Sound.bgm(bgmOf(run, zone))
end
local function finishBattle()
  R.endBattle(run, battle)
  battle, arena = nil, nil
  showSummary = true
  if run.over then earned = Meta.settle(meta, run) end
  after()
end

-- ── 행동
local function swapWith(a, b)
  if a == b then return nil end
  local ua, ub = R.unitById(run, a), R.unitById(run, b)
  if not ua or not ub then return nil end
  if ub.pos ~= nil then return R.move(run, a, ub.pos) end
  if ua.pos ~= nil then return R.move(run, b, ua.pos) end
  return nil
end
local function sellUnit(id)
  local v = R.sell(run, id)
  if v > 0 then UI.toast('+' .. v .. ' 골드', false, 'coin'); Sound.sfx('sell') end
  sel = {}
end

local function choose(key, apply)
  if picking then return end
  picking = { key = key, t = 0, apply = apply }
  Sound.sfx('click')
end

function P.act(r)
  local a, v = r.act, r.arg
  local s = run
  if not s then return end
  if a == 'speed' then meta.speed = v; Sound.sfx('click'); return end
  if a == 'skip' then if arena then arena:skip() end return end
  if battle then return end
  local before = snapshot()
  if a == 'fight' then startBattle(); return
  elseif a == 'continue' then showSummary = false
  elseif a == 'endless' then R.goEndless(s); showSummary = false
  elseif a == 'new' then P.start(); return
  elseif a == 'buy' then if not err(R.buy(s, v)) then Sound.sfx('coin') end
  elseif a == 'reroll' then if not err(R.reroll(s)) then Sound.sfx('reroll') end
  elseif a == 'buyXp' then if not err(R.buyXp(s)) then Sound.sfx('coin') end
  elseif a == 'useCmd' then if not err(R.useCmd(s)) then Sound.sfx('reroll') end
  elseif a == 'leave' then R.leaveRoom(s); Sound.sfx('click')
  elseif a == 'sell' then if sel.unit then sellUnit(sel.unit) end
  elseif a == 'item' then sel = sel.item == v and {} or { item = v }; Sound.sfx('click')
  elseif a == 'unit' then
    if sel.item then
      if not err(R.equip(s, sel.item, v)) then Sound.sfx('place') end
      sel = {}
    elseif sel.unit and sel.unit ~= v then
      if not err(swapWith(sel.unit, v)) then Sound.sfx('place') end
      sel = {}
    else sel = sel.unit == v and {} or { unit = v }; Sound.sfx('click') end
  elseif a == 'cell' then
    if sel.unit then if not err(R.move(s, sel.unit, v)) then Sound.sfx('place') end end
    sel = {}
  elseif a == 'bench' then
    if sel.unit then if not err(R.move(s, sel.unit, nil)) then Sound.sfx('place') end end
    sel = {}
  elseif a == 'pickCmd' then return choose(r.key, function() R.pickCmd(s, v) end)
  elseif a == 'pickPath' then return choose(r.key, function() R.pickPath(s, v) end)
  elseif a == 'pickAug' then return choose(r.key, function() Sound.sfx('augment'); celebrate(R.pickAug(s, v)) end)
  elseif a == 'pickReward' then
    return choose(r.key, function()
      local rw = s.rewardChoices[v]
      R.pickReward(s, v)
      if rw and rw.kind == 'item' then discover(rw.ids) end
    end)
  elseif a == 'rerollAug' then R.rerollAugs(s); Sound.sfx('reroll')
  elseif a == 'buyOffer' then
    if not err(R.buyOffer(s, v)) then Sound.sfx('coin'); local f = s.newRes; s.newRes = {}; celebrate(f) end
  elseif a == 'leaveShop' then R.leaveShop(s); Sound.sfx('click')
  elseif a == 'rest' then if not err(R.rest(s, v)) then Sound.sfx('levelup') end
  elseif a == 'eventPick' then
    local n0 = #s.items
    if not err(R.eventPick(s, v)) then
      local got = {}
      for i = n0 + 1, #s.items do got[#got + 1] = s.items[i] end
      discover(got)
      Sound.sfx('click')
    end
  end
  after(before)
end

local function drop(d, x, y)
  local t = UI.at(x, y, function(r) return r.drop end)
  local before = snapshot()
  local e
  if d[1] == 'item' then
    if t and t.drop == 'unit' then e = R.equip(run, d[2], t.arg); if not e then Sound.sfx('place') end end
  elseif t then
    if t.drop == 'sell' then sellUnit(d[2])
    elseif t.drop == 'unit' then e = swapWith(d[2], t.arg); if not e then Sound.sfx('place') end
    elseif t.drop == 'cell' then e = R.move(run, d[2], t.arg); if not e then Sound.sfx('place') end
    elseif t.drop == 'bench' then e = R.move(run, d[2], nil); if not e then Sound.sfx('place') end end
  end
  sel = {}
  err(e)
  after(before)
end

-- ── 입력 (좌표는 가상 화면 640×360)
function P.mousemoved(x, y)
  UI.mx, UI.my = x, y
  if press and not drag and press.r and press.r.drag and not battle and not modalKind(run) and not picking then
    if (x - press.x) ^ 2 + (y - press.y) ^ 2 > 16 then drag = press.r.drag; sel = {} end
  end
end
function P.mousepressed(x, y, b)
  UI.mx, UI.my = x, y
  if b == 2 then sel = {}; return end
  if b ~= 1 then return end
  UI.down = true
  if #cuts > 0 then table.remove(cuts, 1); return end
  if picking then return end
  -- 지난 프레임에 그린 창과 지금 창이 다르면 (막 닫힌 창의 카드가 아직 영역에 남아 있다) 이 누름은 버린다
  if drawnModal ~= (modalKind(run) or 'none') or (battle ~= nil) ~= drawnBattle then return end
  press = { x = x, y = y, r = UI.at(x, y) }
end
function P.mousereleased(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = false
  local p, d = press, drag
  press, drag = nil, nil
  if d then return drop(d, x, y) end
  if not p then return end
  if not p.r then sel = {}; return end
  local r = UI.at(x, y)
  if r and r.key == p.r.key and p.r.act then P.act(p.r) end
end
function P.keypressed(k)
  if not run then return end
  if battle then
    if k == 's' then P.act({ act = 'skip' })
    elseif k == '1' or k == '2' or k == '4' then meta.speed = tonumber(k) end
    return
  end
  if #cuts > 0 then table.remove(cuts, 1); return end
  if picking then return end
  local m = modalKind(run)
  if k == 'space' then
    if m == 'summary' then P.act({ act = 'continue' })
    elseif not m then P.act({ act = #run.wave.spawns > 0 and 'fight' or 'leave' }) end
  elseif k == 'd' and not m then P.act({ act = 'reroll' })
  elseif k == 'f' and not m then P.act({ act = 'buyXp' })
  elseif k == 'e' and not m then
    local h = UI.hovered
    local id = (h and h.act == 'unit' and h.arg) or sel.unit
    if id then local before = snapshot(); sellUnit(id); after(before) end
  elseif k == 'escape' then sel = {} end
end

-- ── 시간
function P.update(dt)
  if not run then return end
  clock = clock + dt
  if not eventOpen() then UI.updateToasts(dt) end
  if arena then
    arena:update(dt, meta.speed)
    if arena.finished then finishBattle() end
  end
  if picking then
    picking.t = picking.t + dt
    if picking.t >= 0.43 then
      local p = picking
      picking = nil
      local before = snapshot()
      p.apply()
      after(before)
    end
  end
  if cuts[1] then
    cuts[1].t = cuts[1].t + dt
    if cuts[1].t > 3.4 then table.remove(cuts, 1) end
  end
  for id, a in pairs(anims) do a.t = a.t + dt; if a.t > 0.5 then anims[id] = nil end end
  for i = #ghosts, 1, -1 do ghosts[i].t = ghosts[i].t + dt; if ghosts[i].t > 0.32 then table.remove(ghosts, i) end end
  for id, t in pairs(synUp) do synUp[id] = t + dt; if synUp[id] > 0.8 then synUp[id] = nil end end
end

-- ───────────────────────── 준비 화면 그리기
local function backdrop(dim)
  white()
  local bg = image(('assets/bg/zone%d.png'):format(zoneOf(run)))
  if bg then lg.draw(bg, floor(VW / 2 - bg:getWidth() / 2), floor(VH / 2 - bg:getHeight() / 2)) end
  G.color('#140c1c', dim); lg.rectangle('fill', 0, 0, VW, VH)
end

-- 위 띠: 라운드·적·다음 정예·사령관·위험도 | 생명·골드·배치
local function topBar(s)
  K.nine('tooltip', 0, 0, VW, TOP, 12, 6)
  local x, cy = 8, 13
  local function pill(label, col, icon, tip, w0)
    local x0 = x
    if icon then white(); Spr.icon(icon, x + 8, cy, 16); x = x + 18 end
    x = x + ltxt(label, x, cy, col) + 10
    if tip then UI.hit({ x = x0 - 2, y = 2, w = x - x0 - 6, h = TOP - 4, tip = tip, key = 'tip:' .. tip[1] }) end
  end
  if s.daily then pill('일일', GOLD, nil, { 'z' }) end
  pill(s.endless and ('무한 %dR'):format(s.round) or ('R%d/%d'):format(s.round, R.MAX_ROUND), s.endless and BAD or TXT, nil, { 'z' })
  local wk = s.wave.kind
  pill(G.fit(s.wave.label, 150), wk == 'normal' and TXT or GOLD, wk == 'normal' and 'wave' or wk)
  -- 다음 정예·보스
  local el = s.elites or {}
  local nr
  for r in pairs(el) do if r > s.round and (not nr or r < nr) then nr = r end end
  if nr then
    local id = el[nr]
    white()
    Spr.draw(id, 0, x + 11, cy + 11, 24, Spr.flipFor(id, 1))
    local x0 = x
    x = x + 25
    x = x + ltxt(nr .. 'R ' .. EN.ENEMIES[id].name, x, cy, id == 'boss' and BAD or GOLD) + 10
    UI.hit({ x = x0, y = 2, w = x - x0 - 6, h = TOP - 4, tip = { 'x', nr }, key = 'tip:x' })
  end
  -- 사령관
  if s.cmd then
    local c = C.CMD[s.cmd]
    if c.active then
      local off = s.cmdUsed or s.gold < c.active.cost or #s.queue > 0
      local label = c.active.label .. (s.cmdUsed and ' 사용함' or (' ' .. c.active.cost .. '골드'))
      local w = G.bold:getWidth(label) + 28
      UI.button('useCmd', x, -1, w, label, { off = off, tip = { 'c' } })
      x = x + w + 6
    else pill(c.name, SKY, nil, { 'c' }) end
  end
  local heat = H.heatOf(s.heat)
  if heat > 0 then pill('위험도 ' .. heat, BAD, 'elite', { 'h' }) end
  -- 오른쪽부터
  local rx = VW - 8
  local board, slots = #R.boardOf(s), R.slotsOf(s)
  local bt = board .. '/' .. slots
  local bw = G.bold:getWidth(bt)
  ltxt(bt, rx - bw, cy, board < slots and GOLD or TXT)
  white(); Spr.icon('slot', rx - bw - 10, cy, 16)
  UI.hit({ x = rx - bw - 20, y = 2, w = bw + 22, h = TOP - 4, tip = { 'l' }, key = 'tip:l' })
  rx = rx - bw - 30
  local gt = tostring(s.gold)
  local gw = G.bold:getWidth(gt)
  ltxt(gt, rx - gw, cy, GOLD)
  white(); Spr.icon('coin', rx - gw - 10, cy, 16)
  rx = rx - gw - 28
  for i = s.maxLives, 1, -1 do
    white(); Spr.icon(i <= s.lives and 'heart' or 'heart0', rx - 8, cy, 16)
    rx = rx - 17
  end
end

-- 왼쪽: 시너지
local function synPanel(s)
  K.panel(2, BY - 2, 110, 186)
  txt('시너지', 57, BY + 12, GOLD)
  local syn = R.synergies(s)
  if #syn == 0 then
    G.para('유닛을 배치하면 켜집니다. 같은 특성 2명·4명.', 14, BY + 26, 86, 12, DIM, 1, { lead = 13 })
    return
  end
  for i, sy in ipairs(syn) do
    if i > 8 then break end
    local d = T.TRAITS[sy.id]
    local y = BY + 22 + (i - 1) * 19
    local on = sy.tier > 0
    local up = synUp[sy.id]
    if up then lg.setBlendMode('add'); G.color(d.color, 0.35 * (1 - up / 0.8)); lg.rectangle('fill', 10, y, 94, 18); lg.setBlendMode('alpha') end
    white(on and 1 or 0.45); Spr.icon(sy.id, 20, y + 9, 16)
    ltxt(d.name, 30, y + 9, on and d.color or '#5a5a6a')
    local nxt = d.tiers[min(#d.tiers, sy.tier + 1)]
    txt((sy.crest and '+' or '') .. sy.count .. '/' .. nxt, 100, y + 9, sy.tier >= #d.tiers and GOLD or TXT, { align = 'right' })
    UI.hit({ x = 10, y = y, w = 94, h = 18, tip = { 's', sy.id }, key = 'syn:' .. sy.id })
  end
end

local function unitToken(u, x, y, w, h, side, dragging)
  local t = U.UNIT[u.tpl]
  local cx, feet = x + w / 2, y + h - 5
  local col = G.STAR_C[u.star]
  local a = anims[u.id]
  local sc = 1
  if a and a.k == 'appear' then sc = max(0.2, min(1, 1 + 2.7 * (a.t / 0.25 - 1) ^ 3 + 1.7 * (a.t / 0.25 - 1) ^ 2)) end
  if a and a.k == 'merge' then sc = 1 + 0.25 * max(0, 1 - a.t / 0.35) end
  local isSel = sel.unit == u.id
  if isSel then G.color(GOLD, 0.25 + 0.15 * sin(clock * 8)); lg.rectangle('fill', x + 2, y + 2, w - 4, h - 4) end
  if u.star == 3 then lg.setBlendMode('add'); G.color(col, 0.22 + 0.08 * sin(clock * 3)); G.radial(G.glow, cx, feet - 2, 20); lg.setBlendMode('alpha') end
  G.color(col, 0.22); lg.ellipse('fill', cx, feet, 15, 5)
  G.color(col, dragging and 0.4 or 0.9); lg.setLineWidth(u.star >= 2 and 2 or 1); lg.ellipse('line', cx, feet, 15, 5); lg.setLineWidth(1)
  if R.evoOf(u) then lg.setBlendMode('add'); G.color(GOLD, 0.25 + 0.1 * sin(clock * 4)); G.radial(G.glow, cx, feet - 20, 26); lg.setBlendMode('alpha') end
  white(dragging and 0.35 or 1)
  local bob = isSel and floor(sin(clock * 8) * 1.5 + 0.5) or 0
  Spr.draw(t.id, frameOf(u.id), cx, feet - bob, sprSize(t.id), Spr.flipFor(t.id, side), sc, sc)
  if a and a.k == 'merge' then
    lg.setBlendMode('add'); white(0.8 * max(0, 1 - a.t / 0.35))
    Spr.draw(t.id, frameOf(u.id), cx, feet, sprSize(t.id), Spr.flipFor(t.id, side), sc, sc, true)
    lg.setBlendMode('alpha')
  end
  if u.star >= 2 then G.pips(u.star, x + 6, y + 6, col, 1, dragging and 0.4 or 1) end
  for k, it in ipairs(u.items) do white(dragging and 0.4 or 1); Spr.icon(it, x + 10 + (k - 1) * 14, y + h - 9, 16) end
  tokPos[u.id] = { cx, feet - 20 }
end

local function board(s)
  local dragUnit = drag and drag[1] == 'unit'
  local dragItem = drag and drag[1] == 'item'
  local slots, n = R.slotsOf(s), #R.boardOf(s)
  -- 아군 칸
  for cell = 0, 11 do
    local c, r = floor(cell / R.ROWS), cell % R.ROWS
    local x, y = BX + c * CP, BY + r * CP
    local hov = (dragUnit or sel.unit) and UI.isHover('cell:' .. cell)
    G.color('#597dce', hov and 0.35 or (dragUnit and 0.16 or 0.08)); lg.rectangle('fill', x + 1, y + 1, CP - 2, CP - 2)
    G.color('#597dce', 0.55); lg.rectangle('line', x + 1.5, y + 1.5, CP - 3, CP - 3)
    UI.hit({ x = x, y = y, w = CP, h = CP, act = 'cell', arg = cell, drop = 'cell', key = 'cell:' .. cell })
  end
  for _, u in ipairs(s.units) do
    if u.pos ~= nil then
      local c, r = floor(u.pos / R.ROWS), u.pos % R.ROWS
      local x, y = BX + c * CP, BY + r * CP
      unitToken(u, x, y, CP, CP, 0, drag and drag[2] == u.id and dragUnit)
      if dragItem then G.color(GOLD, 0.6 + 0.3 * sin(clock * 6)); lg.rectangle('line', x + 2.5, y + 2.5, CP - 5, CP - 5) end
      UI.hit({ x = x, y = y, w = CP, h = CP, act = 'unit', arg = u.id, drop = 'unit', tip = { 'u', u.id }, drag = { 'unit', u.id }, key = 'unit:' .. u.id })
    end
  end
  -- 적 칸 (이번 적 미리 보기)
  for cell = 0, 11 do
    local c, r = floor(cell / R.ROWS), cell % R.ROWS
    G.color('#d04648', 0.06); lg.rectangle('fill', EX + c * CP + 1, BY + r * CP + 1, CP - 2, CP - 2)
    G.color('#d04648', 0.4); lg.rectangle('line', EX + c * CP + 1.5, BY + r * CP + 1.5, CP - 3, CP - 3)
  end
  local order = {}
  for i, sp in ipairs(s.wave.spawns) do order[#order + 1] = { i = i, sp = sp } end
  table.sort(order, function(a, b) return a.sp.cell % R.ROWS < b.sp.cell % R.ROWS end)
  for _, o in ipairs(order) do
    local sp = o.sp
    local t = R.tplOf(sp.tpl)
    if t then
      local c, r = floor(sp.cell / R.ROWS), sp.cell % R.ROWS
      local x, y = EX + c * CP, BY + r * CP
      local cx, feet = x + CP / 2, y + CP - 5
      local aff = sp.aff and EN.AFFIX[sp.aff]
      if aff or t.flee then lg.setBlendMode('add'); G.color(aff and aff.color or GOLD, 0.35); G.radial(G.glow, cx, feet - 18, 24); lg.setBlendMode('alpha') end
      G.color('#000000', 0.4); lg.ellipse('fill', cx, feet, 15, 5)
      white()
      Spr.draw(t.id, floor(clock * 2.2 + o.i * 0.37) % 2, cx, feet, sprSize(t.id), Spr.flipFor(t.id, 1))
      if (sp.star or 1) > 1 then G.pips(sp.star, x + CP - 6, y + 6, G.STAR_C[sp.star], -1) end
      UI.hit({ x = x, y = y, w = CP, h = CP, tip = { 'e', o.i }, key = 'enemy:' .. o.i })
    end
  end
  -- 가운데: 다음 적·조작
  local gx, gw = BX + 3 * CP + 4, GAP - 8
  local cy = BY + 4
  if #s.wave.spawns == 0 then
    G.para('전투 없는 방 — 준비를 마치면 다음으로', gx, cy, gw, 12, GOLD, 1, { align = 'center', lead = 13, bold = true })
    UI.button('leave', gx, BY + 4 * CP - 30, gw, '다음으로 ▶', { off = #s.queue > 0 })
  else
    txt('다음 적 · ' .. #s.wave.spawns .. '명', gx + gw / 2, cy + 6, DIM, { bold = false })
    if s.wave.hint then G.para(s.wave.hint, gx, cy + 18, gw, 12, GOLD, 1, { align = 'center', lead = 13 }) end
    local hint = n < slots and ('빈 칸 ' .. (slots - n) .. '개') or nil
    if hint then txt(hint, gx + gw / 2, BY + 4 * CP - 58, GOLD, { bold = false }) end
    UI.button('fight', gx, BY + 4 * CP - 46, gw, '전투 시작', { red = true, off = n == 0 })
  end
  -- 배속
  local sx = gx + gw / 2 - 57
  for i, v in ipairs({ 1, 2, 4 }) do
    local on = meta.speed == v
    local x = sx + (i - 1) * 39
    local key = 'speed:' .. v
    G.color(on and GOLD or '#30346d', on and 0.9 or 0.8); lg.rectangle('fill', x, BY + 4 * CP - 14, 36, 13)
    txt(v .. 'x', x + 18, BY + 4 * CP - 8, on and '#140c1c' or (UI.isHover(key) and TXT or DIM), { stroke = false })
    UI.hit({ x = x, y = BY + 4 * CP - 14, w = 36, h = 13, act = 'speed', arg = v, key = key })
  end
end

-- 오른쪽: 증강체·공명·아이템
local function rightPanel(s)
  local x0, y0, w = 528, BY - 2, 110
  K.panel(x0, y0, w, 234)
  local y = y0 + 14
  txt('증강체 ' .. #s.augments, x0 + w / 2, y, GOLD)
  y = y + 10
  if #s.augments == 0 then
    G.para('1라운드가 끝나면 첫 증강체를 고릅니다.', x0 + 12, y, w - 24, 12, DIM, 1, { lead = 13 })
    y = y + 40
  end
  local res = R.activeRes(s)
  if #s.augments + #res <= 5 then
    for _, id in ipairs(s.augments) do
      local a = A.AUG[id]
      white(); Spr.icon(id, x0 + 18, y + 8, 16)
      ltxt(G.fit(a.name, w - 40), x0 + 28, y + 8, RAR_C[a.rarity])
      UI.hit({ x = x0 + 8, y = y, w = w - 16, h = 16, tip = { 'a', id }, key = 'aug:' .. id })
      y = y + 17
    end
    if #res > 0 then y = y + 2 end
    for _, r in ipairs(res) do
      white(); Spr.icon(r.id, x0 + 18, y + 8, 16)
      ltxt(G.fit(r.name, w - 40), x0 + 28, y + 8, GOLD)
      UI.hit({ x = x0 + 8, y = y, w = w - 16, h = 16, tip = { 'r', r.id }, key = 'res:' .. r.id })
      y = y + 17
    end
  else
    -- 많으면 (무한 원정) 아이콘 격자, 이름은 설명창으로. 공명은 금색 테두리
    local list = {}
    for _, id in ipairs(s.augments) do list[#list + 1] = { id, { 'a', id }, 'aug:' .. id } end
    for _, r in ipairs(res) do list[#list + 1] = { r.id, { 'r', r.id }, 'res:' .. r.id, true } end
    for i, e in ipairs(list) do
      local ix, iy = x0 + 10 + ((i - 1) % 5) * 18, y + floor((i - 1) / 5) * 18
      if e[4] then G.color(GOLD, 0.7); lg.rectangle('line', ix + 0.5, iy + 0.5, 17, 17) end
      white(); Spr.icon(e[1], ix + 9, iy + 9, 16)
      UI.hit({ x = ix, y = iy, w = 18, h = 18, tip = e[2], key = e[3] })
    end
    y = y + math.ceil(#list / 5) * 18
  end
  y = y + 12
  txt('아이템', x0 + w / 2, y, GOLD)
  y = y + 10
  if #s.items == 0 then txt('없음', x0 + w / 2, y + 10, DIM, { bold = false }) end
  -- 3열 32px 칸에 다 안 들어가면 4열 24px 칸(16px 아이콘)
  local cols, cs, isz = 3, 31, 32
  if math.ceil(#s.items / 3) * 31 > y0 + 230 - y then cols, cs, isz = 4, 24, 16 end
  for i, it in ipairs(s.items) do
    local ix, iy = x0 + 9 + ((i - 1) % cols) * cs, y + floor((i - 1) / cols) * cs
    if iy + cs - 1 > y0 + 230 then break end
    local on = sel.item == i
    local dragging = drag and drag[1] == 'item' and drag[2] == i
    G.color(on and GOLD or '#30346d', on and 0.5 or 0.6); lg.rectangle('fill', ix, iy, cs - 1, cs - 1)
    white(dragging and 0.3 or 1); Spr.icon(it, ix + (cs - 1) / 2, iy + (cs - 1) / 2, isz)
    UI.hit({ x = ix, y = iy, w = cs - 1, h = cs - 1, act = 'item', arg = i, tip = { 'i', it }, drag = { 'item', i }, key = 'item:' .. i })
  end
end

local function benchRow(s)
  local bench = R.benchOf(s)
  local dragUnit = drag and drag[1] == 'unit'
  -- 왼쪽 칸: 대기석 수 또는 판매 단추
  local su = sel.unit and R.unitById(run, sel.unit)
  if su then UI.button('sell', 4, BENCH_Y + 9, 106, '판매 +' .. R.sellValue(su), { red = true })
  else
    txt('대기석', 57, BENCH_Y + 15, TXT)
    txt(#bench .. '/' .. R.BENCH, 57, BENCH_Y + 31, #bench >= R.BENCH and BAD or DIM, { bold = false })
  end
  local hov = (dragUnit or sel.unit) and UI.isHover('bench')
  G.color('#140c1c', hov and 0.75 or 0.55); lg.rectangle('fill', BENCH_X, BENCH_Y, R.BENCH * CP, CP)
  UI.hit({ x = BENCH_X, y = BENCH_Y, w = R.BENCH * CP, h = CP, act = 'bench', drop = 'bench', key = 'bench' })
  for i = 1, R.BENCH do
    local x = BENCH_X + (i - 1) * CP
    K.slot(x + 5, BENCH_Y + 9)
    local u = bench[i]
    if u then
      unitToken(u, x, BENCH_Y, CP, CP, 0, drag and drag[2] == u.id and dragUnit)
      if drag and drag[1] == 'item' then G.color(GOLD, 0.6 + 0.3 * sin(clock * 6)); lg.rectangle('line', x + 2.5, BENCH_Y + 2.5, CP - 5, CP - 5) end
      UI.hit({ x = x, y = BENCH_Y, w = CP, h = CP, act = 'unit', arg = u.id, drop = 'unit', tip = { 'u', u.id }, drag = { 'unit', u.id }, key = 'unit:' .. u.id })
    end
  end
end

-- 상점 카드 이름: 띄어쓰기를 2px로 좁혀 한 줄(64px)에, 그래도 넘치면 마지막 띄어쓰기에서 두 줄
local function words(name) local w = {}; for p in name:gmatch('%S+') do w[#w + 1] = p end return w end
local function tightW(ws) local n = 0; for _, p in ipairs(ws) do n = n + G.bold:getWidth(p) end return n + 2 * (#ws - 1) end
local function tightLine(ws, cx, y, col)
  local x = cx - tightW(ws) / 2
  for _, p in ipairs(ws) do x = x + G.txt(p, x, y, 12, col, 1, { align = 'left' }) + 2 end
end
cardName = function(name, cx, y, col)
  local ws = words(name)
  if tightW(ws) <= 64 or #ws < 2 then return tightLine(ws, cx, y, col) end
  local last = table.remove(ws)
  tightLine(ws, cx, y - 12, col)
  tightLine({ last }, cx, y, col)
end

local function shopCard(s, id, i, x, y)
  local t = U.UNIT[id]
  local key = 'buy:' .. i
  local hov = UI.isHover(key)
  local poor = s.gold < t.cost or not R.canAdd(s, id)
  local own = 0
  for _, u in ipairs(s.units) do if u.tpl == id and u.star == 1 then own = own + 1 end end
  local dy = hov and not poor and -2 or 0
  K.shopCard(t.cost, x, y + dy)
  white(poor and 0.5 or 1)
  Spr.draw(id, frameOf(i), x + 36, y + dy + 62, sprSize(id), Spr.flipFor(id, 0))
  cardName(t.name, x + 36, y + dy + 70, poor and DIM or TXT)
  for k, tr in ipairs(t.traits) do white(poor and 0.5 or 1); Spr.icon(tr, x + 36 + (k - 1.5) * 18, y + dy + 82, 16) end
  white(); Spr.icon('coin', x + 11, y + dy + 11, 16)
  ltxt(tostring(t.cost), x + 20, y + dy + 11, s.gold < t.cost and BAD or GOLD)
  if own > 0 then txt(own >= 2 and '★2!' or own .. '/3', x + 63, y + dy + 11, own >= 2 and GOOD or SKY, { align = 'right' }) end
  if own >= 2 and not poor then lg.setBlendMode('add'); G.color(GOOD, 0.12 + 0.08 * sin(clock * 5)); lg.rectangle('fill', x + 4, y + dy + 4, 64, 84); lg.setBlendMode('alpha') end
  UI.hit({ x = x, y = y, w = 72, h = 92, act = 'buy', arg = i, tip = { 't', id }, key = key })
end

local function shopRow(s)
  local dragUnit = drag and drag[1] == 'unit'
  local w = COL_X - 6
  G.color('#140c1c', 0.55); lg.rectangle('fill', 2, SHOP_Y - 2, w, 96)
  UI.hit({ x = 2, y = SHOP_Y - 2, w = w, h = 96, drop = 'sell', key = 'shop' })
  for i = 1, s.shopSize do
    local x = 6 + (i - 1) * 76
    local id = s.shop[i]
    if id then shopCard(s, id, i, x, SHOP_Y)
    else G.color('#30346d', 0.35); lg.rectangle('fill', x + 4, SHOP_Y + 4, 64, 84) end
  end
  if dragUnit then
    local u = R.unitById(run, drag[2])
    local hov = UI.isHover('shop')
    G.color('#140c1c', hov and 0.85 or 0.7); lg.rectangle('fill', 2, SHOP_Y - 2, w, 96)
    txt(u and ('여기에 놓으면 판매 +' .. R.sellValue(u) .. '골드') or '판매', w / 2, SHOP_Y + 46, hov and GOLD or TXT)
  end
  -- 오른쪽 단추 줄: 지휘 레벨·새로고침·경험치
  local L = R.levelOf(s.xp)
  local maxed = L.lv >= R.MAX_LV
  ltxt('지휘 Lv' .. L.lv, COL_X + 2, SHOP_Y + 7, SKY)
  local bx, bw = COL_X + 64, COL_W - 66
  G.color('#30346d'); lg.rectangle('fill', bx, SHOP_Y + 3, bw, 8)
  G.color(SKY); lg.rectangle('fill', bx, SHOP_Y + 3, floor(bw * (maxed and 1 or L.cur / L.need) + 0.5), 8)
  G.txt(maxed and '최대' or (L.cur .. '/' .. L.need), bx + bw / 2, SHOP_Y + 18, 12, DIM, 1, { bold = false })
  UI.hit({ x = COL_X, y = SHOP_Y, w = COL_W, h = 24, tip = { 'l' }, key = 'tip:lv' })
  local free = s.freeRerolls > 0
  UI.button('reroll', COL_X, SHOP_Y + 30, COL_W, '새로고침  ' .. (free and '무료' or R.rerollCost(s) .. '골드') .. '  D',
    { off = s.gold < R.rerollCost(s) and not free })
  UI.button('buyXp', COL_X, SHOP_Y + 62, COL_W, maxed and '지휘 레벨 최대' or ('경험치 +' .. R.BUY_XP .. '  ' .. R.BUY_XP .. '골드  F'),
    { off = maxed or s.gold < R.BUY_XP, tip = { 'l' } })
end

local function drawDrag()
  if not drag then return end
  white(0.9)
  if drag[1] == 'unit' then
    local u = R.unitById(run, drag[2])
    if u then Spr.draw(u.tpl, frameOf(u.id), UI.mx, UI.my + 22, sprSize(u.tpl), Spr.flipFor(u.tpl, 0)) end
  else
    local it = run.items[drag[2]]
    if it then Spr.icon(it, UI.mx, UI.my, 32) end
  end
end

local function drawGhosts()
  for _, g in ipairs(ghosts) do
    local to = tokPos[g.to]
    if to then
      local p = g.t / 0.32
      local e = p * p
      white(1 - p * 0.8)
      local x, y = g.x + (to[1] - g.x) * e, g.y + (to[2] - g.y) * e
      local k = 1 - 0.6 * p
      Spr.draw(g.tpl, 0, x, y + 20 * k, sprSize(g.tpl), false, k, k)
    end
  end
end

-- ───────────────────────── 창
local CW, CH = K.CARD_W, K.CARD_H

-- 카드 줄: n장을 가운데 정렬. 고르는 중이면 고른 카드는 빛나고 나머지는 가라앉는다
local function cardRow(n, y, gap)
  gap = gap or 10
  local x0 = floor(VW / 2 - (n * CW + (n - 1) * gap) / 2)
  return function(i) return x0 + (i - 1) * (CW + gap), y end
end
local function cardFx(key)
  if not picking then return 0, 1 end
  local p = min(1, picking.t / 0.43)
  if picking.key == key then return -6 * p, 1 end
  return 18 * p, 1 - p
end
local function cardHit(key, x, y, act, arg, tip)
  UI.hit({ x = x, y = y, w = CW, h = CH, act = act, arg = arg, key = key, tip = tip })
end
local function modalTitle(title, sub)
  K.banner(title, VW / 2, 2, max(240, G.bold:getWidth(title) * 2 + 80))
  if sub then
    local w = G.font:getWidth(sub) + 24
    G.color('#140c1c', 0.85); lg.rectangle('fill', VW / 2 - w / 2, 49, w, 15)
    G.txt(sub, VW / 2, 56, 12, DIM, 1, { bold = false })
  end
end
local function cardText(x, y, title, tc, desc, top)
  if top then G.txt(top, x + CW / 2, y + 18, 12, DIM, 1, { bold = false }) end
  G.txt(G.fit(title, CW - 24), x + CW / 2, y + 96, 12, tc or TXT, 1)
  if desc then G.para(desc, x + 14, y + 108, CW - 28, 12, TXT, 1, { align = 'center', lead = 12 }) end
end

local function augModal(s)
  local gold = s.queue[1] == 'goldaug'
  modalTitle(gold and '정예 조우 보상' or '증강체 선택',
    gold and '골드 등급 증강체 하나를 고르세요.' or s.pity > 0 and '역전의 기회 — 실버 등급이 거의 나오지 않습니다' or '하나를 고르세요. 빛나는 카드는 지금 가진 증강체와 공명합니다.')
  local pos = cardRow(#s.augChoices, 70, #s.augChoices > 3 and 8 or 12)
  for i, id in ipairs(s.augChoices) do
    local a = A.AUG[id]
    local x, y = pos(i)
    local key = 'pickAug:' .. id
    local dy, al = cardFx(key)
    y = y + dy
    local now, later = {}, {}
    for _, r in ipairs(A.RESONANCES) do
      if r.pair[1] == id or r.pair[2] == id then
        local o = r.pair[1] == id and r.pair[2] or r.pair[1]
        if R.includes(s.augments, o) then now[#now + 1] = r
        elseif not A.AUG[o].locked or R.includes(s.unlocked, 'a_' .. o) then later[#later + 1] = { r = r, o = o } end
      end
    end
    local hov = UI.isHover(key) or (picking and picking.key == key)
    white(al)
    K.card(a.rarity, x, y, (hov or #now > 0) and RAR_C[a.rarity], al)
    if #now > 0 then lg.setBlendMode('add'); G.color(GOLD, (0.15 + 0.1 * sin(clock * 5)) * al); lg.rectangle('fill', x + 6, y + 6, CW - 12, CH - 12); lg.setBlendMode('alpha') end
    for k, tr in ipairs(a.fit or {}) do white(al); Spr.icon(tr, k == 1 and x + 22 or x + CW - 22, y + 20, 16) end
    white(al); Spr.icon(id, x + CW / 2, y + 50, 48)
    G.txt(a.name, x + CW / 2, y + 86, 12, RAR_C[a.rarity], al)
    G.para(a.desc, x + 14, y + 98, CW - 28, 12, TXT, al, { align = 'center', lead = 12 })
    -- 공명 표시는 카드 아래
    local hy = y + CH + 4
    for _, r in ipairs(now) do
      white(al); Spr.icon(r.id, x + 10, hy + 7, 16)
      G.txt(G.fit('공명 발동! ' .. r.name, CW - 22), x + 20, hy + 7, 12, GOLD, al, { align = 'left' })
      hy = hy + 16
    end
    for _, l in ipairs(later) do
      if hy > y + CH + 36 then break end
      local known = R.includes(meta.found, l.r.id)
      white(al); Spr.icon(l.o, x + 10, hy + 7, 16)
      G.txt(G.fit(A.AUG[l.o].name .. ' → ' .. (known and l.r.name or '？？？'), CW - 22), x + 20, hy + 7, 12, DIM, al, { align = 'left', bold = false })
      hy = hy + 16
    end
    cardHit(key, x, y, 'pickAug', id, { 'a', id })
  end
  UI.button('rerollAug', VW / 2 - 70, 316, 140, '새로고침 ' .. s.augRerolls .. '회', { off = s.augRerolls <= 0 })
end

local function cmdModal(s)
  modalTitle('사령관 선택', s.daily and ('일일 도전 ' .. s.daily .. ': 오늘의 사령관이 정해져 있습니다') or '이번 원정을 이끌 사령관을 고르세요. 여덟 명 중 셋이 나옵니다.')
  local list = s.cmdChoices or {}
  local pos = cardRow(#list, 76)
  for i, id in ipairs(list) do
    local c = C.CMD[id]
    local x, y = pos(i)
    local key = 'pickCmd:' .. id
    local dy, al = cardFx(key)
    y = y + dy
    white(al)
    K.card(c.active and 2 or 1, x, y, UI.isHover(key) and GOLD, al)
    local im = Tip.portrait('cmd_' .. id)
    if im then white(al); lg.draw(im, x + CW / 2 - 32, y + 24) end
    G.txt(c.active and ('능력 · 라운드마다 ' .. c.active.cost .. '골드') or '패시브', x + CW / 2, y + 16, 12, DIM, al, { bold = false })
    G.txt(c.name, x + CW / 2, y + 98, 12, GOLD, al)
    G.para(c.desc, x + 14, y + 110, CW - 28, 12, TXT, al, { align = 'center', lead = 12 })
    cardHit(key, x, y, 'pickCmd', id)
  end
end

local DOOR = {
  fight = { ic = 'wave', name = '전투', desc = '평범한 전투. 이기면 전리품과 문 보너스.', r = 1 },
  elite = { ic = 'elite', name = '정예 조우', desc = ('적 전원 ×%s, 둘은 접두사. 이기면 골드 증강체를 하나 더 고른다.'):format(R.ELITE_ROOM), r = 2 },
  treasure = { ic = 'gold', name = '보물 창고', desc = '적 둘과 보물 고블린 셋. 도망치기 전에 잡을수록 골드.', r = 2 },
  shop = { ic = 'shop6', name = '떠돌이 상인', desc = '전투 없음. 아이템과 증강체를 골드로 판다.', r = 1 },
  rest = { ic = 'life', name = '휴식처', desc = '전투 없음. 생명 +1, 전원 단련, 지휘 경험치 중 하나.', r = 1 },
  event = { ic = 'codex', name = '사건 ?', desc = '전투 없음. 무슨 일이 기다리는지는 들어가 봐야 안다.', r = 3 },
}
local function pathModal(s)
  modalTitle('갈림길 — ' .. (s.round + 1) .. '라운드', '어느 문으로 갈까요. 전투 없는 방도 라운드 하나를 씁니다 (수입·경험치는 그대로).')
  local pos = cardRow(#s.paths, 76)
  for i, d in ipairs(s.paths) do
    local k = DOOR[d.kind]
    local x, y = pos(i)
    local key = 'pickPath:' .. i
    local dy, al = cardFx(key)
    y = y + dy
    white(al)
    K.card(k.r, x, y, UI.isHover(key) and RAR_C[k.r], al)
    G.txt(R.includes(R.PEACE, d.kind) and '전투 없음' or '전투', x + CW / 2, y + 18, 12, DIM, al, { bold = false })
    white(al); Spr.icon(k.ic, x + CW / 2, y + 56, 64)
    G.txt(k.name, x + CW / 2, y + 98, 12, GOLD, al)
    G.para(k.desc, x + 14, y + 110, CW - 28, 12, TXT, al, { align = 'center', lead = 12 })
    if d.bonus then G.para('보너스: ' .. R.bonusText(d.bonus), x + 14, y + CH - 40, CW - 28, 12, GOOD, al, { align = 'center', lead = 12, bold = true }) end
    cardHit(key, x, y, 'pickPath', i)
  end
end

local function rewardBody(s, r, x, y, al)
  if r.kind == 'unit' then
    local t = U.UNIT[r.tpl]
    local full = (r.star == 1 and not R.canAdd(s, r.tpl)) or (r.star > 1 and #R.benchOf(s) >= R.BENCH and #R.boardOf(s) >= R.slotsOf(s))
    G.txt('영입', x + CW / 2, y + 18, 12, DIM, al, { bold = false })
    white(al); Spr.draw(r.tpl, frameOf(1), x + CW / 2, y + 80, sprSize(r.tpl), Spr.flipFor(r.tpl, 0))
    G.txt(t.name, x + CW / 2, y + 92, 12, TXT, al)
    if r.star >= 2 then G.pips(r.star, x + CW / 2 - (r.star - 1) * 3, y + 104, G.STAR_C[r.star], 1, al) end
    local tx = x + CW / 2 - #t.traits * 22
    for k, tr in ipairs(t.traits) do
      white(al); Spr.icon(tr, tx + (k - 1) * 44 + 8, y + 108, 16)
      G.txt(T.TRAITS[tr].name, tx + (k - 1) * 44 + 18, y + 108, 12, T.TRAITS[tr].color, al, { align = 'left' })
    end
    G.para(t.skillName .. ' — ' .. t.skillDesc, x + 14, y + 120, CW - 28, 12, full and DIM or TXT, al, { align = 'center', lead = 12 })
    if full then G.txt('가득 차면 골드로 바뀜', x + CW / 2, y + CH - 16, 12, BAD, al) end
    return { 't', r.tpl, r.star }
  elseif r.kind == 'gold' then
    G.txt('보물', x + CW / 2, y + 18, 12, DIM, al, { bold = false })
    white(al); Spr.icon('gold', x + CW / 2, y + 56, 64)
    cardText(x, y, '+' .. r.n .. ' 골드', GOLD, '상점을 더 돌리거나 비싼 유닛을 사세요.')
  elseif r.kind == 'item' then
    local it = I.ITEM[r.ids[1]]
    local new = it.tier and not R.includes(meta.seen, r.ids[1])
    G.txt((Tip.TIER_NAME[it.tier or ''] or '장비') .. (new and ' · 처음' or ''), x + CW / 2, y + 18, 12, new and GOLD or DIM, al, { bold = false })
    local n = #r.ids
    for k, id in ipairs(r.ids) do
      white(al)
      Spr.icon(id, x + CW / 2 + (k - (n + 1) / 2) * 52, y + 56, n > 1 and 32 or 64)
    end
    local names, descs = {}, {}
    for _, id in ipairs(r.ids) do names[#names + 1] = I.ITEM[id].name; descs[#descs + 1] = I.ITEM[id].desc end
    G.txt(G.fit(table.concat(names, ' + '), CW - 20), x + CW / 2, y + 96, 12, TXT, al)
    G.para(table.concat(descs, ' / '), x + 14, y + 108, CW - 28, 12, TXT, al, { align = 'center', lead = 12 })
    return n == 1 and { 'i', r.ids[1] } or nil
  elseif r.kind == 'train' then
    G.txt('단련', x + CW / 2, y + 18, 12, DIM, al, { bold = false })
    white(al); Spr.icon('train', x + CW / 2, y + 56, 64)
    cardText(x, y, ('전원 +%d%%'):format(floor(r.n * 100 + 0.5)), GOOD, '지금 배치된 모든 유닛의 공격력·체력이 영구히 올라갑니다.')
  else
    G.txt('지휘력', x + CW / 2, y + 18, 12, DIM, al, { bold = false })
    white(al); Spr.icon('slot', x + CW / 2, y + 56, 64)
    cardText(x, y, '배치 칸 +1', SKY, '이번 원정 내내 한 명 더 내보낼 수 있습니다.')
  end
end

local FORGE = {
  relic = { '유물 모루', '유물은 다른 아이템과 합쳐지지 않는 고유 아이템입니다. 하나를 가져가세요.' },
  radiant = { '찬란한 무기고', '조합 아이템의 효과가 모두 두 배인 강화판입니다. 하나를 가져가세요.' },
}
local function rewardModal(s)
  local rare = s.last and s.last.kind ~= 'normal'
  local f = s.forge and FORGE[s.forge]
  modalTitle(f and f[1] or (rare and '정예 전리품' or '전리품'), f and f[2] or '하나를 가져가세요.')
  local pos = cardRow(#s.rewardChoices, 76)
  for i, r in ipairs(s.rewardChoices) do
    local x, y = pos(i)
    local key = 'pickReward:' .. i
    local dy, al = cardFx(key)
    y = y + dy
    white(al)
    local rr = (r.kind == 'unit' and r.star > 1 or s.forge) and 3 or (r.kind == 'item' and I.ITEM[r.ids[1]].tier) and 3 or (rare and 2 or 1)
    K.card(rr, x, y, UI.isHover(key) and RAR_C[rr], al)
    local tip = rewardBody(s, r, x, y, al)
    cardHit(key, x, y, 'pickReward', i, tip)
  end
end

local function roomModal(s)
  local k = s.room and s.room.kind
  if k == 'shop' then
    modalTitle('떠돌이 상인', '마음에 드는 걸 사세요. 골드 ' .. s.gold)
    local pos = cardRow(#(s.offers or {}), 76, 8)
    for i, o in ipairs(s.offers or {}) do
      local x, y = pos(i)
      local key = 'buyOffer:' .. i
      local al = o.sold and 0.4 or 1
      local rr = o.kind == 'aug' and A.AUG[o.id].rarity or (I.ITEM[o.id].from and 2 or 1)
      white(al)
      K.card(rr, x, y, not o.sold and UI.isHover(key) and RAR_C[rr], al)
      local name, desc = (o.kind == 'aug' and A.AUG[o.id] or I.ITEM[o.id]).name, (o.kind == 'aug' and A.AUG[o.id] or I.ITEM[o.id]).desc
      G.txt(o.kind == 'aug' and '증강체' or I.ITEM[o.id].from and '조합 아이템' or '아이템', x + CW / 2, y + 18, 12, DIM, al, { bold = false })
      white(al); Spr.icon(o.id, x + CW / 2, y + 56, 64)
      G.txt(G.fit(name, CW - 24), x + CW / 2, y + 96, 12, TXT, al)
      G.para(desc, x + 14, y + 108, CW - 28, 12, TXT, al, { align = 'center', lead = 12 })
      G.txt(o.sold and '판매됨' or (o.price .. '골드'), x + CW / 2, y + CH - 16, 12, o.sold and DIM or s.gold < o.price and BAD or GOLD, 1)
      UI.hit({ x = x, y = y, w = CW, h = CH, act = not o.sold and 'buyOffer' or nil, arg = i, key = key, tip = { o.kind == 'aug' and 'a' or 'i', o.id } })
    end
    UI.button('leaveShop', VW / 2 - 60, 290, 120, '나가기')
  elseif k == 'rest' then
    modalTitle('휴식처', '하나만 할 수 있습니다.')
    local pos = cardRow(#R.REST, 76)
    for i, r in ipairs(R.REST) do
      local x, y = pos(i)
      local key = 'rest:' .. r.id
      local full = r.id == 'life' and s.lives >= s.maxLives
      local al = full and 0.45 or 1
      white(al)
      K.card(1, x, y, not full and UI.isHover(key) and RAR_C[1], al)
      white(al); Spr.icon(r.id == 'life' and 'heart' or r.id == 'train' and 'train' or 'xp', x + CW / 2, y + 56, 64)
      G.txt(r.name, x + CW / 2, y + 96, 12, GOLD, al)
      G.para(r.desc .. (full and ' (생명이 가득함)' or ''), x + 14, y + 108, CW - 28, 12, TXT, al, { align = 'center', lead = 12 })
      UI.hit({ x = x, y = y, w = CW, h = CH, act = 'rest', arg = r.id, key = key })
    end
  else
    local ev = EV.EVENT[s.room and s.room.event or '']
    if not ev then return end
    modalTitle(ev.name)
    local art = image('assets/art/ev_' .. ev.id .. '.png')
    local ax, ay = 14, 54
    if art then white(); lg.draw(art, ax, ay); G.color('#8595a1', 0.6); lg.rectangle('line', ax - 0.5, ay - 0.5, art:getWidth() + 1, art:getHeight() + 1) end
    local th = G.paraH(ev.text, 258, 12, { lead = 15 })
    K.tooltip(344, ay, 282, th + 22)
    G.para(ev.text, 356, ay + 10, 258, 12, TXT, 1, { lead = 15 })
    for i, c in ipairs(ev.choices) do
      local no = R.eventCan(s, i)
      local y = 242 + (i - 1) * 30
      local key = 'eventPick:' .. i
      UI.button(key, 14, y, 160, c.label, { off = no ~= nil, act = 'eventPick', arg = i, red = not no and c.label ~= '지나친다' })
      local d = no or c.desc
      local two = G.paraH(d, 440, 12, { lead = 13 }) > 13
      G.para(d, 184, y + (two and 1 or 7), 440, 12, no and BAD or TXT, 1, { lead = 13 })
    end
  end
end

local COUNT = {
  arcburst = { 'arcburst', '마력 폭발' }, treasure = { 'gold', '보물 고블린 처치' }, escaped = { 'gold', '보물 고블린 도망' },
  rebirth = { 'flameblade', '불사조 부활' }, ring = { 'ring', '쌍둥이 반지' }, rune = { 'rune', '폭발 룬' }, undead = { 'undead', '망령 부활' },
  res_bomb = { 'res_bomb', '망자의 폭탄' },
}
local function summaryModal(s)
  local sm = s.last
  modalTitle(sm.win and '승리!' or '패배…')
  local sub = ('%s · %.1f초'):format(sm.label, sm.time) .. ((sm.win or s.sandbox) and '' or ' · 생명 -1 · 다음 증강체 등급 ↑, 골드 +2')
    .. ((sm.growth or 0) ~= 0 and (' · 성장 +%d%%'):format(floor(sm.growth * 100 + 0.5)) or '')
  G.txt(G.fit(sub, 600), VW / 2, 56, 12, DIM, 1, { bold = false })
  local top = 1
  for _, d in ipairs(sm.dmg) do top = max(top, d.v) end
  local x0, y0 = 120, 70
  K.tooltip(x0 - 12, y0 - 6, 424, min(8, #sm.dmg) * 21 + 10)
  for i, d in ipairs(sm.dmg) do
    if i > 8 then break end
    local y = y0 + (i - 1) * 21
    white(); Spr.draw(d.id, 0, x0 + 10, y + 20, sprSize(d.id) / 2, Spr.flipFor(d.id, 0))
    local nm = d.name .. (d.star > 0 and (' ' .. stars(d.star)) or '') .. (d.n > 1 and (' ×' .. d.n) or '')
    G.txt(G.fit(nm, 120), x0 + 26, y + 10, 12, i == 1 and sm.win and GOLD or TXT, 1, { align = 'left' })
    local bw = 180
    G.color('#30346d'); lg.rectangle('fill', x0 + 156, y + 5, bw, 10)
    G.color(i == 1 and sm.win and GOLD or SKY); lg.rectangle('fill', x0 + 156, y + 5, floor(bw * d.v / top + 0.5), 10)
    txt(Arena.fmt(d.v), x0 + 396, y + 10, TXT, { align = 'right' })
  end
  local y = y0 + min(8, #sm.dmg) * 21 + 10
  local list = {}
  for k, v in pairs(sm.counts) do if v > 0 and (k ~= 'manasurge') then list[#list + 1] = { k, v } end end
  table.sort(list, function(a, b) return a[2] > b[2] or (a[2] == b[2] and a[1] < b[1]) end)
  local cx = 110
  for i, e in ipairs(list) do
    if i > 5 then break end
    local c = COUNT[e[1]] or (A.AUG[e[1]] and { e[1], A.AUG[e[1]].name }) or { nil, e[1] }
    local label = c[2] .. ' ×' .. e[2]
    if c[1] then white(); Spr.icon(c[1], cx + 8, y + 8, 16); cx = cx + 18 end
    cx = cx + ltxt(label, cx, y + 8, SKY) + 12
  end
  if sm.loot > 0 then txt('보물 고블린 +' .. sm.loot .. ' 골드', VW / 2, y + 26, GOLD) end
  txt('최대 일격 ' .. Arena.fmt(sm.maxHit), VW / 2, y + 42, DIM, { bold = false })
  UI.button('continue', VW / 2 - 70, 318, 140, '계속  Space')
end

local function endModal(s)
  local win = s.over == 'win'
  local art = image(win and 'assets/art/victory.png' or 'assets/art/defeat.png')
  if art then white(0.5); lg.draw(art, 0, 0, 0, VW / art:getWidth(), VH / art:getHeight()) end
  G.color('#140c1c', 0.55); lg.rectangle('fill', 0, 0, VW, VH)
  modalTitle(s.endless and '무한 원정 끝' or win and '원정 성공!' or '원정 실패')
  txt(s.endless and (s.round .. '라운드까지 버텼습니다 · 무한 원정 최고 ' .. meta.endless .. '라운드') or win and '심연의 군주가 쓰러졌습니다.' or (s.round .. '라운드에서 쓰러졌습니다.'), VW / 2, 66, TXT)
  local stat = ('승리 %d · 정예 %d · 최대 일격 %s'):format(s.stats.won, s.stats.elite, Arena.fmt(s.stats.bestHit))
  if s.cmd then stat = C.CMD[s.cmd].name .. ' · ' .. stat end
  txt(stat, VW / 2, 88, DIM, { bold = false })
  local list = {}
  for _, id in ipairs(s.augments) do list[#list + 1] = { id, { 'a', id } } end
  for _, r in ipairs(R.activeRes(s)) do list[#list + 1] = { r.id, { 'r', r.id } } end
  local x0 = VW / 2 - #list * 18
  for i, e in ipairs(list) do
    local x = x0 + (i - 1) * 36
    white(); Spr.icon(e[1], x + 18, 122, 32)
    UI.hit({ x = x + 2, y = 106, w = 32, h = 32, tip = e[2], key = 'endaug:' .. i })
  end
  if s.seed then txt('시드 ' .. R.seedCode(s.seed), VW / 2, 152, DIM, { bold = false }) end
  white(); Spr.icon('shard', VW / 2 - 70, 176, 32)
  local heat = H.heatOf(s.heat)
  ltxt('+' .. earned .. ' 별조각', VW / 2 - 48, 176, GOLD)
  txt((heat > 0 and ('위험도 %d ×%.1f · '):format(heat, H.shardMult(heat)) or '') .. '보유 ' .. meta.shards, VW / 2, 196, DIM, { bold = false })
  local y = 230
  if win and not s.endless then
    UI.button('endless', VW / 2 - 90, y, 180, '무한 원정 계속', { red = true })
    G.para('이 빌드 그대로 16라운드부터. 적은 라운드마다 ×1.3 이상 강해지고 60초 안에 다 쓰러뜨려야 이깁니다.', VW / 2 - 200, y + 32, 400, 12, DIM, 1, { align = 'center', lead = 13 })
    y = y + 70
  end
  UI.button('new', VW / 2 - 70, y, 140, '한 판 더!', { red = not win or s.endless ~= nil })
end

-- 공명 컷인: 두 증강체가 가운데서 부딪쳐 공명이 깨어난다
local function drawCut(c)
  local t, r = c.t, c.r
  local a = min(1, t / 0.15, (3.4 - t) / 0.3)
  local y = VH / 2
  G.color('#140c1c', 0.6 * a); lg.rectangle('fill', 0, 0, VW, VH)
  G.gradRect(0, y - 70, VW, 140, true, { { 0, '#0b0614', 0 }, { 0.15, '#0b0614', a }, { 0.85, '#0b0614', a }, { 1, '#0b0614', 0 } })
  local meet = min(1, t / 0.35)
  local e = 1 - (1 - meet) ^ 3
  local cx = VW / 2 - 150
  local fade = a * max(0, 1 - max(0, t - 0.4) / 0.25)
  if fade > 0 then
    white(fade); Spr.icon(r.pair[1], -40 + (cx - 30 + 40) * e, y, 64)
    white(fade); Spr.icon(r.pair[2], VW + 40 - (VW + 40 - (cx + 30)) * e, y, 64)
  end
  if t > 0.35 then
    local p = min(1, (t - 0.35) / 0.25)
    lg.setBlendMode('add'); G.color(GOLD, (1 - p) * 0.9 * a); G.radial(G.glow, cx, y, 30 + 90 * p); lg.setBlendMode('alpha')
    white(a * p); Spr.icon(r.id, cx, y, 64)
    G.txt(c.isNew and '새 공명 발견' or '공명 발동', cx + 48, y - 40, 12, SKY, a * p, { align = 'left', bold = false })
    G.txt(r.name, cx + 48, y - 16, 24, GOLD, a * p, { align = 'left' })
    G.para(r.desc, cx + 48, y + 6, 300, 12, TXT, a * p, { lead = 13 })
  end
end

-- ───────────────────────── 전투 화면 위아래 띠
local function battleHud()
  local b, s = battle, run
  G.color('#140c1c', 0.92); lg.rectangle('fill', 0, 0, VW, FIELD.y)
  G.txt(('R%d · %s'):format(s.round, s.wave.label), 8, 6, 12, s.wave.kind == 'normal' and TXT or GOLD, 1, { align = 'left', valign = 'top' })
  local ot = b:overtime()
  local clockT = ('%.1f%s초'):format(b.t, b.limit ~= 0 and (' / ' .. b.limit) or '') .. (ot > 1 and (' · 격노 ×%.1f'):format(ot) or '')
  G.txt(clockT, VW - 8, 6, 12, (ot > 1 or (b.limit ~= 0 and b.limit - b.t < 10)) and BAD or DIM, 1, { align = 'right', valign = 'top', bold = false })
  if s.wave.hint then G.txt(G.fit(s.wave.hint, VW - 140), 8, 22, 12, DIM, 1, { align = 'left', valign = 'top', bold = false }) end
  for _, f in ipairs(b.fighters) do
    if f.boss and f.alive then
      local bw, bx, by = 300, VW / 2 - 150, FIELD.y + 6
      G.color('#140c1c'); lg.rectangle('fill', bx - 2, by - 2, bw + 4, 12)
      G.color('#442434'); lg.rectangle('fill', bx, by, bw, 8)
      G.color(BAD); lg.rectangle('fill', bx, by, floor(bw * f.hp / f.maxHp + 0.5), 8)
      G.txt(f.name .. ' ' .. Arena.fmt(f.hp), VW / 2, by + 4, 12, TXT, 1)
      break
    end
  end
  local y = FIELD.y + FIELD.h
  G.color('#140c1c', 0.92); lg.rectangle('fill', 0, y, VW, VH - y)
  local x, cy = 8, y + (VH - y) / 2
  for _, sy in ipairs(battleSyn) do
    local d = T.TRAITS[sy.id]
    white(sy.tier > 0 and 1 or 0.4); Spr.icon(sy.id, x + 8, cy, 16)
    x = x + 18
    x = x + G.txt(tostring(sy.count), x, cy, 12, sy.tier > 0 and d.color or '#5a5a6a', 1, { align = 'left' }) + 8
  end
  x = x + 6
  for _, id in ipairs(s.augments) do white(); Spr.icon(id, x + 8, cy, 16); x = x + 18 end
  for i, v in ipairs({ 1, 2, 4 }) do
    local on = meta.speed == v
    local bx = VW - 236 + (i - 1) * 32
    local key = 'speed:' .. v
    G.color(on and GOLD or '#30346d', 0.9); lg.rectangle('fill', bx, cy - 8, 30, 16)
    G.txt(v .. 'x', bx + 15, cy, 12, on and '#140c1c' or (UI.isHover(key) and TXT or DIM), 1, { stroke = false })
    UI.hit({ x = bx, y = cy - 8, w = 30, h = 16, act = 'speed', arg = v, key = key })
  end
  UI.button('skip', VW - 136, y + 1, 130, '결과 바로 보기 S')
end

-- ───────────────────────── 그리기
function P.draw()
  UI.begin()
  if not run then return end
  drawnModal, drawnBattle = modalKind(run) or 'none', battle ~= nil
  if battle then
    arena:draw()
    battleHud()
  else
    local m = modalKind(run)
    backdrop(m and 0.5 or 0.35)
    topBar(run)
    synPanel(run)
    board(run)
    rightPanel(run)
    benchRow(run)
    shopRow(run)
    drawGhosts()
    drawDrag()
    if m then
      UI.block()
      G.color('#140c1c', m == 'end' and 0.85 or 0.82); lg.rectangle('fill', 0, 0, VW, VH)
      if m == 'summary' then summaryModal(run)
      elseif m == 'end' then endModal(run)
      elseif m == 'cmd' then cmdModal(run)
      elseif m == 'path' then pathModal(run)
      elseif m == 'room' then roomModal(run)
      elseif m == 'aug' then augModal(run)
      elseif m == 'reward' then rewardModal(run) end
    end
    if cuts[1] then UI.block(); drawCut(cuts[1]) end
  end
  -- 사건 창은 오른쪽에 읽을 글이 있어 토스트를 숨기고 (시간도 멈춘다) 닫힌 뒤 보인다
  if not eventOpen() then UI.drawToasts(VW - 4, battle and 44 or 30) end
  -- 설명창 (끄는 중이 아니고, 올린 영역에 설명이 있으면)
  local h = UI.hovered
  if h and h.tip and not drag and not picking and not cuts[1] then
    local rows = Tip.rows(h.tip, run, meta)
    if rows then Tip.place(rows, h.x, h.y, h.w, h.h, VW, VH) end
  end
end

return P
