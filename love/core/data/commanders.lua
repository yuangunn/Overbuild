-- 시작 사령관: src/core/data/commanders.ts. 원정마다 셋 중 하나를 골라 출발한다. 효과는 run.lua가 id로 확인해 처리한다.
local M = {}

M.COMMANDERS = {
  { id = 'merchant', name = '금화 상인', desc = '라운드가 시작될 때 가진 골드 10마다 1골드 이자 (최대 3).' },
  { id = 'seer', name = '예언자', desc = '증강체 선택지가 4장이고, 새로고침이 1회 더 있다.' },
  { id = 'smith', name = '대장장이', desc = '아이템 2개를 들고 출발하고, 4라운드마다 아이템을 하나 더 받는다.' },
  { id = 'lord', name = '군주', desc = '배치 칸 +1. 대신 생명이 하나 적다.' },
  { id = 'twin', name = '쌍둥이 술사', desc = '1골드 유닛을 사면 같은 유닛을 하나 더 받는다. 2골드 유닛은 절반 확률로.' },
  { id = 'drill', name = '교관', desc = '전투에서 이길 때마다 배치된 유닛이 영구히 +2% 강해진다.' },
  { id = 'resonator', name = '공명술사', desc = '공명 하나를 약속받는다. 첫 증강체 선택에 그 짝 하나가 반드시 나오고, 고르면 다음 선택에 나머지 짝이 반드시 나온다.' },
  { id = 'recruiter', name = '징병관', desc = '라운드마다 한 번, 1골드로 상점을 주력 특성 유닛으로만 새로 채운다.', active = { cost = 1, label = '징병' } },
}
M.CMD = {}
for _, c in ipairs(M.COMMANDERS) do M.CMD[c.id] = c end

-- 확장(이야기, docs/CAMPAIGN.md): 사령관마다 이름(person)을 붙이고, 주인공 리안을 더한다.
-- 리안은 출정 준비에서만 고른다(COMMANDERS 목록에 넣지 않아 일일 도전·웹판 비교의 사령관 셋 뽑기는 그대로다)
if require('core.extra').on then
  local PERSON = { smith = '브론가', merchant = '피노', seer = '셀렌', drill = '하스크', twin = '루와 린', lord = '에드릭', recruiter = '모건', resonator = '이스카' }
  for id, n in pairs(PERSON) do M.CMD[id].person = n end
  M.CMD.rian = { id = 'rian', person = '리안', name = '문지기의 제자', desc = '오버빌드 유닛이 폭주할 확률이 절반이다.' }
  -- 덱 원정의 고정 출신 둘: 판마다 나머지 출신 가운데 무작위로 더해 넷이 된다 (run.rollOrigins). 리안은 넷 모두 무작위
  local ORIGINS = { smith = { 'dwarf', 'dragon' }, merchant = { 'beast', 'elf' }, seer = { 'celestial', 'elf' }, drill = { 'beast', 'dwarf' },
    twin = { 'celestial', 'undead' }, lord = { 'dragon', 'celestial' }, resonator = { 'undead', 'dragon' }, recruiter = { 'beast', 'undead' } }
  for id, o in pairs(ORIGINS) do M.CMD[id].origins = o end
  -- 숫자 보너스였던 셋은 판의 방식을 바꾸는 규칙으로 (run.lua hoardPct·reforge·endBattle)
  M.CMD.smith.desc = '아이템 2개를 들고 출발한다. 라운드마다 한 번, 가방의 아이템 하나를 같은 등급의 다른 아이템으로 다시 벼린다.'
  M.CMD.merchant.desc = '전투가 시작될 때 가진 골드 10마다 아군 공격력·체력 +3% (최대 +15%).'
  M.CMD.drill.desc = '전투에서 질 때마다 배치된 유닛이 영구히 5% 강해진다.'
end
-- 화면에 쓰는 이름: 이름이 있으면 '이름 · 직책'
function M.label(id) local c = M.CMD[id]; return c.person and (c.person .. ' · ' .. c.name) or c.name end

return M
