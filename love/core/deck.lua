-- 사령관별 덱 (확장): 모은 기본 유닛 가운데 가격별 종류 수 범위 안에서 고른 묶음.
-- 원정에는 덱에 든 유닛만 나온다(상점·전리품·사건). 테마 유닛은 덱에 넣지 않고, 그 테마를 다 모았으면 원정을 시작할 때 골라 더한다.
-- 가격별 최소가 있는 까닭: 종류가 적으면 같은 유닛이 자주 나와 ★3이 너무 빨라진다 (봇 검사: love/test/decks.lua)
local U = require 'core.data.units'
local Story = require 'core.story'

local M = {}

M.RANGE = { { 8, 12 }, { 8, 12 }, { 8, 12 }, { 6, 10 }, { 4, 8 } } -- 가격별 최소·최대 종류 수
M.DEFAULT = { 10, 10, 10, 8, 6 } -- 처음 짜 주는 덱의 가격별 수

local function has(list, x) for _, v in ipairs(list or {}) do if v == x then return true end end return false end

-- 덱에 넣을 수 있는 기본 유닛 (테마·나만의 영웅 제외)
function M.ownsBase(meta, t)
  if t.theme or t.custom then return false end
  if Story.on(meta) then return Story.owns(meta, t.id) end -- 이야기: 장마다 열린다
  return not t.locked or has(meta.unlocked, 'u_' .. t.id)
end
function M.owned(meta)
  local out = {}
  for _, t in ipairs(U.UNITS) do if M.ownsBase(meta, t) then out[#out + 1] = t end end
  return out
end

-- 다 모은 테마 (원정을 시작할 때 고를 수 있다)
function M.themes(meta)
  local need, got, order = {}, {}, {}
  for _, t in ipairs(U.UNITS) do
    if t.theme and not t.custom then
      if not need[t.theme] then need[t.theme], got[t.theme] = 0, 0; order[#order + 1] = t.theme end
      need[t.theme] = need[t.theme] + 1
      if not meta.gacha or has(meta.unlocked, 'u_' .. t.id) then got[t.theme] = got[t.theme] + 1 end
    end
  end
  local out = {}
  for _, th in ipairs(order) do if got[th] == need[th] then out[#out + 1] = th end end
  return out, got, need
end

-- 가격별 수
function M.counts(ids)
  local c = { 0, 0, 0, 0, 0 }
  for _, id in ipairs(ids) do local t = U.UNIT[id]; if t then c[t.cost] = c[t.cost] + 1 end end
  return c
end

-- 덱 검사: 문제가 없으면 nil, 있으면 이유 문장
function M.check(meta, ids)
  local seen = {}
  for _, id in ipairs(ids) do
    local t = U.UNIT[id]
    if not t or not M.ownsBase(meta, t) then return '가지지 않은 유닛이 있습니다' end
    if seen[id] then return '같은 유닛이 두 번 있습니다' end
    seen[id] = true
  end
  local c = M.counts(ids)
  for cost = 1, 5 do
    local lo, hi = M.RANGE[cost][1], M.RANGE[cost][2]
    if c[cost] < lo then return ('%d골드 유닛이 %d종 이상이어야 합니다 (지금 %d)'):format(cost, lo, c[cost]) end
    if c[cost] > hi then return ('%d골드 유닛은 %d종까지입니다 (지금 %d)'):format(cost, hi, c[cost]) end
  end
end

-- 처음 짜 주는 덱: 가격마다 DEFAULT만큼, 특성이 고르게 퍼지도록 지금 덱에 적게 든 특성을 가진 유닛부터 고른다
function M.default(meta)
  local byCost = { {}, {}, {}, {}, {} }
  for _, t in ipairs(M.owned(meta)) do local l = byCost[t.cost]; l[#l + 1] = t end
  local seen, out = {}, {}
  for cost = 1, 5 do
    local pool = byCost[cost]
    local want = math.min(#pool, math.max(M.RANGE[cost][1], M.DEFAULT[cost]))
    for _ = 1, want do
      local best, bestScore
      for i, t in ipairs(pool) do
        local sc = 0
        for _, tr in ipairs(t.traits) do sc = sc + (seen[tr] or 0) end
        if not bestScore or sc < bestScore then best, bestScore = i, sc end
      end
      local t = table.remove(pool, best)
      for _, tr in ipairs(t.traits) do seen[tr] = (seen[tr] or 0) + 1 end
      out[#out + 1] = t.id
    end
  end
  return out
end

-- 그 사령관의 덱: 저장한 덱이 있고 문제가 없으면 그것, 아니면 처음 덱
function M.of(meta, cmd)
  local d = meta.decks and meta.decks[cmd]
  if d and not M.check(meta, d) then return d end
  return M.default(meta)
end

return M
