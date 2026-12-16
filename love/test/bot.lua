-- 봇 플레이어: scripts/bot.ts를 옮긴 것. love/test/parity.lua(TS판과 한 판 전체 비교)가 쓴다.
local R = require 'core.run'
local B = require 'core.battle'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local EVOS = require 'core.data.evolutions'
local EV = require 'core.data.events'
local I = require 'core.data.items'
local max = math.max
local includes = R.includes

local M = {}

function M.val(u) return U.UNIT[u.tpl].cost * 3 ^ (u.star - 1) end
local val = M.val
local function some(a, f) for _, v in ipairs(a) do if f(v) then return true end end return false end
local function findIndex(a, f) for i, v in ipairs(a) do if f(v) then return i end end return 0 end

function M.turn(s, smart)
  local top = {}
  for i, x in ipairs(R.synergies(s)) do if i <= 2 then top[i] = x.id end end
  -- 지휘 레벨: 3라운드부터 골드 12 넘게 남으면 경험치를 산다 (배치 칸이 다 찬 경우만). 무작위 봇은 골드 10 넘으면 한 번만
  if smart then
    while s.round >= 3 and s.gold >= 12 and #R.boardOf(s) >= R.slotsOf(s) and R.buyXp(s) == nil do end
  elseif s.gold >= 10 then R.buyXp(s) end
  if smart and s.cmd == 'recruiter' and s.round >= 2 and s.gold >= 6 then R.useCmd(s) end
  -- 구매: 겹치는 유닛 / 주력 특성 / 빈자리
  for _ = 0, 5 do
    local shop = s.shop
    for i = 1, #shop do
      local id = shop[i]
      if id then
        local t = U.UNIT[id]
        local dup = some(s.units, function(u) return u.tpl == id and u.star < 3 end)
        local fit = some(t.traits, function(x) return includes(top, x) end)
        local room = #R.boardOf(s) < R.slotsOf(s)
        if (dup or fit or room or not smart) and s.gold >= t.cost + (s.round > 2 and 1 or 0) then R.buy(s, i) end
      end
    end
    if s.gold < 5 or s.round < 3 then break end
    R.reroll(s)
  end
  -- 대기석 → 보드 (빈칸 또는 더 약한 유닛과 교체)
  for _, u in ipairs(B.sort(R.benchOf(s), function(a, b) return val(b) - val(a) end)) do
    local cell = R.autoCell(s, U.UNIT[u.tpl])
    if #R.boardOf(s) < R.slotsOf(s) and cell ~= nil then R.move(s, u.id, cell)
    else
      local weak = B.sort(R.boardOf(s), function(a, b) return val(a) - val(b) end)[1]
      if weak and val(weak) < val(u) then R.move(s, u.id, weak.pos) end
    end
  end
  -- 진화 재료는 ★3 유닛에게 먼저, 나머지는 가장 비싼 유닛부터
  if smart then
    for _, u in ipairs(R.boardOf(s)) do
      local e = EVOS[u.tpl]
      local i = (e and u.star == 3 and not R.evoOf(u)) and findIndex(s.items, function(x) return x == e.item end) or 0
      if i > 0 and #u.items < 3 then R.equip(s, i, u.id) end
    end
  end
  while #s.items > 0 do
    local cand = {}
    -- M.greedy(과부하 봇): 가장 비싼 유닛에게 아이템 상한(확장 5)까지 몰아 끼운다. 기본은 3개까지
    local cap = M.greedy and R.itemCap(s) or 3
    for _, u in ipairs(R.boardOf(s)) do if #u.items < cap then cand[#cand + 1] = u end end
    local t = B.sort(cand, function(a, b) return val(b) - val(a) end)[1]
    if not t then break end
    local before = #s.items
    local k = findIndex(s.items, function(x) return x ~= I.REMOVER and not (I.ITEM[x] and I.ITEM[x].up) end) -- 회수기·물약 같은 도구는 건너뛴다
    if k == 0 then break end
    R.equip(s, k, t.id)
    if #s.items == before then break end
  end
  -- M.greedy(오버빌드 봇): 판에서 가장 비싼 유닛에 골드를 6 남기고 2단계까지 주입한다
  if M.greedy and R.inject then
    local top = B.sort(R.boardOf(s), function(a, b) return val(b) - val(a) end)[1]
    while top and R.overOf(top) < (M.greedyLv or 2) and s.gold >= R.injectCost(top) + 6 do if R.inject(s, top.id) then break end end
  end
  while #R.benchOf(s) > 6 do
    R.sell(s, B.sort(R.benchOf(s), function(a, b) return val(a) - val(b) end)[1].id)
  end
end

local PREF_OK = { 'elite', 'fight', 'treasure', 'event', 'rest', 'shop' }
local PREF_LOW = { 'rest', 'fight', 'treasure', 'event', 'shop', 'elite' }

function M.pick(s, smart)
  while #s.queue > 0 and not s.over do
    local q = s.queue[1]
    if q == 'commander' then R.pickCmd(s, s.cmdChoices[1]) -- 섞여 나오므로 사령관별 통계가 고르게 쌓인다
    elseif q == 'path' then
      -- 공명 봇: 생명이 넉넉하면 정예 조우(증강체), 아니면 전투 → 보물 → 사건 → 휴식 → 상인
      local pref = s.lives >= 2 and PREF_OK or PREF_LOW
      local p = s.paths
      local i = 1
      if smart then
        local want
        for _, k in ipairs(pref) do if some(p, function(x) return x.kind == k end) then want = k; break end end
        i = max(1, findIndex(p, function(d) return d.kind == want end))
      end
      R.pickPath(s, i)
    elseif q == 'room' then
      local k = s.room and s.room.kind
      if k == 'rest' then R.rest(s, s.lives < s.maxLives and 'life' or 'train')
      elseif k == 'event' then
        local n = #EV.EVENT[s.room.event].choices
        local i = 1
        while i < n and R.eventCan(s, i) do i = i + 1 end
        if R.eventPick(s, i) then R.eventPick(s, n) end
      else
        if smart and s.offers then
          for i, o in ipairs(s.offers) do if o.kind == 'aug' or s.gold >= o.price + 6 then R.buyOffer(s, i) end end
        end
        R.leaveShop(s)
      end
    elseif R.isAugQ(q) then
      local c = s.augChoices
      local function score(id)
        local res = some(A.RESONANCES, function(r)
          return includes(r.pair, id) and not some(r.pair, function(p) return p ~= id and not includes(s.augments, p) end)
        end)
        return (res and 10 or 0) + A.AUG[id].rarity
      end
      local id = c[1]
      if smart then
        local cc = {}
        for i, x in ipairs(c) do cc[i] = x end
        id = B.sort(cc, function(a, b) return score(b) - score(a) end)[1]
      end
      R.pickAug(s, id)
    else
      local i = findIndex(s.rewardChoices, function(r) return r.kind == 'unit' or r.kind == 'train' end)
      R.pickReward(s, smart and max(1, i) or 1)
    end
  end
end

-- 한 라운드 진행: 전투 없는 방이면 전투 없이 다음으로
function M.round(s)
  if #s.wave.spawns == 0 then R.leaveRoom(s); return nil end
  local b = R.buildBattle(s)
  return b, R.endBattle(s, b)
end

-- each(s, b, sum): 라운드마다 부른다 (전투 없는 방이면 b = nil)
function M.play(s, smart, each, limit)
  for _ = 1, limit or 60 do
    if s.over then break end
    M.pick(s, smart)
    if s.over then break end
    M.turn(s, smart)
    local b, sum = M.round(s)
    if each then each(s, b, sum) end
  end
  return s
end

return M
