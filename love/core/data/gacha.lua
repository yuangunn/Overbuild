-- 캐릭터 뽑기: 기본 13종은 처음부터, 아래 POOL은 뽑기·교환소로 해금해야 원정 상점에 나온다.
-- 등급 = 유닛 골드(웹판: 1 일반 · 2 희귀 · 3 영웅, 확장: 1~5골드). 확률·천장은 게임 안 확률표에 그대로 보인다.
local U = require 'core.data.units'

local M = {}

-- 웹판: 동방 7종(동방의 부름 증강체로 원정에 열림) + 잠금 3종
M.POOL = { 'monk', 'archer', 'swordsman', 'taoist', 'jiangshimaster', 'monkeyking', 'general', 'phoenix', 'dragonknight', 'shadowlord' }
M.FEATURED = { 'phoenix', 'general', 'dragonknight' } -- 뽑기 배너에 보이는 대표 영웅
M.SET = {}

M.RARITY = {
  { name = '일반', rate = 0.60, token = 1, price = 10, color = '#cbdbfc' },
  { name = '희귀', rate = 0.30, token = 3, price = 30, color = '#6dc2ca' },
  { name = '영웅', rate = 0.10, token = 8, price = 80, color = '#d77bba' },
}
M.COST1, M.COST10 = 10, 90 -- 별조각
M.PITY = 40                -- 맨 위 등급 없이 이만큼 뽑으면 다음은 맨 위 등급
M.FLOOR10 = 2              -- 10연차는 앞 9칸에 이 등급 이상이 없으면 마지막 칸을 이 등급 이상으로
M.THEME_GATE = 2           -- 뽑기 원정에서 그 테마 유닛을 이만큼 쓸 수 있어야 테마 고르기에 그 문이 나온다
M.FIRST_SHARDS = 0         -- 새 진행 데이터의 별조각

-- 확장: 뽑기 대상 = 테마 유닛 40 + 잠긴 유닛 + 기본 5골드. 등급 = 가격(1~5골드).
-- 한 명이 나올 확률을 가격이 1 오를 때마다 절반으로 둔다: 등급 확률 = 그 가격 인원 × 0.5^(가격-1) ÷ 전체 합.
-- 4골드는 4명뿐이라 등급 확률(2.6%)이 5골드(16명, 5.1%)보다 낮지만 한 명 확률은 4골드 0.64% > 5골드 0.32%다.
-- 새 진행 데이터는 10연차 한 번 몫(90)으로 시작한다: 테마 유닛이 없으면 테마 고르기가 비므로 (봇 계산: 첫 10연차 뒤 평균 테마 2.2개, 0개 1.4%)
if require('core.extra').on then
  M.POOL = {}
  for _, t in ipairs(U.UNITS) do if (t.theme or t.locked or t.cost == 5) and not t.custom then M.POOL[#M.POOL + 1] = t.id end end
  M.FEATURED = { 'ancientdragon', 'dragonking', 'pharaoh' }
  local n, tot = { 0, 0, 0, 0, 0 }, 0
  for _, id in ipairs(M.POOL) do local c = U.UNIT[id].cost; n[c] = n[c] + 1 end
  for c = 1, 5 do tot = tot + n[c] * 0.5 ^ (c - 1) end
  local COLOR = { '#cbdbfc', '#6daa2c', '#6dc2ca', '#d77bba', '#dad45e' }
  M.RARITY = {}
  for c = 1, 5 do -- 증표 = 2^(가격-1), 교환 = 증표 6배 (봇 계산: 판당 별조각 25로 모두 모으기 중앙 약 128판)
    M.RARITY[c] = { name = c .. '골드', rate = n[c] * 0.5 ^ (c - 1) / tot, token = 2 ^ (c - 1), price = 6 * 2 ^ (c - 1), color = COLOR[c] }
  end
  M.PITY = 50
  M.FLOOR10 = 3
  M.FIRST_SHARDS = M.COST10
end
for _, id in ipairs(M.POOL) do M.SET[id] = true end

function M.rarity(id) return U.UNIT[id].cost end

-- 등급별 유닛 목록
function M.byRarity(r)
  local out = {}
  for _, id in ipairs(M.POOL) do if M.rarity(id) == r then out[#out + 1] = id end end
  return out
end

-- 한 칸 뽑기: rnd() = 0~1 난수. pity = 맨 위 등급 없이 뽑은 횟수, floor = 이 칸의 최소 등급(10연차 보장)
function M.roll(rnd, pity, floor)
  local r
  if pity + 1 >= M.PITY then r = #M.RARITY
  else
    local x, acc = rnd(), 0
    r = 1
    for i, d in ipairs(M.RARITY) do
      acc = acc + d.rate
      if x < acc then r = i; break end
    end
  end
  if floor and r < floor then r = floor end
  local ids = M.byRarity(r)
  return ids[1 + math.floor(rnd() * #ids)], r
end

return M
