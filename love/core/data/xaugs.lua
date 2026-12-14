-- 새 증강체 18 (LÖVE판 확장, docs/EXPANSION.md). 원정 규칙에 닿는 것(골드·경험치·상점 확률·특성 개수)은 run.lua가 id로 확인한다
return function(M, U, T)
  local is = T.is
  local function each(b, side, pred, fn) for _, f in ipairs(b:alive(side)) do if pred(f) then fn(f) end end end
  local function all() return true end
  local function cost(f) return f.tpl.cost or 0 end
  local list = {
    { id = 'goldenegg', name = '황금 알', emoji = '🥚', rarity = 2, desc = '상점에 5골드 유닛이 나올 확률 +5%p (레벨 4부터).' },
    { id = 'bigspender', name = '큰손', emoji = '💰', rarity = 1, desc = '4·5골드 유닛 체력 +25%.',
      mod = function() return { id = 'bigspender', onStart = function(b, side) each(b, side, function(f) return cost(f) >= 4 end, function(f) f.maxHp = f.maxHp * 1.25; f.hp = f.maxHp end) end } end },
    { id = 'growthspurt', name = '급성장', emoji = '📈', rarity = 1, desc = '지휘 경험치 +12.', onPick = function(c) c.xp(12) end },
    { id = 'uniquex2', name = '고유의 힘', emoji = '💠', rarity = 3, desc = '5골드 고유 특성 효과 2배.' },
    { id = 'bondhint', name = '인연 탐지', emoji = '🔍', rarity = 1, desc = '숨은 인연 하나의 유닛을 알려 주고 골드 +4.',
      onPick = function(c) c.gold(4); c.bondHint() end },
    { id = 'classpeak', name = '계열의 정점', emoji = '🏔️', rarity = 2, desc = '가장 높은 계열 특성(수호·비전·사냥·그림자·투사·신관·소환사·포격수) 개수 +1.' },
    { id = 'originblood', name = '출신의 피', emoji = '🩸', rarity = 2, desc = '가장 높은 출신 특성(망령·야수·용족·엘프·드워프·천상) 개수 +1.' },
    { id = 'smallgiant', name = '작은 거인', emoji = '🐜', rarity = 1, desc = '1·2골드 유닛 공격력 +30%.',
      mod = function() return { id = 'smallgiant', onStart = function(b, side) each(b, side, function(f) return cost(f) >= 1 and cost(f) <= 2 end, function(f) f.atk = f.atk * 1.3 end) end } end },
    { id = 'elitedrill', name = '정예 훈련', emoji = '🎖️', rarity = 1, desc = '★2 이상 유닛 체력·공격력 +15%.',
      mod = function() return { id = 'elitedrill', onStart = function(b, side) each(b, side, function(f) return (f.star or 1) >= 2 end, function(f) f.maxHp = f.maxHp * 1.15; f.hp = f.maxHp; f.atk = f.atk * 1.15 end) end } end },
    { id = 'goldmine', name = '금광', emoji = '⛏️', rarity = 2, desc = '라운드마다 골드 +2.' },
    { id = 'freeroll', name = '공짜 새로고침', emoji = '🎲', rarity = 1, desc = '라운드마다 무료 새로고침 2회.' },
    { id = 'dragonhoard', name = '용의 보물', emoji = '🪙', rarity = 2, fit = { 'dragon' }, desc = '용족 유닛 공격력 +20%. 이기면 판 위 용족 수만큼 골드 (3까지).',
      mod = function() return { id = 'dragonhoard', onStart = function(b, side) each(b, side, function(f) return is(f, 'dragon') end, function(f) f.atk = f.atk * 1.2 end) end } end },
    { id = 'feast', name = '대연회', emoji = '🍖', rarity = 1, desc = '아군 전원 최대 체력 +200.',
      mod = function() return { id = 'feast', onStart = function(b, side) each(b, side, all, function(f) f.maxHp = f.maxHp + 200; f.hp = f.maxHp end) end } end },
    { id = 'vanguard', name = '선봉', emoji = '🛡️', rarity = 1, desc = '맨 앞줄(적과 가까운 세로줄) 유닛 방어력 +40.',
      mod = function() return { id = 'vanguard', onStart = function(b, side)
        local front
        for _, f in ipairs(b:alive(side)) do if not front or (side == 0 and f.x > front or side == 1 and f.x < front) then front = f.x end end
        each(b, side, function(f) return math.abs(f.x - front) < 0.5 end, function(f) f.armor = f.armor + 40 end) end } end },
    { id = 'rearguard', name = '후방 지원', emoji = '📯', rarity = 1, desc = '맨 뒷줄 유닛 스킬 피해 +25%, 마나 +20으로 시작.',
      mod = function() return { id = 'rearguard', onStart = function(b, side)
        local back
        for _, f in ipairs(b:alive(side)) do if not back or (side == 0 and f.x < back or side == 1 and f.x > back) then back = f.x end end
        each(b, side, function(f) return math.abs(f.x - back) < 0.5 end, function(f) f.spell = f.spell + 0.25; if f.maxMana > 0 then f.mana = f.mana + 20 end end) end } end },
    { id = 'finisher', name = '마지막 일격', emoji = '🔪', rarity = 2, desc = '아군의 공격이 체력 12% 아래인 적(보스 제외)을 바로 쓰러뜨린다.',
      mod = function() return { id = 'finisher', onHit = function(b, f, t)
        if t.alive and not t.boss and t.hp > 0 and t.hp < t.maxHp * 0.12 then b:label(t, '마무리!', '#ff6060'); b:damage(f, t, t.hp + t.shield + 1, { kind = 'proc', noMult = true }) end
      end } end },
    { id = 'seedoflife', name = '세계수의 씨앗', emoji = '🌰', rarity = 1, desc = '전투 시작 때 아군 전원 최대 체력 20% 보호막.',
      mod = function() return { id = 'seedoflife', onStart = function(b, side) each(b, side, all, function(f) f.shield = f.shield + f.maxHp * 0.2 end) end } end },
    { id = 'fivecrowns', name = '다섯 왕관', emoji = '👑', rarity = 2, desc = '5골드 유닛이 판에 있으면 아군 전원 공격 속도 +15%.',
      mod = function() return { id = 'fivecrowns', onStart = function(b, side)
        local any = false
        for _, f in ipairs(b:alive(side)) do if cost(f) == 5 then any = true end end
        if any then each(b, side, all, function(f) f.asBonus = f.asBonus + 0.15 end) end end } end },
  }
  for _, a in ipairs(list) do M.AUGMENTS[#M.AUGMENTS + 1] = a end
end
