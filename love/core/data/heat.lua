-- 위험도: src/core/data/heat.ts. 원하는 규칙만 골라 원정을 어렵게 하고, 고른 만큼 별조각을 더 받는다.
-- 효과는 run.lua가 id로 확인해 처리한다. 단계(max)가 있는 규칙은 단계마다 위험도가 더해진다.
local min, max = math.min, math.max

local M = {}

M.HEAT = {
  { id = 'tough', name = '단단한 적', max = 3, cost = 1, desc = function(n) return '적 체력·공격력 +' .. 10 * max(1, n) .. '%' end },
  { id = 'affix', name = '정예의 행진', max = 1, cost = 2, desc = function() return '6라운드부터 일반 편성에 접두사 정예 1명, 11라운드부터 2명이 더 붙는다' end },
  { id = 'boss', name = '극한의 정예', max = 1, cost = 2, desc = function() return '정예·최종 보스 체력·공격력 +40%' end },
  { id = 'lives', name = '줄어든 생명', max = 1, cost = 2, desc = function() return '생명 -1' end },
  { id = 'shop', name = '빈약한 상점', max = 1, cost = 1, desc = function() return '상점 칸 -1, 새로고침 2골드' end },
  { id = 'income', name = '인색한 수입', max = 2, cost = 1, desc = function(n) return '라운드 수입 -' .. max(1, n) .. '골드' end },
  { id = 'drought', name = '증강체 가뭄', max = 1, cost = 2, desc = function() return '증강체 선택지 -1장' end },
  { id = 'timer', name = '제한 시간', max = 1, cost = 2, desc = function() return '전투가 35초 안에 끝나지 않으면 패배' end },
}
M.HEAT_RULE = {}
for _, h in ipairs(M.HEAT) do M.HEAT_RULE[h.id] = h end

function M.heatOf(sel)
  sel = sel or {}
  local n = 0
  for _, h in ipairs(M.HEAT) do n = n + h.cost * min(h.max, sel[h.id] or 0) end
  return n
end
function M.shardMult(heat) return 1 + heat * 0.1 end

return M
