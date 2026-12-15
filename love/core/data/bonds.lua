-- 숨은 인연 (LÖVE판 확장, docs/EXPANSION.md): 판에 정한 유닛이 함께 있으면 켜진다. 처음 켜질 때까지 도감에 ？？？
-- { id, name, units = { 유닛 id… }, talk = { { 말한 유닛, 글 } … }(처음 찾을 때 컷인 말풍선), desc, mod() = 전투 훅 }. run.activeBonds가 찾고 buildBattle이 훅을 넣는다
local T = require 'core.data.traits'
local is = T.is
local max, min = math.max, math.min

local function only(ids) local set = {}; for _, id in ipairs(ids) do set[id] = true end return function(f) return set[f.tpl.id] end end
local function each(b, side, pred, fn) for _, f in ipairs(b:alive(side)) do if pred(f) then fn(f) end end end

local M = {}
M.BONDS = {
  { id = 'b_master', name = '사제지간', units = { 'swordsman', 'swordsaint' }, talk = { { 'swordsaint', '말없이 떠나더니 삿갓만 깊어졌구나.' }, { 'swordsman', '…검은 아직 스승님 것보다 짧습니다.' } },
    desc = '삿갓 검객과 검성의 스킬 피해 +40%, 공격 속도 +20%.',
    mod = function(ids) return { id = 'b_master', onStart = function(b, side) each(b, side, only(ids), function(f) f.spell = f.spell + 0.4; f.asBonus = f.asBonus + 0.2 end) end } end },
  { id = 'b_marksmen', name = '명사수 연합', units = { 'archer', 'crossbowman', 'sniper' }, talk = { { 'crossbowman', '열 발 쏴서 하나만 맞으면 되지.' }, { 'archer', '한 발이면 된다.' }, { 'sniper', '…둘 다 조용히.' } },
    desc = '셋의 공격력 +30%, 공격 속도 +20%.',
    mod = function(ids) return { id = 'b_marksmen', onStart = function(b, side) each(b, side, only(ids), function(f) f.atk = f.atk * 1.3; f.asBonus = f.asBonus + 0.2 end) end } end },
  { id = 'b_dragonknight', name = '용과 기사', units = { 'dragonknight', 'ancientdragon' }, talk = { { 'ancientdragon', '맹세는 아직 유효한가, 기사여.' }, { 'dragonknight', '당신이 날개를 접기 전까지는.' } },
    desc = '용기사와 고룡의 체력 +30%, 스킬 피해 +30%.',
    mod = function(ids) return { id = 'b_dragonknight', onStart = function(b, side) each(b, side, only(ids), function(f) f.maxHp = f.maxHp * 1.3; f.hp = f.maxHp; f.spell = f.spell + 0.3 end) end } end },
  { id = 'b_forest', name = '숲의 맹세', units = { 'ranger', 'elfscout', 'worldqueen' }, talk = { { 'worldqueen', '숲의 아이들아, 문 밖에서도 숲을 잊지 마라.' }, { 'elfscout', '길을 잃으면 나무에게 묻겠습니다.' }, { 'ranger', '덫은 제가 놓을게요.' } },
    desc = '엘프 유닛 회피 +20%, 공격 속도 +15%.',
    mod = function() return { id = 'b_forest', onStart = function(b, side) each(b, side, function(f) return is(f, 'elf') end, function(f) f.dodge = f.dodge + 0.2; f.asBonus = f.asBonus + 0.15 end) end } end },
  { id = 'b_forge', name = '대장간 형제', units = { 'dwarfguard', 'artillery' }, talk = { { 'artillery', '앞에 서라, 동생. 뒤는 내가 쏜다.' }, { 'dwarfguard', '형 포탄이 내 투구에 맞은 게 몇 번인 줄 알아?' } },
    desc = '아군 전원 방어력 +20, 드워프 유닛 공격력 +25%.',
    mod = function() return { id = 'b_forge', onStart = function(b, side) each(b, side, function() return true end, function(f) f.armor = f.armor + 20; if is(f, 'dwarf') then f.atk = f.atk * 1.25 end end) end } end },
  { id = 'b_pact', name = '불사의 계약', units = { 'necromancer', 'lichpriest' }, talk = { { 'lichpriest', '아직도 무덤을 쓸고 다니느냐.' }, { 'necromancer', '스승님이 일으킨 이들이 다시 누울 자리니까요.' } },
    desc = '망령 유닛 체력·공격력 +25%, 소환된 아군 공격력 +50%.',
    mod = function() return { id = 'b_pact', onStart = function(b, side)
      each(b, side, function(f) return is(f, 'undead') end, function(f) f.maxHp = f.maxHp * 1.25; f.hp = f.maxHp; f.atk = f.atk * 1.25 end)
    end, onAllyDeath = function(b, dead) each(b, dead.side, function(f) return f.summoned and not f.st.pact end, function(f) f.st.pact = true; f.atk = f.atk * 1.5 end) end } end },
  { id = 'b_judgment', name = '천상의 심판', units = { 'paladin', 'judge' }, talk = { { 'judge', '쓰러진 자의 수만큼 형량이 늘어난다.' }, { 'paladin', '그럼 오늘 판결은 무겁겠군요.' } },
    desc = '아군이 쓰러질 때마다 성기사·천상 심판관 공격력 +15% (누적).',
    mod = function(ids) return { id = 'b_judgment', onAllyDeath = function(b, dead) each(b, dead.side, only(ids), function(f) f.atk = f.atk * 1.15 end) end } end },
  { id = 'b_pack', name = '늑대 무리', units = { 'wolf', 'wolfshaman', 'wolfking' }, talk = { { 'wolfking', '털이 검어졌어도 너는 내 무리다.' }, { 'wolfshaman', '달이 뜨면 다 같이 울자.' }, { 'wolf', '(꼬리를 흔든다)' } },
    desc = '셋의 공격 속도 +40%, 흡혈 +10%.',
    mod = function(ids) return { id = 'b_pack', onStart = function(b, side) each(b, side, only(ids), function(f) f.asBonus = f.asBonus + 0.4; f.lifesteal = f.lifesteal + 0.1 end) end } end },
  { id = 'b_flame', name = '불의 혈통', units = { 'apprentice', 'drake' }, talk = { { 'apprentice', '고기 더 줄까? 불은 내가 더 크게 낼게.' }, { 'drake', '(불길을 한 번 더 내뿜는다)' } },
    desc = '불꽃 견습생과 화염 드레이크의 스킬 피해 +50%, 마나 +30으로 시작.',
    mod = function(ids) return { id = 'b_flame', onStart = function(b, side) each(b, side, only(ids), function(f) f.spell = f.spell + 0.5; f.mana = f.mana + 30 end) end } end },
  { id = 'b_frost', name = '서리 연대', units = { 'frostwitch', 'frostgiant' }, talk = { { 'frostgiant', '꼬마, 아직도 오두막에 혼자 사느냐.' }, { 'frostwitch', '꼬마 아니에요. 그리고 혼자가 편해요.' } },
    desc = '적 전원이 전투 시작부터 3초 둔화.',
    mod = function() return { id = 'b_frost', onStart = function(b, side) each(b, 1 - side, function() return true end, function(f) f.slowT = max(f.slowT, 3) end) end } end },
  { id = 'b_sea', name = '바다의 노래', units = { 'piratecaptain', 'mermaid' }, talk = { { 'mermaid', '그 노래 아직 기억해요?' }, { 'piratecaptain', '배를 멈춘 노래를 어떻게 잊나.' } },
    desc = '둘의 공격력 +20%, 약탈로 얻는 골드 2배.',
    mod = function(ids) return { id = 'b_sea', onStart = function(b, side) each(b, side, only(ids), function(f) f.atk = f.atk * 1.2 end) end } end },
  { id = 'b_gods', name = '신들의 전쟁', units = { 'thunderpriest', 'frostgiant' }, talk = { { 'thunderpriest', '북방의 얼음덩이가 여기까지 왔군.' }, { 'frostgiant', '번개 하나로 얼음이 녹나 보자.' } },
    desc = '전투 10초째 번개와 서리: 적 전원에게 번개의 신관 공격력 200%, 2초 둔화.',
    mod = function() return { id = 'b_gods', onStart = function(b, side)
      b:later(10, function()
        local z
        for _, f in ipairs(b:alive(side)) do if f.tpl.id == 'thunderpriest' then z = f end end
        if not z then return end
        b:banner('신들의 전쟁!', '#7ec8ff')
        for _, e in ipairs(b:alive(1 - side)) do b:damage(z, e, z.atk * 2, { kind = 'proc' }); e.slowT = max(e.slowT, 2) end
      end) end } end },
}
M.BOND = {}
for _, x in ipairs(M.BONDS) do M.BOND[x.id] = x end

-- 판 위 유닛 틀 id 목록으로 켜진 인연
M.BOND = {}
for _, b in ipairs(M.BONDS) do M.BOND[b.id] = b end

function M.active(tpls)
  local has = {}
  for _, id in ipairs(tpls) do has[id] = true end
  local out = {}
  for _, x in ipairs(M.BONDS) do
    local ok = true
    for _, u in ipairs(x.units) do if not has[u] then ok = false end end
    if ok then out[#out + 1] = x end
  end
  return out
end

return M
