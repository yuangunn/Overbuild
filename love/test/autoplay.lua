-- 자동 진행 (love love --auto 시드 [이름 [rooms]]): 봇(test/bot.lua와 같은 판단)이 고른 행동을 화면의 마우스 사건으로 넣어 한 판을 끝까지 둔다.
-- 규칙 함수를 직접 부르지 않고, 지난 프레임에 그려진 영역(ui/ui.lua)의 가운데를 누르고 끌어서 놓는다 — 사람이 하는 길과 같다.
-- 장면(창 종류·준비 화면·설명창·전투 중·공명 컷인·원정 끝·무한 원정)마다 저장 폴더에 이름_장면.png를 찍고, 끝나면 경로와 요약을 찍고 나간다.
-- 15라운드를 깨면 무한 원정을 이어 20라운드까지 둔다. 한 라운드에서 행동이 150번을 넘으면(같은 일을 되풀이) 멈춤으로 보고 2로 끝낸다.
local R = require 'core.run'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local EV = require 'core.data.events'
local UI = require 'ui.ui'
local Bot = require 'test.bot'

local M = {}
M.__index = M

-- rooms: 참이면 갈림길에서 전투 없는 방(사건·상인·휴식)을 먼저 고른다
function M.new(game, seed, name, rooms)
  game.quiet = true
  return setmetatable({ g = game, seed = seed, name = name, rooms = rooms, frame = 0, wait = 0, shots = {}, files = {}, log = {}, idle = 0, actions = 0, battles = 0, n = {}, perRound = {} }, M)
end
function M:count(k)
  self.n[k] = (self.n[k] or 0) + 1
  self.actions = self.actions + 1
  local r = self.g.state().round
  self.perRound[r] = (self.perRound[r] or 0) + 1
  if self.perRound[r] > 150 then
    print(('멈춤: R%d에서 행동 150번 넘음 (마지막 %s)'):format(r, k))
    os.exit(2)
  end
end

local function center(r) return r.x + r.w / 2, r.y + r.h / 2 end
-- 그 키의 영역이 맨 위에 보일 때만 (다른 창에 가려져 있으면 다음 프레임을 기다린다)
local function find(key)
  for i = #UI.prev, 1, -1 do
    local r = UI.prev[i]
    if r.key == key then
      local top = UI.at(center(r))
      return top and top.key == key and r or nil
    end
  end
end

