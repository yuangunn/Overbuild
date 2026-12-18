-- 아이템: src/core/data/items.ts. 기본 9종, 조합 45종(기본 둘 → 한 칸), 찬란한 아이템(조합 효과 ×2), 보물(옛 이름 유물, id 그대로 relic).
-- from: 조합 아이템의 재료 두 개. tier: 숨은 아이템 ('radiant' = 찬란한, base = 원래 조합 아이템 / 'relic' = 보물)
local B = require 'core.battle'
local hypot = require('core.rng').hypot
local min, max, floor = math.min, math.max, math.floor

local M = {}

-- 설명 글 숫자 (Math.round(v * 100) / 100)
local function n(v)
  v = floor(v * 100 + 0.5) / 100
  return ('%.14g'):format(v)
end
local function foeSide(f) return 1 - f.side end
local function own(f, m) f.own[#f.own + 1] = m end
local function with(t, k, v)
  local o = {}
  for a, x in pairs(t) do o[a] = x end
  o[k] = v
  return o
end
-- 체력 비율이 가장 낮은 다른 아군
local function weakAlly(b, f)
  local a = {}
  for _, x in ipairs(b:alive(f.side)) do if x ~= f then a[#a + 1] = x end end
  return B.sort(a, function(x, y) return x.hp / x.maxHp - y.hp / y.maxHp end)[1]
end

-- 폭발 (폭발 룬 계열). after: 폭발에 맞은 적마다 추가 효과
local function blast(b, f, x, y, r, mult, after)
  b:emit({ k = 'ring', x = x, y = y, r = r, color = '#ff7043', style = 'fire' })
  for _, e in ipairs(b:inRadius(x, y, r, foeSide(f))) do
    b:damage(f, e, f.atk * mult, { kind = 'proc' })
    if after then after(e) end
  end
end
local function boom(p, mult, extra)
  return {
    id = 'rune', pw = { dps = p * mult * 1.5 }, -- 적 1.5명쯤에 맞는다
    onAttack = function(b, f, t)
      if b:r() >= p then return end
      b:count('rune', t)
      blast(b, f, t.x, t.y, 1.2, mult)
      if extra then extra(b, f, t) end
    end,
  }
end
-- 메아리 증강체와 곱해진다: 원본 → 메아리 + 반지 → 반지의 메아리
local function recast(k)
  return {
    id = 'ring', pw = { skill = k },
    onCast = function(b, f, info)
      if info.ring or info.echo then return end
      for i = 1, k do
        b:later(0.2 * i, function()
          if not f.alive then return end
          b:count('ring', f)
          b:recast(f, with(info, 'ring', true))
        end)
      end
    end,
  }
end
-- 한 번만 터지는 조건 (체력이 처음 x 아래로, 보호막이 처음 다 깨지면 …)
local function once(f, key, ok)
  if not ok or f.st[key] or not f.alive then return false end
  f.st[key] = 1
  return true
end

-- k: 효과 배수. 기본·조합 아이템은 1, 찬란한 아이템은 2
local BASE_IDS = { 'sword', 'feather', 'helm', 'crystal', 'dice', 'fang', 'charm', 'rune', 'ring' }
local BASE = {
  sword = { name = '거인의 대검', emoji = '⚔️', text = function(k) return '공격력 +' .. n(40 * k) .. '%' end, fx = function(f, k) f.atk = f.atk * (1 + 0.4 * k) end },
  feather = { name = '바람 깃털', emoji = '🌬️', text = function(k) return '공격 속도 +' .. n(35 * k) .. '%' end, fx = function(f, k) f.asBonus = f.asBonus + 0.35 * k end },
  helm = { name = '강철 투구', emoji = '⛑️', text = function(k) return '체력 +' .. n(45 * k) .. '%, 방어력 +' .. n(20 * k) end,
    fx = function(f, k) f.maxHp = f.maxHp * (1 + 0.45 * k); f.armor = f.armor + 20 * k end },
  crystal = { name = '마나 수정', emoji = '💎', text = function(k) return (k >= 2 and '마나 가득 찬 채' or '마나 ' .. n(50 * k) .. '%로') .. ' 시작, 마나 획득 +' .. n(25 * k) .. '%' end,
    fx = function(f, k) f.mana = f.mana + f.maxMana * min(1, 0.5 * k); f.manaGain = f.manaGain + 0.25 * k end },
  dice = { name = '암살자의 주사위', emoji = '🎲', text = function(k) return '치명타 확률 +' .. n(25 * k) .. '%, 치명타 피해 +' .. n(30 * k) .. '%' end,
    fx = function(f, k) f.crit = f.crit + 0.25 * k; f.critDmg = f.critDmg + 0.3 * k end },
  fang = { name = '흡혈 송곳니', emoji = '🦷', text = function(k) return '흡혈 ' .. n(30 * k) .. '%' end, fx = function(f, k) f.lifesteal = f.lifesteal + 0.3 * k end },
  charm = { name = '수호 부적', emoji = '📿', text = function(k) return '전투 시작 시 최대 체력 ' .. n(40 * k) .. '% 보호막' end, fx = function(f, k) f.shield = f.shield + f.maxHp * 0.4 * k end },
  rune = { name = '폭발 룬', emoji = '🧨', text = function(k) return '기본 공격 시 ' .. n(min(100, 30 * k)) .. '% 확률로 주변 폭발 (공격력 120%)' end,
    fx = function(f, k) own(f, boom(min(1, 0.3 * k), 1.2)) end },
  ring = { name = '쌍둥이 반지', emoji = '💍', text = function(k) return k > 1 and '스킬이 ' .. n(k) .. '번 더 발동' or '이 유닛의 스킬이 한 번 더 발동한다' end,
    fx = function(f, k) own(f, recast(k)) end },
}
M.BASE = BASE

M.ITEMS = {}
for i, id in ipairs(BASE_IDS) do
  local d = BASE[id]
  M.ITEMS[i] = { id = id, name = d.name, emoji = d.emoji, desc = d.text(1), apply = function(f) d.fx(f, 1) end }
end

-- ── 조합 아이템: 재료 둘의 효과(skip이면 그 재료는 빼고)에 고유 효과가 붙는다. 같은 재료 둘이면 그 재료 효과가 두 배.
local function C(id, name, emoji, from, text, fx, o)
  o = o or {}
  return { id = id, name = name, emoji = emoji, from = from, text = text, fx = fx, skip = o.skip, dbl = o.dbl }
end
local SR = { skip = 'rune' }

local SPECS = {
  -- 상한: 최대 체력 비례라 무한 원정의 적 체력과 함께 끝없이 커진다. 1~15R에는 걸리지 않는 값
  C('execblade', '처형자의 검', '🗡️', { 'sword', 'dice' }, function(k) return '치명타가 대상 최대 체력 ' .. n(4 * k) .. '%를 더 깎는다 (공격력의 ' .. n(30 * k) .. '배까지).' end,
    function(f, k) own(f, { id = 'execblade', pw = { dps = f.crit * 0.4 * k }, onCrit = function(b, src, t, _, info) if info.kind ~= 'proc' then b:damage(src, t, min(t.maxHp * 0.04 * k, src.atk * 30 * k), { kind = 'proc', noMult = true }) end end }) end),
  C('stormrune', '폭풍 룬', '🌩️', { 'feather', 'rune' }, function(k) return '기본 공격마다 주변이 폭발한다 (공격력 ' .. n(120 * k) .. '%).' end,
    function(f, k) own(f, boom(1, 1.2 * k)) end, SR),
  C('bastion', '불굴의 성채', '🏰', { 'helm', 'charm' }, function(k) return '보호막이 처음 다 깨지면 최대 체력 ' .. n(40 * k) .. '% 보호막을 다시 얻는다.' end,
    function(f, k) own(f, { id = 'bastion', pw = { ehp = 0.3 * k }, onDamaged = function(b, f) if once(f, 'bastion', f.shield <= 0) then f.shield = f.shield + f.maxHp * 0.4 * k; b:label(f, '성채!', '#7fb4ff') end end }) end),
  C('infinity', '무한의 고리', '♾️', { 'crystal', 'ring' }, function(k) return '스킬이 ' .. n(2 * k) .. '번 더 발동한다.' end, function(f, k) own(f, recast(2 * k)) end, { skip = 'ring' }),
  C('bloodthirst', '피의 갈증', '🩸', { 'fang', 'sword' }, function() return '체력이 가득 차면 넘친 회복이 보호막이 된다 (최대 체력 60%까지).' end, function(f) f.overheal = true end),
  C('luckyring', '행운의 반지', '🍀', { 'dice', 'ring' }, function() return '스킬도 치명타가 터진다.' end, function(f) f.skillCrit = true end),
  C('oath', '생명의 서약', '💗', { 'charm', 'fang' }, function(k) return '쓰러지면 주변 아군이 각자 최대 체력 ' .. n(40 * k) .. '%를 회복한다.' end,
    function(f, k) own(f, {
      id = 'oath', pw = { ehp = 0.2 * k }, -- 쓰러질 때 아군 회복을 제 몫으로
      onDeath = function(b, d)
        b:emit({ k = 'ring', x = d.x, y = d.y, r = 2.5, color = '#ff9ecb', style = 'holy' })
        for _, a in ipairs(b:inRadius(d.x, d.y, 2.5, d.side)) do b:heal(a, a.maxHp * 0.4 * k) end
      end,
    }) end),
  C('arcburst', '마력 폭발', '💥', { 'rune', 'crystal' }, function(k) return '스킬을 쓸 때마다 대상 주변이 크게 폭발한다 (공격력 ' .. n(250 * k) .. '%).' end,
    function(f, k) own(f, {
      id = 'arcburst', pw = { castDmg = 2.5 * k * 1.5 },
      onCast = function(b, f)
        local t = (f.target and f.target.alive) and f.target or b:nearest(f.x, f.y, foeSide(f))
        if not t then return end
        b:count('arcburst', f)
        b:emit({ k = 'ring', x = t.x, y = t.y, r = 1.5, color = '#c9b6ff', style = 'spirit' })
        for _, e in ipairs(b:inRadius(t.x, t.y, 1.5, t.side)) do b:damage(f, e, f.atk * 2.5 * k, { kind = 'proc' }) end
      end,
    }) end, SR),
  C('titan', '거인의 결의', '🗿', { 'helm', 'sword' }, function(k) return '피해를 받을 때마다 피해량 +' .. n(k) .. '% (50번까지).' end,
    function(f, k) own(f, { id = 'titan', pw = { atk = 0.3 * k }, onDamaged = function(_, f) if (f.st.titan or 0) < 50 then f.st.titan = (f.st.titan or 0) + 1; f.dmgMult = f.dmgMult + 0.01 * k end end }) end),
  C('quickdraw', '신속의 화살', '🏹', { 'feather', 'dice' }, function(k) return '치명타마다 공격 속도 +' .. n(4 * k) .. '% (15번까지).' end,
    function(f, k) own(f, { id = 'quickdraw', pw = { as = 0.3 * k }, onCrit = function(_, f, _, _, info) if info.kind ~= 'proc' and (f.st.qd or 0) < 15 then f.st.qd = (f.st.qd or 0) + 1; f.asBonus = f.asBonus + 0.04 * k end end }) end),

  -- 대검
  C('twinblade', '쌍날 검', '⚔️', { 'sword', 'feather' }, function(k) return '세 번째 공격마다 한 번 더 벤다 (공격력 ' .. n(100 * k) .. '%).' end,
    function(f, k) own(f, { id = 'twinblade', pw = { dps = 0.33 * k }, onAttack = function(b, f, t) f.st.tw = (f.st.tw or 0) + 1; if f.st.tw % 3 == 0 then b:damage(f, t, f.atk * k, { kind = 'atk', canCrit = true }) end end }) end),
  C('spellspear', '마력의 창', '🔱', { 'sword', 'crystal' }, function(k) return '기본 공격이 마나를 ' .. n(5 * k) .. ' 더 채운다.' end,
    function(f, k) own(f, { id = 'spellspear', pw = { skill = 0.5 * k }, onAttack = function(_, f) if f.maxMana > 0 then f.mana = f.mana + 5 * k end end }) end),
  C('lastblade', '최후의 칼날', '🗡️', { 'sword', 'charm' }, function(k) return '체력이 처음 절반 아래로 떨어지면 공격력 +' .. n(30 * k) .. '%, 최대 체력 ' .. n(25 * k) .. '% 보호막.' end,
    function(f, k) own(f, { id = 'lastblade', pw = { atk = 0.15 * k, ehp = 0.25 * k }, onDamaged = function(b, f)
      if once(f, 'lb', f.hp < f.maxHp / 2) then f.atk = f.atk * (1 + 0.3 * k); f.shield = f.shield + f.maxHp * 0.25 * k; b:label(f, '최후의 칼날!', '#ff8a65') end
    end }) end),
  C('flameblade', '불꽃 대검', '🔥', { 'sword', 'rune' }, function(k) return '기본 공격 시 ' .. n(min(100, 30 * k)) .. '% 확률로 주변 폭발 (공격력 120%), 맞은 적은 3초 동안 1초마다 공격력 ' .. n(30 * k) .. '% 화상.' end,
    function(f, k) own(f, {
      id = 'rune', pw = { dps = min(1, 0.3 * k) * (1.2 + 0.9 * k) * 1.5 }, -- 폭발 + 화상 세 번
      onAttack = function(b, f, t)
        if b:r() >= min(1, 0.3 * k) then return end
        b:count('rune', t)
        blast(b, f, t.x, t.y, 1.2, 1.2, function(e)
          for d = 1, 3 do b:later(d, function() b:damage(f, e, f.atk * 0.3 * k, { kind = 'proc' }) end) end
        end)
      end,
    }) end, SR),
  C('awaken', '각성의 검', '✨', { 'sword', 'ring' }, function(k) return '스킬을 쓸 때마다 공격력 +' .. n(8 * k) .. '% (10번까지).' end,
    function(f, k) own(f, { id = 'awaken', pw = { atk = 0.2 * k }, onCast = function(_, f)
      if f.st.aw0 == nil then f.st.aw0 = f.atk end
      if (f.st.aw or 0) < 10 then f.st.aw = (f.st.aw or 0) + 1; f.atk = f.atk + f.st.aw0 * 0.08 * k end
    end }) end),

  -- 깃털
  C('charger', '돌격대의 흉갑', '🛡️', { 'feather', 'helm' }, function(k) return '전투 시작 후 5초 동안 공격 속도 +' .. n(60 * k) .. '%, 방어력 +' .. n(40 * k) .. '.' end,
    function(f, k) f.buffs[#f.buffs + 1] = { t = 5, as = 0.6 * k, armor = 40 * k } end),
  C('thunderdagger', '번개 단검', '⚡', { 'feather', 'crystal' }, function(k) return '세 번째 공격마다 번개가 적 넷에게 튕긴다 (공격력 ' .. n(60 * k) .. '%).' end,
    function(f, k) own(f, {
      id = 'thunderdagger', pw = { dps = 0.8 * k },
      onAttack = function(b, f, t)
        f.st.td = (f.st.td or 0) + 1
        if f.st.td % 3 ~= 0 then return end
        local px, py = f.x, f.y
        local list = { t }
        for _, e in ipairs(b:nearestN(t.x, t.y, t.side, 3, 3, t)) do list[#list + 1] = e end
        for _, e in ipairs(list) do
          b:emit({ k = 'line', x1 = px, y1 = py, x2 = e.x, y2 = e.y, color = '#9be7ff' })
          b:damage(f, e, f.atk * 0.6 * k, { kind = 'proc' })
          px, py = e.x, e.y
        end
      end,
    }) end),
  C('hunterfang', '사냥꾼의 이빨', '🐺', { 'feather', 'fang' }, function(k) return '적을 처치할 때마다 체력 ' .. n(20 * k) .. '% 회복, 공격 속도 +' .. n(10 * k) .. '% (전투 동안).' end,
    function(f, k) own(f, { id = 'hunterfang', pw = { as = 0.15 * k, ehp = 0.2 * k }, onKill = function(b, f) b:heal(f, f.maxHp * 0.2 * k); f.asBonus = f.asBonus + 0.1 * k end }) end),
  C('brokenwing', '깨진 날개 부적', '🪶', { 'feather', 'charm' }, function(k) return '보호막이 처음 다 깨지면 4초 동안 공격 속도 +' .. n(80 * k) .. '%.' end,
    function(f, k) own(f, { id = 'brokenwing', pw = { as = 0.2 * k }, onDamaged = function(b, f) if once(f, 'bw', f.shield <= 0) then f.buffs[#f.buffs + 1] = { t = 4, as = 0.8 * k }; b:label(f, '날개!', '#b6f36b') end end }) end),
  C('arcarrow', '마력 깃 화살', '🏹', { 'feather', 'ring' }, function(k) return '스킬을 쓸 때마다 3초 동안 공격 속도 +' .. n(50 * k) .. '%.' end,
    function(f, k) own(f, { id = 'arcarrow', pw = { as = 0.2 * k }, onCast = function(_, f) f.buffs[#f.buffs + 1] = { t = 3, as = 0.5 * k } end }) end),

  -- 투구
  C('sagehelm', '현자의 투구', '🧙', { 'helm', 'crystal' }, function(k) return '스킬을 쓸 때마다 방어력 +' .. n(10 * k) .. ' (10번까지).' end,
    function(f, k) own(f, { id = 'sagehelm', pw = { armor = 30 * k }, onCast = function(_, f) if (f.st.sg or 0) < 10 then f.st.sg = (f.st.sg or 0) + 1; f.armor = f.armor + 10 * k end end }) end),
  C('stoneheart', '단단한 심장', '🪨', { 'helm', 'dice' }, function(k) return '체력이 처음 절반 아래로 떨어지기 전까지 방어력 +' .. n(40 * k) .. '.' end,
    function(f, k)
      f.armor = f.armor + 40 * k
      -- pw: 시작 방어력에 든 +40이 절반쯤만 간다
      own(f, { id = 'stoneheart', pw = { armor = -20 * k }, onDamaged = function(_, f) if once(f, 'sh', f.hp < f.maxHp / 2) then f.armor = f.armor - 40 * k end end })
    end),
  C('regen', '재생의 갑옷', '💚', { 'helm', 'fang' }, function(k) return '기본 공격마다 잃은 체력의 ' .. n(4 * k) .. '%를 회복한다.' end,
    function(f, k) own(f, { id = 'regen', pw = { atkHeal = 0.02 * k }, onAttack = function(b, f) b:heal(f, (f.maxHp - f.hp) * 0.04 * k) end }) end),
  C('sunfire', '불타는 갑주', '🔥', { 'helm', 'rune' }, function(k) return '2초마다 주변 적에게 각자 최대 체력 ' .. n(2 * k) .. '% 화염 피해.' end,
    function(f, k) own(f, {
      id = 'sunfire', pw = { hpDps = 0.015 * k }, -- 적 체력 비례: 제 체력과 비슷하다고 본다
      onBegin = function(b, f)
        local tick
        tick = function()
          if not f.alive or b.done then return end
          b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.6, color = '#ff7043', style = 'fire' })
          for _, e in ipairs(b:inRadius(f.x, f.y, 1.6, foeSide(f))) do b:damage(f, e, e.maxHp * 0.02 * k, { kind = 'proc', noMult = true }) end
          b:later(2, tick)
        end
        b:later(2.5, tick)
      end,
    }) end, SR),
  C('quakeshield', '진동의 방패', '🛡️', { 'helm', 'ring' }, function(k) return '스킬을 쓸 때마다 주변 적이 ' .. n(0.8 * k) .. '초 기절한다.' end,
    function(f, k) own(f, {
      id = 'quakeshield', pw = { ehp = 0.1 * k },
      onCast = function(b, f)
        b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.6, color = '#c9a36b', style = 'earth' })
        for _, e in ipairs(b:inRadius(f.x, f.y, 1.6, foeSide(f))) do e.stunT = max(e.stunT, 0.8 * k) end
      end,
    }) end),

  -- 수정
  C('sagestone', '현자의 보석', '🔮', { 'crystal', 'dice' }, function(k) return '스킬 피해 +' .. n(35 * k) .. '%.' end, function(f, k) f.spell = f.spell + 0.35 * k end),
  C('salvation', '구원의 수정', '💠', { 'crystal', 'fang' }, function(k) return '스킬 피해의 ' .. n(25 * k) .. '%만큼 체력 비율이 가장 낮은 아군을 회복한다.' end,
    function(f, k) own(f, { id = 'salvation', pw = { ehp = 0.1 * k }, onHit = function(b, f, _, dealt, info)
      if info.kind == 'skill' then local a = weakAlly(b, f); if a then b:heal(a, dealt * 0.25 * k) end end
    end }) end),
  C('hymn', '수호의 성가', '🎶', { 'crystal', 'charm' }, function(k) return '스킬을 쓸 때마다 주변 아군에게 각자 최대 체력 ' .. n(12 * k) .. '% 보호막.' end,
    function(f, k) own(f, {
      id = 'hymn', pw = { castHeal = 0.24 * k },
      onCast = function(b, f)
        b:emit({ k = 'ring', x = f.x, y = f.y, r = 2.2, color = '#7fb4ff', style = 'shield' })
        for _, a in ipairs(b:inRadius(f.x, f.y, 2.2, f.side)) do a.shield = a.shield + a.maxHp * 0.12 * k end
      end,
    }) end),

  -- 주사위
  C('vampdice', '흡혈귀의 주사위', '🧛', { 'dice', 'fang' }, function(k) return '치명타로 준 피해의 ' .. n(30 * k) .. '%를 더 회복한다.' end,
    function(f, k) own(f, { id = 'vampdice', pw = { ls = f.crit * 0.3 * k }, onCrit = function(b, f, _, dealt) b:heal(f, dealt * 0.3 * k) end }) end),
  C('luckcharm', '행운의 방패부', '🍀', { 'dice', 'charm' }, function(k) return '치명타마다 최대 체력 ' .. n(3 * k) .. '% 보호막 (최대 체력만큼까지).' end,
    function(f, k) own(f, { id = 'luckcharm', pw = { atkHeal = f.crit * 0.03 * k }, onCrit = function(_, f) f.shield = min(f.maxHp, f.shield + f.maxHp * 0.03 * k) end }) end),
  C('emberdice', '불씨 주사위', '🎆', { 'dice', 'rune' }, function(k) return '기본 공격이 치명타면 반드시 폭발한다 (공격력 ' .. n(120 * k) .. '%).' end,
    function(f, k) own(f, { id = 'emberdice', pw = { dps = min(1, f.crit) * 1.8 * k }, onCrit = function(b, f, t, _, info) if info.kind == 'atk' then b:count('rune', t); blast(b, f, t.x, t.y, 1.2, 1.2 * k) end end }) end),

  -- 송곳니·부적·룬
  C('bloodrune', '피의 룬', '🩸', { 'fang', 'rune' }, function(k) return '기본 공격 시 ' .. n(min(100, 30 * k)) .. '% 확률로 주변 폭발 (공격력 120%), 그때마다 주변 아군이 최대 체력 ' .. n(4 * k) .. '% 회복.' end,
    function(f, k) own(f, boom(min(1, 0.3 * k), 1.2, function(b, f) for _, a in ipairs(b:inRadius(f.x, f.y, 2.2, f.side)) do b:heal(a, a.maxHp * 0.04 * k) end end)) end, SR),
  C('lifering', '생명 반지', '💞', { 'fang', 'ring' }, function(k) return '스킬을 쓸 때마다 체력 ' .. n(10 * k) .. '% 회복.' end,
    function(f, k) own(f, { id = 'lifering', pw = { castHeal = 0.1 * k }, onCast = function(b, f) b:heal(f, f.maxHp * 0.1 * k) end }) end),
  C('bombcharm', '폭약 부적', '💣', { 'charm', 'rune' }, function(k) return '보호막이 처음 다 깨지면 주변이 크게 폭발한다 (공격력 ' .. n(300 * k) .. '%).' end,
    function(f, k) own(f, { id = 'bombcharm', pw = { dps = 0.15 * k }, onDamaged = function(b, f) if once(f, 'bc', f.shield <= 0) then blast(b, f, f.x, f.y, 1.8, 3 * k); b:emit({ k = 'shake', v = 5 }) end end }) end),
  C('guardring', '수호의 반지', '💍', { 'charm', 'ring' }, function(k) return '스킬을 쓸 때마다 최대 체력 ' .. n(8 * k) .. '% 보호막.' end,
    function(f, k) own(f, { id = 'guardring', pw = { castHeal = 0.08 * k }, onCast = function(_, f) f.shield = f.shield + f.maxHp * 0.08 * k end }) end),
  C('manarune', '마나의 룬', '📜', { 'rune', 'ring' }, function(k) return '기본 공격 시 ' .. n(min(100, 30 * k)) .. '% 확률로 주변 폭발 (공격력 120%), 폭발할 때마다 마나 +' .. n(8 * k) .. '.' end,
    function(f, k) own(f, boom(min(1, 0.3 * k), 1.2, function(_, f) if f.maxMana > 0 then f.mana = f.mana + 8 * k end end)) end, SR),

  -- 같은 재료 둘: 재료 효과 두 배 + 고유 효과
  C('bloodsword', '피에 젖은 대검', '🗡️', { 'sword', 'sword' }, function(k) return '적을 처치할 때마다 공격력 +' .. n(10 * k) .. '% (전투 동안).' end,
    function(f, k) own(f, { id = 'bloodsword', pw = { atk = 0.15 * k }, onKill = function(_, f)
      if f.st.bs0 == nil then f.st.bs0 = f.atk end
      f.atk = f.atk + f.st.bs0 * 0.1 * k
    end }) end),
  C('crossbow', '쌍발 석궁', '🏹', { 'feather', 'feather' }, function(k) return '기본 공격이 근처 다른 적 하나에게도 날아간다 (공격력 ' .. n(50 * k) .. '%).' end,
    function(f, k) own(f, {
      id = 'crossbow', pw = { dps = 0.4 * k },
      onAttack = function(b, f, t)
        local o = b:nearest(t.x, t.y, t.side, function(e) return e ~= t end, 3)
        if not o then return end
        b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = o.x, y2 = o.y, color = '#b6f36b' })
        b:damage(f, o, f.atk * 0.5 * k, { kind = 'proc' })
      end,
    }) end),
  C('thornmail', '가시 갑주', '🌵', { 'helm', 'helm' }, function(k) return '받은 피해의 ' .. n(25 * k) .. '%를 공격자에게 되돌린다 (0.3초마다).' end,
    function(f, k) own(f, {
      id = 'thornmail', pw = { hpDps = 0.017 * k },
      onDamaged = function(b, f, src, dealt)
        if not (src and src.alive) or src.side == f.side or b.t < (f.st.th or 0) then return end
        f.st.th = b.t + 0.3
        b:reflect(f, src, dealt * 0.25 * k)
      end,
    }) end),
  C('wellspring', '끝없는 샘', '⛲', { 'crystal', 'crystal' }, function(k) return '스킬을 쓰면 마나 ' .. n(30 * k) .. '%를 돌려받는다.' end,
    function(f, k) own(f, { id = 'wellspring', pw = { skill = 1 / (1 - min(0.9, 0.3 * k)) - 1 }, onCast = function(_, f, info) if not info.ring and not info.echo then f.mana = f.mana + f.maxMana * 0.3 * k end end }) end),
  C('fatedice', '운명의 패', '🃏', { 'dice', 'dice' }, function(k) return '치명타 확률이 100%를 넘으면 넘친 1%마다 치명타 피해 +' .. n(k) .. '%.' end,
    function(f, k) own(f, { id = 'fatedice', pw = { overcrit = k }, onBegin = function(_, f) if f.crit > 1 then f.critDmg = f.critDmg + (f.crit - 1) * k; f.crit = 1 end end }) end),
  C('hungryfang', '굶주린 송곳니', '🦷', { 'fang', 'fang' }, function(k) return '체력이 처음 40% 아래로 떨어지면 4초 동안 흡혈 +' .. n(100 * k) .. '%.' end,
    function(f, k) own(f, { id = 'hungryfang', pw = { drain = 4 * k }, onDamaged = function(b, f)
      if once(f, 'hf', f.hp < f.maxHp * 0.4) then
        f.lifesteal = f.lifesteal + k
        b:label(f, '굶주림!', '#ff5252')
        b:later(4, function() f.lifesteal = f.lifesteal - k end)
      end
    end }) end),
  C('angelcharm', '수호천사의 부적', '😇', { 'charm', 'charm' }, function(k) return '전투 시작 시 주변 아군도 각자 최대 체력 ' .. n(20 * k) .. '% 보호막.' end,
    function(f, k) own(f, { id = 'angelcharm', pw = { ehp = 0.3 * k }, onBegin = function(b, f)
      for _, a in ipairs(b:inRadius(f.x, f.y, 2.5, f.side)) do if a ~= f then a.shield = a.shield + a.maxHp * 0.2 * k end end
    end }) end),
  C('chainbomb', '연쇄 폭약', '🧨', { 'rune', 'rune' }, function() return '폭발로 쓰러진 적 자리에서 다시 폭발한다 (3번까지 이어진다).' end,
    function(f, k)
      local chain
      chain = function(b, f, x, y, depth)
        blast(b, f, x, y, 1.2, 1.2, function(e)
          if not e.alive and depth < 3 then b:later(0.15, function() if f.alive then chain(b, f, e.x, e.y, depth + 1) end end) end
        end)
      end
      own(f, { id = 'rune', pw = { dps = min(1, 0.6 * k) * 1.2 * 1.5 * 1.2 }, onAttack = function(b, f, t) if b:r() >= min(1, 0.6 * k) then return end; b:count('rune', t); chain(b, f, t.x, t.y, 0) end })
    end, SR),
  C('bondring', '연대의 반지', '🤝', { 'ring', 'ring' }, function(k) return '스킬을 쓰면 가장 가까운 아군 ' .. n(k) .. '명도 스킬을 한 번 쓴다.' end,
    function(f, k) own(f, {
      id = 'bondring', pw = { skill = 0.7 * k },
      onCast = function(b, f, info)
        if info.ring or info.echo then return end
        for _, a in ipairs(b:nearestN(f.x, f.y, f.side, k, 9, f)) do
          if a.tpl.skill and not a.summoned then b:later(0.3, function() b:recast(a, { ring = true }) end) end
        end
      end,
    }) end, { dbl = 1 }),
}

-- 같은 재료 둘은 재료 효과 두 배 (쌍둥이 반지 둘만 한 번: 무한의 고리와 겹치지 않게). 이때 skip은 보지 않는다 (TS와 같게)
local function parts(c, k)
  if c.from[1] == c.from[2] then return { { c.from[1], k * (c.dbl or 2) } } end
  local out = {}
  for _, x in ipairs(c.from) do if x ~= c.skip then out[#out + 1] = { x, k } end end
  return out
end
local function comboDesc(c, k)
  local a = {}
  for i, p in ipairs(parts(c, k)) do a[i] = BASE[p[1]].text(p[2]) end
  return table.concat(a, ', ') .. '. ' .. c.text(k)
end
local function comboFx(c, k)
  return function(f)
    for _, p in ipairs(parts(c, k)) do BASE[p[1]].fx(f, p[2]) end
    c.fx(f, k)
  end
end

M.COMBOS, M.RADIANTS = {}, {}
for i, c in ipairs(SPECS) do
  M.COMBOS[i] = { id = c.id, name = c.name, emoji = c.emoji, from = c.from, desc = comboDesc(c, 1), apply = comboFx(c, 1) }
  -- 찬란한 아이템: 조합 아이템의 모든 수치 두 배 (재료도 그대로라 ★3 진화 짝으로도 쓰인다)
  M.RADIANTS[i] = { id = 'rad_' .. c.id, name = '찬란한 ' .. c.name, emoji = c.emoji, from = c.from, tier = 'radiant', base = c.id, desc = comboDesc(c, 2), apply = comboFx(c, 2) }
end

-- ── 보물(옛 유물): 조합되지 않는 고유 아이템. 보물 창고를 완벽히 털거나 고대의 대장간에서 얻는다
local function R(id, name, emoji, desc, apply) return { id = id, name = name, emoji = emoji, desc = desc, apply = apply, tier = 'relic' } end
local function strongest(b, side, key)
  return B.sort(b:alive(side), function(x, y) return y[key] - x[key] end)[1]
end
M.RELICS = {
  R('lantern', '정지의 등불', '🏮', '체력이 처음 40% 아래로 떨어지면 2.5초 동안 무적이 되고 마나가 가득 찬다.',
    function(f) own(f, { id = 'lantern', pw = { ehp = 0.2 }, onDamaged = function(b, f)
      if once(f, 'ln', f.hp < f.maxHp * 0.4) then f.invulnT = 2.5; f.mana = f.maxMana; b:label(f, '시간 정지!', '#ffd54a') end
    end }) end),
  R('cloak', '분열의 외투', '🧥', '쓰러지면 능력치 50%인 분신 둘로 갈라진다.',
    function(f) own(f, {
      id = 'cloak', pw = { ehp = 0.5 }, -- 50% 분신 둘
      onDeath = function(b, d)
        for _, dy in ipairs({ -0.35, 0.35 }) do
          b:summon(d.side, d.tpl, d.x, d.y + dy, { maxHp = d.maxHp * 0.5, atk = d.atk * 0.5, as = d.as, range = d.range, crit = d.crit, critDmg = d.critDmg })
        end
        b:emit({ k = 'ring', x = d.x, y = d.y, r = 1, color = '#c9b6ff', style = 'dark' })
      end,
    }) end),
  R('gloves', '떠돌이 장인의 장갑', '🧤', '전투마다 무작위 조합 아이템 둘의 효과를 얻는다. 무엇이 나올지는 매번 바뀐다.',
    function(f) own(f, {
      id = 'gloves', pw = { dps = 0.3, ehp = 0.15 }, -- 무작위 조합 둘의 평균 어림
      onBegin = function(b, f)
        local pool = {}
        for i, c in ipairs(M.COMBOS) do pool[i] = c end
        local got = {}
        for i = 1, 2 do got[i] = table.remove(pool, floor(b:r() * #pool) + 1) end
        for _, c in ipairs(got) do c.apply(f) end -- 새로 붙은 훅의 onBegin은 start()가 이어서 부른다
        b:later(0.6, function() b:label(f, got[1].name .. ' · ' .. got[2].name, '#dad45e') end)
      end,
    }) end),
  R('prism', '일곱 빛의 결정', '🌈', '대검·깃털·투구·수정·주사위·송곳니·부적의 효과를 각각 40%씩 얻는다.',
    function(f) for _, x in ipairs({ 'sword', 'feather', 'helm', 'crystal', 'dice', 'fang', 'charm' }) do BASE[x].fx(f, 0.4) end end),
  R('cursed', '저주받은 대검', '☠️', '공격력 +150%. 대신 기본 공격마다 최대 체력 3%를 잃는다 (체력 1 아래로는 떨어지지 않는다).',
    function(f) f.atk = f.atk * 2.5; own(f, { id = 'cursed', pw = { atkHeal = -0.03 }, onAttack = function(_, f) f.hp = max(1, f.hp - f.maxHp * 0.03) end }) end),
  R('angel', '천사의 깃펜', '🪶', '처음 쓰러질 때 2초 동안 무적으로 버틴 뒤 체력 60%로 일어난다.',
    function(f) own(f, {
      id = 'angel', pw = { ehp = 0.7 },
      onLethal = function(b, f)
        if f.st.angel then return false end
        f.st.angel = 1
        f.invulnT = 2
        f.stunT = 2
        b:label(f, '천사의 가호', '#fff6a6')
        b:later(2, function()
          if f.alive then b:heal(f, f.maxHp * 0.6); b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.2, color = '#fff6a6', style = 'holy' }) end
        end)
        return true
      end,
    }) end),
  R('scope', '매의 눈 망원경', '🔭', '사거리 +2칸. 기본 공격 피해가 대상과 1칸 떨어질 때마다 +10%.',
    function(f)
      f.range = f.range + 2
      own(f, { id = 'scope', pw = { dps = 0.08 * f.range }, onHit = function(b, f, t, dealt, info)
        if info.kind == 'atk' then b:damage(f, t, dealt * 0.1 * hypot(t.x - f.x, t.y - f.y), { kind = 'proc', noMult = true }) end
      end })
    end),
  R('bigpotion', '거인의 물약', '🧪', '몸집이 커지고 체력 +120%. 기본 공격이 주변 적에게도 50% 피해를 준다.',
    function(f)
      f.size = f.size * 1.3
      f.maxHp = f.maxHp * 2.2
      own(f, { id = 'bigpotion', pw = { dps = 0.4 }, onAttack = function(b, f, t)
        for _, e in ipairs(b:inRadius(t.x, t.y, 1, t.side)) do if e ~= t then b:damage(f, e, f.atk * 0.5, { kind = 'proc' }) end end
      end })
    end),
  R('bloodvial', '흡혈귀의 혈청', '🍷', '흡혈 40%. 흡혈로 회복하는 만큼 체력 비율이 가장 낮은 아군도 회복한다.',
    function(f)
      f.lifesteal = f.lifesteal + 0.4
      own(f, { id = 'bloodvial', pw = { ehp = 0.1 }, onHit = function(b, f, _, dealt) local a = weakAlly(b, f); if a then b:heal(a, dealt * f.lifesteal) end end })
    end),
  R('spring', '가속 태엽', '⚙️', '스킬을 쓸 때마다 다음 스킬에 필요한 마나 -15% (원래의 40%까지).',
    function(f) own(f, { id = 'spring', pw = { skill = 0.4 }, onCast = function(_, f, info)
      if info.ring or info.echo then return end
      if f.st.mm0 == nil then f.st.mm0 = f.maxMana end
      f.maxMana = max(f.st.mm0 * 0.4, f.maxMana * 0.85)
    end }) end),
  R('crown', '황금 왕관', '👑', '이 유닛을 배치한 채 전투에서 이기면 골드 +3.', function() end),
  R('trident', '결투자의 삼지창', '🔱', '전투가 시작되면 체력이 가장 높은 적에게 뛰어들고, 그 적에게 주는 피해 +60%.',
    function(f) own(f, {
      id = 'trident', pw = { dps = 0.3 },
      onBegin = function(b, f)
        local t = strongest(b, foeSide(f), 'maxHp')
        if not t then return end
        f.st.duel = t.uid
        b:later(0.6, function()
          if not f.alive or not t.alive then return end
          b:teleport(f, t.x - (f.side == 0 and 0.6 or -0.6), t.y)
          f.target = t
          f.retarget = 99
        end)
      end,
      onHit = function(b, f, t, dealt, info) if info.kind ~= 'proc' and t.uid == f.st.duel then b:damage(f, t, dealt * 0.6, { kind = 'proc', noMult = true }) end end,
    }) end),
  -- 동방 보물: 사건 '동방에서 온 상인'에서도 나온다
  R('gourd', '취권 호리병', '🍶', '4초마다 술을 들이켜 체력 10%를 회복하고 3초간 공격 속도 +40%.',
    function(f) own(f, {
      id = 'gourd', pw = { regen = 0.025, as = 0.3 },
      onBegin = function(b, f)
        local sip
        sip = function()
          if not f.alive or b.done then return end
          b:heal(f, f.maxHp * 0.1)
          f.buffs[#f.buffs + 1] = { t = 3, as = 0.4 }
          b:later(4, sip)
        end
        b:later(4, sip)
      end,
    }) end),
  R('seal', '전국 옥새', '💠', '이 유닛이 동방 특성을 얻고 (시너지 인원에 센다) 기본 공격 15%를 피한다.',
    function(f)
      local has = false
      for _, t in ipairs(f.traits) do if t == 'east' then has = true end end
      if not has then f.traits[#f.traits + 1] = 'east' end
      f.dodge = f.dodge + 0.15
    end),
  R('talisman', '봉인 부적', '📜', '전투가 시작되면 공격력이 가장 높은 적을 3초 동안 기절시킨다 (보스는 1.5초).',
    function(f) own(f, {
      id = 'talisman', pw = { ehp = 0.1 },
      onBegin = function(b, f)
        b:later(0.1, function()
          local t = strongest(b, foeSide(f), 'atk')
          if not f.alive or not t then return end
          t.stunT = max(t.stunT, t.boss and 1.5 or 3)
          b:label(t, '봉인!', '#dad45e')
        end)
      end,
    }) end),
}

M.HIDDEN = {}
for _, i in ipairs(M.RELICS) do M.HIDDEN[#M.HIDDEN + 1] = i end
for _, i in ipairs(M.RADIANTS) do M.HIDDEN[#M.HIDDEN + 1] = i end
M.ITEM = {}
for _, list in ipairs({ M.ITEMS, M.COMBOS, M.HIDDEN }) do for _, i in ipairs(list) do M.ITEM[i.id] = i end end
-- 도구: 유닛에 끼우지 않고 쓰는 소모품 (LÖVE판 뽑기 원정에서만 나온다 — core/run.lua equip·rollOffers·rollRewards)
M.REMOVER = 'remover'
M.ITEM.remover = { id = 'remover', name = '아이템 회수기', emoji = '🧲', tool = true,
  desc = '유닛에 끌어다 놓으면 그 유닛이 낀 아이템을 모두 아이템 칸으로 돌려준다 (조합 아이템은 조합된 채로). 쓰면 사라진다' }
-- 물약: 유닛에 끌어다 놓으면 그 유닛의 능력치가 영구히 오른다 (유닛의 아이템 3칸을 쓰지 않는다). up = 유닛 u.up 의 키
M.POTIONS = {
  { id = 'p_hp', name = '생명의 물약', emoji = '❤', up = 'hp', n = 0.2, stat = '체력' },
  { id = 'p_atk', name = '힘의 물약', emoji = '💪', up = 'atk', n = 0.15, stat = '공격력' },
  { id = 'p_as', name = '신속의 물약', emoji = '💨', up = 'as', n = 0.15, stat = '공격 속도' },
}
for _, p in ipairs(M.POTIONS) do
  p.tool = true
  p.desc = ('유닛에 끌어다 놓으면 그 유닛의 %s이 영구히 +%d%%. 유닛의 아이템 칸을 쓰지 않고, 쓰면 사라진다'):format(p.stat, floor(p.n * 100 + 0.5))
  M.ITEM[p.id] = p
end
-- 훈련 교본 (확장의 훈련장 사건): 고른 유닛 하나의 모든 능력치 영구 +30% (u.bonus)
M.ITEM.drillbook = { id = 'drillbook', name = '훈련 교본', emoji = '📖', tool = true, bonus = 0.3,
  desc = '유닛에 끌어다 놓으면 그 유닛의 체력·공격력이 영구히 +30%. 유닛의 아이템 칸을 쓰지 않고, 쓰면 사라진다' }
function M.isBase(id) return BASE[id] ~= nil end
function M.recipeOf(a, b)
  for _, c in ipairs(M.COMBOS) do
    if (c.from[1] == a and c.from[2] == b) or (c.from[1] == b and c.from[2] == a) then return c end
  end
end

-- 재료가 모이면 합친다 (앞에서부터, 이미 합친 아이템은 재료가 아니다)
function M.combine(items)
  local out = {}
  for i, v in ipairs(items) do out[i] = v end
  local again = true
  while again do
    again = false
    for i = 1, #out do
      for j = i + 1, #out do
        local c = M.recipeOf(out[i], out[j])
        if c then
          table.remove(out, j)
          out[i] = c.id
          again = true
          break
        end
      end
      if again then break end
    end
  end
  return out
end

return M
