-- 유물 (LÖVE판 확장, docs/PROGRESSION.md 4절): 별조각 유물 상자로 얻어 사령관마다 끼우는 판 밖 장비.
-- 겹치면 조각이 되고 조각으로 별을 올린다(★1~★4). 무작위 옵션·재련은 없다.
-- v = ★1~★4 값. 효과는 { 효과 id = 값 } 표(perks)로 run.lua가 읽는다 (core/data/ranks.lua 스킬과 같은 표).
local floor = math.floor

local M = {}

M.COST1, M.COST10 = 15, 135
M.RARITY = {
  { name = '일반', w = 70, color = '#deeed6' },
  { name = '희귀', w = 25, color = '#6dc2ca' },
  { name = '전설', w = 5, color = '#dad45e' },
}
M.PITY = 40 -- 전설 없이 이만큼 열면 다음은 전설
M.UP = { 1, 2, 4 } -- ★n → ★n+1에 드는 조각
M.MAX_STAR = 4

local function R(id, rarity, name, desc, perk, v) return { id = id, rarity = rarity, name = name, desc = desc, perk = perk, v = v } end
-- desc의 %s 자리에 지금 별의 값이 들어간다
M.RELICS = {
  R('r_purse', 1, '낡은 금화 주머니', '시작 골드 +%s', 'gold', { 2, 3, 3, 4 }),
  R('r_drum', 1, '행군 북', '전투 첫 5초 아군 공격 속도 +%s%%', 'fast', { 10, 15, 20, 25 }),
  R('r_hide', 1, '두꺼운 가죽', '아군 체력 +%s%%', 'hp', { 3, 5, 6, 8 }),
  R('r_whetstone', 1, '숫돌', '아군 공격력 +%s%%', 'atk', { 3, 5, 6, 8 }),
  R('r_scale', 1, '상인의 저울', '판매 값 +%s골드', 'sell', { 1, 1, 2, 2 }),
  R('r_map', 1, '낡은 지도', '갈림길 문 보너스 확률 +%s%%', 'doorBonus', { 15, 22, 30, 40 }),
  R('r_bandage', 1, '붕대 묶음', '정예를 이기면 %s%% 확률로 생명 +1', 'bandage', { 25, 50, 75, 100 }),
  R('r_hourglass', 1, '모래시계 조각', '전투 시간 제한 +%s초', 'timer', { 5, 8, 12, 15 }),
  R('r_orb', 1, '마나 구슬', '아군 시작 마나 +%s', 'mana', { 5, 8, 12, 15 }),
  R('r_gloves', 1, '수습생의 장갑', '1골드 유닛 공격력 +%s%%', 'cheap', { 6, 9, 12, 15 }),
  R('r_shield', 1, '깨진 방패', '앞줄 아군 받는 피해 -%s%%', 'guard', { 3, 5, 6, 8 }),
  R('r_horseshoe', 1, '행운의 편자', '상점 새로고침 %s회마다 1회 무료', 'horseshoe', { 4, 3, 3, 2 }),
  R('r_flag', 2, '배수진의 깃발', '체력 절반 아래 아군 공격력 +%s%%', 'ditch', { 10, 15, 20, 25 }),
  R('r_contract', 2, '용병 계약서', '배치 칸 +1, 라운드 수입 -%s', 'contract', { 2, 2, 1, 1 }),
  R('r_astrolabe', 2, '점성술사의 별자리판', '증강체 새로고침 +%s', 'augroll', { 1, 1, 1, 2 }),
  R('r_spyglass', 2, '정찰병의 망원경', '지도에서 %s칸 더 앞이 보인다', 'vision', { 1, 1, 2, 2 }),
  R('r_crown', 2, '고블린의 왕관', '보물 창고 골드 +%s%%', 'treasure', { 20, 30, 40, 50 }),
  R('r_oath', 2, '철의 서약', '원정에 한 번, 져도 생명을 잃지 않고 골드 +%s', 'oath', { 0, 3, 6, 10 }),
  R('r_dagger', 2, '쌍날 단검', '치명타 확률 +%s%%', 'crit', { 3, 5, 6, 8 }),
  R('r_banner', 2, '결속의 깃발', '시너지 4개 이상이면 아군 공격력 +%s%%', 'banner', { 6, 9, 12, 15 }),
  R('r_abacus', 2, '군사의 주판', '예상 승률을 숫자로 본다, 아군 공격력 +%s%%', 'odds', { 2, 3, 4, 5 }),
  R('r_seal', 3, '왕의 인장', '배치 칸 +1, 시작 골드 +%s', 'seal', { 0, 2, 3, 5 }),
  R('r_eye', 3, '심연의 눈', '정예·보스 체력 -%s%%', 'bossHp', { 5, 7, 9, 12 }),
  R('r_lonecrown', 3, '고독한 왕관', '끼운 유물이 이것 하나면 아군 체력·공격력 +%s%%', 'lone', { 5, 7, 9, 11 }),
  R('r_key', 3, '시간의 열쇠', '4라운드 증강체를 시작 전에 미리 고른다%s', 'early', { 1, 1, 1, 2 }),
}
M.RELIC = {}
for _, r in ipairs(M.RELICS) do M.RELIC[r.id] = r end

function M.value(r, star) return r.v[math.max(1, math.min(M.MAX_STAR, star or 1))] end
function M.text(r, star)
  local v = M.value(r, star)
  if r.perk == 'early' then return r.desc:format(v >= 2 and ' (7라운드 것도)' or '') end
  if r.perk == 'seal' and v == 0 then return '배치 칸 +1' end
  if r.perk == 'oath' and v == 0 then return '원정에 한 번, 져도 생명을 잃지 않는다' end
  return r.desc:format(v)
end

-- 유물 하나의 효과를 perks 표에 더한다
function M.addPerk(p, r, star)
  local v = M.value(r, star)
  if r.perk == 'contract' then p.slot = (p.slot or 0) + 1; p.income = (p.income or 0) - v
  elseif r.perk == 'seal' then p.slot = (p.slot or 0) + 1; p.gold = (p.gold or 0) + v
  elseif r.perk == 'horseshoe' then p.horseshoe = math.min(p.horseshoe or 99, v) -- 작을수록 좋다
  elseif r.perk == 'early' then p.early = math.max(p.early or 0, v)
  elseif r.perk == 'oath' then p.undying = (p.undying or 0) + 1; p.oathGold = (p.oathGold or 0) + v
  elseif r.perk == 'odds' then p.odds = 1; p.atk = (p.atk or 0) + v
  else p[r.perk] = (p[r.perk] or 0) + v end
end

-- 상자 한 번: rnd() = 0~1. pity = 전설 없이 연 횟수. 돌려주는 값 = 유물 id, 등급
function M.roll(rnd, pity)
  local rar
  if pity + 1 >= M.PITY then rar = 3
  else
    local x, acc = rnd() * 100, 0
    rar = #M.RARITY
    for i, r in ipairs(M.RARITY) do acc = acc + r.w; if x < acc then rar = i; break end end
  end
  local pool = {}
  for _, r in ipairs(M.RELICS) do if r.rarity == rar then pool[#pool + 1] = r end end
  return pool[floor(rnd() * #pool) + 1].id, rar
end

return M