function M:say(s) self.log[#self.log + 1] = s end

-- 누르고 떼기
function M:click(key)
  local r = find(key)
  if not r then return false end
  local x, y = center(r)
  local g = self.g
  g.mousemoved(x, y); g.mousepressed(x, y, 1); g.mousereleased(x, y, 1)
  self:count('누르기 ' .. key:match('^[^:]+'))
  return true
end
-- 끌어서 놓기 (6px 넘게 움직여야 끌기로 친다)
function M:dragTo(fromKey, toKey)
  local a, b = find(fromKey), find(toKey)
  if not a or not b then return false end
  local x1, y1 = center(a)
  local x2, y2 = center(b)
  local g = self.g
  g.mousemoved(x1, y1); g.mousepressed(x1, y1, 1)
  g.mousemoved(x1 + 8, y1 + 8); g.mousemoved(x2, y2); g.mousereleased(x2, y2, 1)
  self:count('끌기 ' .. fromKey:match('^[^:]+') .. '→' .. toKey:match('^[^:]+'))
  return true
end

function M:shot(tag)
  if self.shots[tag] then return end
  self.shots[tag] = true
  self.pending = tag
end
function M:afterDraw()
  if self.pending then
    local file = ('%s_%s.png'):format(self.name, self.pending)
    love.graphics.captureScreenshot(file)
    self.files[#self.files + 1] = love.filesystem.getSaveDirectory() .. '/' .. file
    self.pending = nil
  end
end

local function some(a, f) for _, v in ipairs(a) do if f(v) then return true end end return false end

-- 준비 화면 한 걸음: 할 일이 있으면 하나 하고 true
function M:prepStep(s)
  local top = {}
  for i, x in ipairs(R.synergies(s)) do if i <= 2 then top[i] = x.id end end
  -- 구매 (겹치는 유닛·주력 특성·빈자리)
  for i = 1, s.shopSize do
    local id = s.shop[i]
    if id then
      local t = U.UNIT[id]
      local dup = some(s.units, function(u) return u.tpl == id and u.star < 3 end)
      local fit = some(t.traits, function(x) return R.includes(top, x) end)
      local room = #R.boardOf(s) < R.slotsOf(s)
      if (dup or fit or room) and s.gold >= t.cost + (s.round > 2 and 1 or 0) and R.canAdd(s, id) then return self:click('buy:' .. i) end
    end
  end
  if s.round >= 3 and s.gold >= 12 and #R.boardOf(s) >= R.slotsOf(s) and R.levelOf(s.xp).lv < R.MAX_LV then return self:click('buyXp') end
  if s.round >= 3 and s.gold >= 6 and not self.rerolled then self.rerolled = true; return self:click('reroll') end
  if s.cmd == 'recruiter' and not s.cmdUsed and s.round >= 2 and s.gold >= 6 and #R.synergies(s) > 0 then return self:click('useCmd') end
  -- 대기석 → 보드 (빈칸으로 끌어 놓기, 칸이 차 있으면 더 약한 유닛 위에 놓아 바꾸기)
  local bench = R.benchOf(s)
  table.sort(bench, function(a, b) return Bot.val(a) > Bot.val(b) end)
  for _, u in ipairs(bench) do
    local cell = R.autoCell(s, U.UNIT[u.tpl])
    if #R.boardOf(s) < R.slotsOf(s) and cell ~= nil then return self:dragTo('unit:' .. u.id, 'cell:' .. cell) end
    local weak
    for _, b in ipairs(R.boardOf(s)) do if not weak or Bot.val(b) < Bot.val(weak) then weak = b end end
    if weak and Bot.val(weak) < Bot.val(u) then return self:dragTo('unit:' .. u.id, 'unit:' .. weak.id) end
  end
  -- 아이템: 가장 비싼 유닛에게 끌어 놓기
  if #s.items > 0 then
    local best
    for _, u in ipairs(R.boardOf(s)) do if #u.items < 3 and (not best or Bot.val(u) > Bot.val(best)) then best = u end end
    if best and self.equipFail ~= s.round then
      local n = #s.items
      self:dragTo('item:1', 'unit:' .. best.id)
      if #s.items == n then self.equipFail = s.round end -- 이번 라운드에는 다시 시도하지 않는다
      return true
    end
  end
  -- 대기석이 넘치면 싼 유닛을 상점으로 끌어 판매 (한 번은 눌러서 고른 뒤 판매 단추로)
  if #R.benchOf(s) > 6 then
    table.sort(bench, function(a, b) return Bot.val(a) < Bot.val(b) end)
    if not self.soldByButton then
      self.soldByButton = 'picked'
      return self:click('unit:' .. bench[1].id)
    end
    if self.soldByButton == 'picked' then
      self.soldByButton = 'done'
      if self:click('sell') then return true end
    end
    return self:dragTo('unit:' .. bench[1].id, 'shop')
  end
  return false
end

local PREF_OK = { 'elite', 'fight', 'treasure', 'event', 'rest', 'shop' }
local PREF_LOW = { 'rest', 'fight', 'treasure', 'event', 'shop', 'elite' }
local PREF_ROOMS = { 'event', 'shop', 'rest', 'treasure', 'fight', 'elite' }

function M:modalStep(m, s)
  if m == 'cmd' then
    local id = R.includes(s.cmdChoices, 'recruiter') and 'recruiter' or s.cmdChoices[1] -- 능력 단추도 눌러 보려고 징병관이 있으면 그를
    return self:click('pickCmd:' .. id)
  end
  if m == 'aug' then
    local function score(id)
      local res = some(A.RESONANCES, function(r)
        return R.includes(r.pair, id) and not some(r.pair, function(p) return p ~= id and not R.includes(s.augments, p) end)
      end)
      return (res and 10 or 0) + A.AUG[id].rarity
    end
    local best = s.augChoices[1]
    for _, id in ipairs(s.augChoices) do if score(id) > score(best) then best = id end end
    self:say(('R%d 증강체 %s'):format(s.round, A.AUG[best].name))
    return self:click('pickAug:' .. best)
  end
  if m == 'reward' then
    local i = 1
    for k, r in ipairs(s.rewardChoices) do if r.kind == 'unit' or r.kind == 'train' then i = k; break end end
    return self:click('pickReward:' .. i)
  end
  if m == 'path' then
    local pref = self.rooms and PREF_ROOMS or s.lives >= 2 and PREF_OK or PREF_LOW
    for _, k in ipairs(pref) do
      for i, d in ipairs(s.paths) do
        if d.kind == k then self:say(('R%d 문 %s'):format(s.round, d.kind)); return self:click('pickPath:' .. i) end
      end
    end
  end
  if m == 'room' then
    local k = s.room and s.room.kind
    if k == 'rest' then return self:click('rest:' .. (s.lives < s.maxLives and 'life' or 'train')) end
    if k == 'event' then
      local n = #EV.EVENT[s.room.event].choices
      for i = 1, n do if not R.eventCan(s, i) then self:say('사건 ' .. s.room.event .. ' ' .. i); return self:click('eventPick:' .. i) end end
    end
    if k == 'shop' then
      for i, o in ipairs(s.offers or {}) do
        if not o.sold and (o.kind == 'aug' or s.gold >= o.price + 6) and s.gold >= o.price then return self:click('buyOffer:' .. i) end
      end
      return self:click('leaveShop')
    end
  end
  if m == 'summary' then return self:click('continue') end
  return false
end

function M:update()
  self.frame = self.frame + 1
  if self.pendingTip and self.wait == 0 then self:shot(self.pendingTip); self.pendingTip = nil; self.wait = 1; return end
  if self.frame < 15 then return end -- 창이 뜬 직후 몇 프레임은 검게 찍힌다
  if self.wait > 0 then self.wait = self.wait - 1; return end
  local g = self.g
  local s, meta, battle = g.state()
  if self.done then
    self.doneT = (self.doneT or 0) + 1
    if self.doneT > 30 then
      for _, f in ipairs(self.files) do print(f) end
      for _, l in ipairs(self.log) do print(l) end
      local ks = {}
      for k, v in pairs(self.n) do ks[#ks + 1] = k .. ' ' .. v end
      table.sort(ks)
      print(table.concat(ks, ' · '))
      print(('끝: %s · R%d · 생명 %d · 승리 %d · 정예 %d · 전투 %d · 조작 %d · 증강체 %d개'):format(s.over, s.round, s.lives, s.stats.won, s.stats.elite, self.battles, self.actions, #s.augments))
      love.event.quit(0)
    end
    return
  end
  if battle then
    self.battleT = (self.battleT or 0) + 1
    -- 처음 전투와 5·10·15라운드 전투는 몇 초 흘려 찍고, 나머지는 '결과 바로 보기' 단추로 넘긴다
    local watch = self.battles == 1 or s.round == 5 or s.round == 10 or s.round == 15
    if watch and self.battleT == 150 then self:shot('battle_r' .. s.round) end
    if not watch or self.battleT > 160 then self:click('skip') end
    if self.battleT == 1 then self.battles = self.battles + 1 end
    return
  end
  self.battleT = 0
  local m = g.modalKind()
  if g.busy() then return end
  if g.cutting() then
    if self.cutWait == nil then self.cutWait = 80 end
    self.cutWait = self.cutWait - 1
    if self.cutWait == 30 then self:shot('cut') end
    if self.cutWait <= 0 then self.cutWait = nil; g.mousepressed(320, 180, 1); g.mousereleased(320, 180, 1) end
    return
  end
  if m == 'end' then
    -- 이기면 무한 원정을 이어 가 끝날 때(또는 20라운드)까지 둔다
    if s.over == 'win' and not s.endless and not self.endless then
      self:shot('end')
      if self:click('endless') then self.endless = true; self:say('무한 원정 계속'); self.wait = 2 end
      return
    end
    self:shot(self.endless and 'end_endless' or 'end'); self.done = true; return
  end
  if self.endless and s.round > 20 then -- 토스트가 사라진 뒤 마우스를 치우고 찍는다
    g.mousemoved(-50, -50)
    self.lastWait = (self.lastWait or 0) + 1
    if self.lastWait > 200 then self:shot('endless_r' .. s.round); self.done = true end
    return
  end
  if m then
    self:shot(m == 'room' and ('room_' .. (s.room and (s.room.event or s.room.kind) or '')) or m)
    if m == 'summary' and s.last and not s.last.win then self:shot('summary_lose') end
    if self:modalStep(m, s) then self.idle = 0; self.wait = 2; return end
  else
    if s.round == 1 and not self.shots.prep1 then self:shot('prep1'); self.wait = 2; return end
    if s.round == 6 then self:shot('prep6') end
    if s.round == 6 and not self.tipsDone then
      if not self.tips then
        self.tips = {}
        local b = R.boardOf(s)[1]
        if b then self.tips[#self.tips + 1] = { 'unit:' .. b.id, 'tip_unit' } end
        self.tips[#self.tips + 1] = { 'buy:2', 'tip_shop' }
        self.tips[#self.tips + 1] = { 'syn:' .. (R.synergies(s)[1] or { id = 'guard' }).id, 'tip_syn' }
        self.tips[#self.tips + 1] = { 'enemy:1', 'tip_enemy' }
        self.tips[#self.tips + 1] = { 'tip:lv', 'tip_level' }
        self.tips[#self.tips + 1] = { 'tip:x', 'tip_elite' }
        if s.augments[1] then self.tips[#self.tips + 1] = { 'aug:' .. s.augments[1], 'tip_aug' } end
      end
      local t = self.tips[1]
      if t then
        local r = find(t[1]) -- 막 닫힌 창이 아직 덮고 있으면 다음 프레임에 다시
        if r then table.remove(self.tips, 1); self.tipTries = 0; local x, y = center(r); g.mousemoved(x, y); self.pendingTip = t[2]
        else
          self.tipTries = (self.tipTries or 0) + 1
          if self.tipTries > 30 then print('설명창 대상을 찾지 못함', t[1]); table.remove(self.tips, 1); self.tipTries = 0 end
        end
        self.wait = 2
        return
      end
      self.tipsDone = true
      g.mousemoved(-50, -50)
    end
    if s.round == 12 then self:shot('prep12') end
    if self:prepStep(s) then self.idle = 0; self.wait = 2; return end
    self.rerolled = nil
    if #s.wave.spawns > 0 then
      if self:click('fight') then
        local _, _, b = g.state()
        if not b then print('전투 시작을 눌렀는데 전투가 시작되지 않음', s.round) end
        self.wait = 2; return
      end
    else
      if self:click('leave') then self.wait = 2; return end
    end
  end
  self.idle = self.idle + 1
  if self.idle > 300 then
    print(('멈춤: R%d 창=%s 대기열=%s'):format(s.round, tostring(m), table.concat(s.queue, ',')))
    for _, f in ipairs(self.files) do print(f) end
    os.exit(2)
  end
end

return M
