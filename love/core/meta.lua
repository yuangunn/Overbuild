-- 영구 성장: src/core/meta.ts의 규칙 부분. 저장·불러오기(love.filesystem JSON)는 5단계에서 붙인다 — 여기 함수는 표만 바꾼다.
local H = require 'core.data.heat'
local I = require 'core.data.items'
local min, max, floor = math.min, math.max, math.floor

local M = {}

-- 같은 날 기록끼리: 클리어가 먼저, 그다음 도달 라운드, 남은 생명
function M.dailyBetter(a, b)
  if a.win ~= b.win then return a.win end
  if a.round ~= b.round then return a.round > b.round end
  return a.lives > b.lives
end

function M.default()
  return { shards = 0, unlocked = {}, best = 0, runs = 0, wins = 0, found = {}, speed = 1, endless = 0, heat = {}, heatBest = 0, daily = nil, seen = {} }
end

M.UNLOCKS = {
  { id = 'u_phoenix', emoji = '🔥', name = '불사조', desc = '유닛 · 비전/망령. 처음 쓰러지면 부활하며 폭발', cost = 10 },
  { id = 'u_dragonknight', emoji = '🐲', name = '용기사', desc = '유닛 · 수호/야수. 앞쪽 광역 브레스 + 보호막', cost = 10 },
  { id = 'u_shadowlord', emoji = '👤', name = '그림자 군주', desc = '유닛 · 그림자/망령. 분신 2기 소환', cost = 10 },
  { id = 'u_general', emoji = '🐉', name = '청룡도 장수', desc = '유닛 · 수호/동방. 광역 베기, 쓰러뜨릴 때마다 보호막, 체력 절반에서 분노', cost = 10 },
  { id = 'a_smite', emoji = '🌩️', name = '증강체: 천벌', desc = '10번째 공격마다 낙뢰. 광란과 공명', cost = 8 },
  { id = 'a_timewarp', emoji = '⏳', name = '증강체: 시간 정지', desc = '전투 시작 3.5초간 모든 적 정지', cost = 12 },
  { id = 'a_splitsoul', emoji = '🌗', name = '증강체: 영혼 분열', desc = '가장 강한 아군의 분신이 함께 싸움', cost = 12 },
  { id = 'gold', emoji = '💰', name = '전쟁 자금', desc = '시작 골드 +3', cost = 6 },
  { id = 'augroll', emoji = '🎲', name = '선견지명', desc = '증강체 새로고침 +1회', cost = 8 },
  { id = 'shop6', emoji = '🏪', name = '큰 상점', desc = '상점 칸 5 → 6', cost = 12 },
  { id = 'life', emoji = '❤️', name = '여분의 목숨', desc = '생명 3 → 4', cost = 15 },
  { id = 'startaug', emoji = '🚀', name = '선봉 증강', desc = '1라운드 전에 증강체를 하나 고르고 시작', cost = 18 },
}

local function includes(a, x) for _, v in ipairs(a) do if v == x then return true end end return false end

-- 불러온 저장분 정리: 빠진 값은 기본값, 숨은 아이템·위험도는 있는 id·범위로 다시 맞춘다
function M.clean(m)
  local d = M.default()
  for k, v in pairs(m or {}) do d[k] = v end
  local seen = {}
  for _, id in ipairs(type(d.seen) == 'table' and d.seen or {}) do if I.ITEM[id] and I.ITEM[id].tier then seen[#seen + 1] = id end end
  d.seen = seen
  local heat = {}
  for k, v in pairs(type(d.heat) == 'table' and d.heat or {}) do
    local r = H.HEAT_RULE[k]
    if r and type(v) == 'number' and v == floor(v) and v > 0 then heat[k] = min(r.max, v) end
  end
  d.heat = heat
  return d
end

function M.buyUnlock(m, id)
  local u
  for _, x in ipairs(M.UNLOCKS) do if x.id == id then u = x end end
  if not u or includes(m.unlocked, id) then return nil end
  if m.shards < u.cost then return '별조각이 부족합니다' end
  m.shards = m.shards - u.cost
  m.unlocked[#m.unlocked + 1] = id
  return nil
end

local function round(x) return floor(x + 0.5) end

-- 런 종료 정산: 이긴 전투 1 + 정예 2 + 클리어 10 + 처음 찾은 공명 2, 위험도 1마다 +10%
-- 무한 원정은 15R 클리어 때 한 번 정산했으니 그 뒤 몫만 더하고 최고 라운드를 남긴다
function M.settle(m, s)
  local e = s.endless
  local heat = H.heatOf(s.heat)
  local x = H.shardMult(heat)
  if e then
    local shards = round((s.stats.won - e.won + (s.stats.elite - e.elite) * 2 + (s.stats.fresh - e.fresh) * 2) * x)
    m.shards = m.shards + shards
    m.endless = max(m.endless, s.round)
    return shards
  end
  if s.daily then
    local cur = { round = s.round, win = s.over == 'win', lives = s.lives }
    local d = (m.daily and m.daily.date == s.daily) and m.daily or { date = s.daily, round = 0, win = false, lives = 0, tries = 0 }
    local nd = {}
    for k, v in pairs(d) do nd[k] = v end
    if M.dailyBetter(cur, d) then for k, v in pairs(cur) do nd[k] = v end end
    nd.tries = d.tries + 1
    m.daily = nd
  end
  local shards = round((s.stats.won + s.stats.elite * 2 + (s.over == 'win' and 10 or 0) + s.stats.fresh * 2) * x)
  m.shards = m.shards + shards
  m.runs = m.runs + 1
  if s.over == 'win' then m.wins = m.wins + 1; m.heatBest = max(m.heatBest, heat) end
  m.best = max(m.best, s.round)
  return shards
end

return M
