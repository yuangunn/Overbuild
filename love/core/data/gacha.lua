-- 캐릭터 뽑기: 기본 13종은 처음부터, 아래 POOL은 뽑기·교환소로 해금해야 원정 상점에 나온다.
-- 등급 = 유닛 골드(1 일반 · 2 희귀 · 3 영웅). 확률·천장은 게임 안 확률표에 그대로 보인다.
local U = require 'core.data.units'

local M = {}

-- 동방 6종(동방의 부름 증강체로 원정에 열림) + 잠금 4종. 3b 테마 유닛도 여기에 더한다
M.POOL = { 'monk', 'archer', 'swordsman', 'taoist', 'jiangshimaster', 'monkeyking', 'general', 'phoenix', 'dragonknight', 'shadowlord' }
M.FEATURED = { 'phoenix', 'general', 'dragonknight' } -- 뽑기 배너에 보이는 대표 영웅
M.SET = {}
for _, id in ipairs(M.POOL) do M.SET[id] = true end

M.RARITY = {
  { name = '일반', rate = 0.60, token = 1, price = 10, color = '#cbdbfc' },
  { name = '희귀', rate = 0.30, token = 3, price = 30, color = '#6dc2ca' },
  { name = '영웅', rate = 0.10, token = 8, price = 80, color = '#d77bba' },
}
M.COST1, M.COST10 = 10, 90 -- 별조각
M.PITY = 40                -- 영웅 없이 이만큼 뽑으면 다음은 영웅
M.EAST_GATE = 2            -- 동방 유닛을 이만큼 해금해야 '동방의 부름'이 나온다

function M.rarity(id) return U.UNIT[id].cost end

-- 등급별 유닛 목록
function M.byRarity(r)
  local out = {}
  for _, id in ipairs(M.POOL) do if M.rarity(id) == r then out[#out + 1] = id end end
  return out
end

-- 한 칸 뽑기: rnd() = 0~1 난수. pity = 영웅 없이 뽑은 횟수, floor = 이 칸의 최소 등급(10연차 보장)
function M.roll(rnd, pity, floor)
  local r
  if pity + 1 >= M.PITY then r = 3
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
