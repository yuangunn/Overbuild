-- 확장 특성 (LÖVE판, core/extra.lua가 켜져 있을 때 traits.lua가 부른다): docs/EXPANSION.md
-- · 기존 계열(수호·비전·사냥·그림자)은 2/4/6/8명, 기존 출신(망령·야수)은 2/4/6명으로 늘린다. 1·2단계는 그대로이고 3·4단계 효과를 덧붙인다
-- · 새 계열 4 (투사·신관·소환사·포격수), 새 출신 4 (용족·엘프·드워프·천상), 새 테마 4 (발할라·장례·약탈·영웅시), 5골드 고유 특성 16
-- mod(tier, x): x = 문장 증강체가 있으면 2. 런 상태가 필요한 효과(영웅시의 연승)는 M.ctx(= buildBattle의 s)로 읽는다
return function(M, T, is)
  local floor, min, max = math.floor, math.min, math.max
  local Ux = require 'core.data.units' -- 소환물 틀 (SPRITE_S·TURRET·MUMMY)

  -- 두 훅 묶음을 하나로: 같은 훅이면 앞의 것 다음에 뒤의 것을 부른다 (onLethal은 하나라도 참이면 참)
  local function merge(a, b)
    local o = { id = a.id }
    for _, m in ipairs({ a, b }) do
      for k, fn in pairs(m) do
        if type(fn) == 'function' then
          local prev = o[k]
          if not prev then o[k] = fn
          elseif k == 'onLethal' then o[k] = function(...) return prev(...) or fn(...) end
          else o[k] = function(...) prev(...); fn(...) end end
        end
      end
    end
    return o
  end
  M.merge = merge

  -- 동방(웹판에도 있는 특성): 확장에서는 적이 약해진 만큼 낮춘다 (웹판 수치는 traits.lua 그대로)
  T.east.desc = { '동방 유닛 회피 20%. 기본 공격을 피하면 공격자에게 공격력 100% 반격, 동방 유닛 스킬 피해 +10%.', '동방 유닛 회피 30%, 반격 150% (치명 가능), 피할 때마다 마나 +15, 스킬 피해 +25%. 다른 아군도 회피 10%.' }
  T.east.mod = function(tier, x) return {
    id = 'east',
    onStart = function(b, side)
      for _, f in ipairs(b:alive(side)) do
        local e = is(f, 'east')
        f.dodge = f.dodge + (e and (tier > 1 and 0.3 or 0.2) or (tier > 1 and 0.1 or 0)) * x
        if e then f.spell = f.spell + (tier > 1 and 0.25 or 0.1) * x end
      end
    end,
    onDodge = function(b, f, src)
      if not is(f, 'east') or not src.alive then return end
      b:damage(f, src, f.atk * (tier > 1 and 1.5 or 1.0) * x, { kind = 'proc', canCrit = tier > 1 })
      if tier > 1 and f.maxMana > 0 then f.mana = f.mana + 15 * f.manaGain end
    end,
  } end

  local function each(b, side, pred, fn) for _, f in ipairs(b:alive(side)) do if pred(f) then fn(f) end end end
  local function has(id) return function(f) return is(f, id) end end
  local function all() return true end
  -- 전투가 끝날 때까지 dt마다 fn (b:later로 이어 단다)
  local function every(b, dt, fn)
    local function tick() if b.done then return end fn(); b:later(dt, tick) end
    b:later(dt, tick)
  end
  local function strongest(b, side, pred)
    local best
    for _, f in ipairs(b:alive(side)) do if (not pred or pred(f)) and (not best or f.atk > best.atk) then best = f end end
    return best
  end
  local function lowest(b, side)
    local best
    for _, f in ipairs(b:alive(side)) do if not best or f.hp / f.maxHp < best.hp / best.maxHp then best = f end end
    return best
  end

  -- ── 기존 특성 3·4단계
  local function extend(id, tiers, descs, extra)
    local t = T[id]
    local base = t.mod
    t.tiers = tiers
    for i, d in ipairs(descs) do t.desc[#t.desc + 1] = d end
    t.mod = function(tier, x)
      if tier <= 2 then return base(tier, x) end
      return merge(base(2, x), extra(tier, x))
    end
  end
  extend('guard', { 2, 4, 6, 8 }, { '보호막 65%, 수호 유닛 방어력 +100.', '수호 유닛이 받는 피해 -25%, 모든 아군 방어력 +30.' }, function(tier, x) return {
    id = 'guard+',
    onStart = function(b, side)
      each(b, side, all, function(f)
        f.shield = f.shield + f.maxHp * 0.2 * x
        if is(f, 'guard') then f.armor = f.armor + 40 * x end
        if tier >= 4 then f.armor = f.armor + 30 * x; if is(f, 'guard') then f.buffs[#f.buffs + 1] = { t = 999, taken = 0.75 } end end
      end)
    end,
  } end)
  extend('arcane', { 2, 4, 6, 8 }, { '스킬 피해 +80%, 비전 유닛 마나 획득 +90%.', '비전 유닛은 마나 가득 찬 채로 시작하고, 아군 스킬 피해 +110%.' }, function(tier, x) return {
    id = 'arcane+',
    onStart = function(b, side)
      each(b, side, all, function(f) f.spell = f.spell + (tier >= 4 and 0.6 or 0.3) * x end)
      each(b, side, has('arcane'), function(f) f.manaGain = f.manaGain + 0.3 * x; if tier >= 4 then f.mana = f.maxMana end end)
    end,
  } end)
  extend('hunter', { 2, 4, 6, 8 }, { '사냥 유닛 공격 속도 +110%, 관통.', '공격 속도 +150%, 사냥 유닛 치명타 확률 +25%.' }, function(tier, x) return {
    id = 'hunter+',
    onStart = function(b, side)
      each(b, side, has('hunter'), function(f)
        f.asBonus = f.asBonus + (tier >= 4 and 0.8 or 0.4) * x
        if tier >= 4 then f.crit = f.crit + 0.25 * x end
      end)
    end,
  } end)
  extend('shadow', { 2, 4, 6, 8 }, { '치명타 피해 +150%.', '그림자 유닛이 적을 처치하면 1.5초 은신(피해 무시)하고 마나 +30.' }, function(tier, x) return {
    id = 'shadow+',
    onStart = function(b, side) each(b, side, has('shadow'), function(f) f.critDmg = f.critDmg + 0.6 * x end) end,
    onEnemyDeath = function(b, t, src)
      if tier < 4 or not src or not src.alive or not is(src, 'shadow') then return end
      src.invulnT = max(src.invulnT, 1.5)
      if src.maxMana > 0 then src.mana = src.mana + 30 end
    end,
  } end)
  extend('undead', { 2, 4, 6 }, { '망령 유닛 체력 +40%, 공격력 +25%. 되살아난 망령은 체력 100%.' }, function(tier, x) return {
    id = 'undead+',
    onStart = function(b, side) each(b, side, has('undead'), function(f) f.maxHp = f.maxHp * (1 + 0.4 * x); f.hp = f.maxHp; f.atk = f.atk * (1 + 0.25 * x) end) end,
  } end)
  extend('beast', { 2, 4, 6 }, { '야수 유닛 공격력 +30%, 흡혈 +15% 더.' }, function(tier, x) return {
    id = 'beast+',
    onStart = function(b, side) each(b, side, has('beast'), function(f) f.atk = f.atk * (1 + 0.3 * x); f.lifesteal = f.lifesteal + 0.15 * x end) end,
  } end)

  -- ── 새 계열 (2/4/6/8)
  local function add(def) T[def.id] = def; M.TRAIT_IDS[#M.TRAIT_IDS + 1] = def.id end
  add({ id = 'brawler', name = '투사', emoji = '💪', color = '#c9673c', tiers = { 2, 4, 6, 8 },
    desc = { '투사 유닛 최대 체력 +20%.', '최대 체력 +45%.', '최대 체력 +75%.', '최대 체력 +110%, 투사 유닛 공격력 +20%.' },
    mod = function(tier, x) return { id = 'brawler',
      onStart = function(b, side)
        local p = ({ 0.2, 0.45, 0.75, 1.1 })[tier] * x
        each(b, side, has('brawler'), function(f) f.maxHp = f.maxHp * (1 + p); f.hp = f.maxHp; if tier >= 4 then f.atk = f.atk * 1.2 end end)
      end } end })
  add({ id = 'healer', name = '신관', emoji = '✨', color = '#f0e6a0', tiers = { 2, 4, 6, 8 },
    desc = { '4초마다 가장 다친 아군을 최대 체력 10% 회복.', '15% 회복.', '22% 회복, 둘을 회복.', '30% 회복, 아군 전체를 회복.' },
    mod = function(tier, x) return { id = 'healer',
      onStart = function(b, side)
        local p, n = ({ 0.1, 0.15, 0.22, 0.3 })[tier] * x, tier >= 4 and 99 or tier >= 3 and 2 or 1
        every(b, 4, function()
          local list = b:alive(side)
          table.sort(list, function(a, c) return a.hp / a.maxHp < c.hp / c.maxHp end)
          for i = 1, min(n, #list) do
            b:heal(list[i], list[i].maxHp * p)
            b:emit({ k = 'ring', x = list[i].x, y = list[i].y, r = 0.6, color = '#f0e6a0', style = 'holy' })
          end
        end)
      end } end })
  add({ id = 'summoner', name = '소환사', emoji = '🔮', color = '#9b7bff', tiers = { 2, 4, 6, 8 },
    desc = { '전투 시작 때 정령 1마리 (가장 강한 소환사 능력치의 50%).', '정령 2마리.', '정령 3마리, 소환물 능력치 +30%.', '정령 4마리, 소환물 능력치 +60%.' },
    mod = function(tier, x) return { id = 'summoner',
      onStart = function(b, side)
        local s = strongest(b, side, has('summoner'))
        if not s then return end
        local k = 0.5 * (1 + (tier >= 4 and 0.6 or tier >= 3 and 0.3 or 0)) * x
        for i = 1, tier do b:summon(side, Ux.SPRITE_S, s.x + (side == 0 and -0.6 or 0.6), s.y + (i - (tier + 1) / 2) * 0.6, { maxHp = s.maxHp * k, atk = s.atk * k, as = 0.9 }) end
      end } end })
  add({ id = 'gunner', name = '포격수', emoji = '💣', color = '#ff9d3c', tiers = { 2, 4, 6, 8 },
    desc = { '포격수 유닛은 3번째 공격마다 주변 1칸에 공격력 40% 폭발.', '폭발 70%.', '폭발 100%, 범위 1.4칸.', '폭발 150%, 2번째 공격마다.' },
    mod = function(tier, x) return { id = 'gunner',
      onAttack = function(b, f, t)
        if not is(f, 'gunner') then return end
        f.st.gn = (f.st.gn or 0) + 1
        if f.st.gn % (tier >= 4 and 2 or 3) ~= 0 then return end
        local r = tier >= 3 and 1.4 or 1
        b:emit({ k = 'ring', x = t.x, y = t.y, r = r, color = '#ff9d3c', style = 'earth' })
        for _, e in ipairs(b:inRadius(t.x, t.y, r, 1 - f.side)) do b:damage(f, e, f.atk * ({ 0.4, 0.7, 1, 1.5 })[tier] * x, { kind = 'proc' }) end
      end } end })

  -- ── 새 출신 (2/4/6)
  M.ORIGINS = { 'elf', 'beast', 'dwarf', 'celestial', 'undead', 'dragon' }
  M.CLASSES = { 'guard', 'arcane', 'hunter', 'shadow', 'brawler', 'healer', 'summoner', 'gunner' }
  add({ id = 'dragon', name = '용족', emoji = '🐉', color = '#e0503c', tiers = { 2, 4, 6 },
    desc = { '용족 유닛 체력 +20%.', '추가로 전투 시작 때 용족마다 가장 가까운 적 주변에 공격력 150% 화염.', '추가로 용족 유닛이 받는 피해 -25%.' },
    mod = function(tier, x) return { id = 'dragon',
      onStart = function(b, side)
        each(b, side, has('dragon'), function(f)
          f.maxHp = f.maxHp * (1 + 0.2 * x); f.hp = f.maxHp
          if tier >= 3 then f.buffs[#f.buffs + 1] = { t = 999, taken = 0.75 } end
        end)
        if tier < 2 then return end
        b:later(1.2, function()
          each(b, side, has('dragon'), function(f)
            local e = b:nearest(f.x, f.y, 1 - side)
            if not e then return end
            b:emit({ k = 'ring', x = e.x, y = e.y, r = 1.1, color = '#e0503c', style = 'fire' })
            for _, t in ipairs(b:inRadius(e.x, e.y, 1.1, 1 - side)) do b:damage(f, t, f.atk * 1.5 * x, { kind = 'proc' }) end
          end)
        end)
      end } end })
  add({ id = 'elf', name = '엘프', emoji = '🍃', color = '#7bd36b', tiers = { 2, 4, 6 },
    desc = { '엘프 유닛 공격 속도 +20%, 회피 10%.', '공격 속도 +40%, 회피 20%.', '공격 속도 +60%, 회피 25%, 사거리 +1.' },
    mod = function(tier, x) return { id = 'elf',
      onStart = function(b, side)
        each(b, side, has('elf'), function(f)
          f.asBonus = f.asBonus + 0.2 * tier * x
          f.dodge = f.dodge + ({ 0.1, 0.2, 0.25 })[tier] * x
          if tier >= 3 and f.range >= 2 then f.range = f.range + 1 end
        end)
      end } end })
  add({ id = 'dwarf', name = '드워프', emoji = '⚙️', color = '#c8a060', tiers = { 2, 4, 6 },
    desc = { '드워프 유닛 방어력 +25.', '추가로 전투 시작 때 포탑 1기 (가장 강한 드워프 공격력의 80%).', '포탑 2기, 모든 아군 방어력 +15.' },
    mod = function(tier, x) return { id = 'dwarf',
      onStart = function(b, side)
        each(b, side, has('dwarf'), function(f) f.armor = f.armor + 25 * x end)
        if tier >= 3 then each(b, side, all, function(f) f.armor = f.armor + 15 * x end) end
        if tier < 2 then return end
        local s = strongest(b, side, has('dwarf'))
        if not s then return end
        for i = 1, tier - 1 do
          b:summon(side, Ux.TURRET, side == 0 and 0.4 or 8.6, 1 + (i - 1) * 2, { maxHp = s.maxHp * 0.8, atk = s.atk * 0.8 * x, speed = 0 })
        end
      end } end })
  add({ id = 'celestial', name = '천상', emoji = '👼', color = '#ffe9a8', tiers = { 2, 4, 6 },
    desc = { '천상 유닛이 쓰러지면 주변 아군이 최대 체력 20% 보호막.', '보호막 35%.', '추가로 처음 쓰러지는 천상 유닛은 체력 60%로 되살아난다.' },
    mod = function(tier, x) return { id = 'celestial',
      onAllyDeath = function(b, dead)
        if not is(dead, 'celestial') then return end
        for _, f in ipairs(b:inRadius(dead.x, dead.y, 2, dead.side)) do f.shield = f.shield + f.maxHp * (tier >= 2 and 0.35 or 0.2) * x end
        b:emit({ k = 'ring', x = dead.x, y = dead.y, r = 2, color = '#ffe9a8', style = 'holy' })
      end,
      onLethal = function(b, f)
        if tier < 3 or not is(f, 'celestial') or f.summoned or b.st_cel then return false end
        b.st_cel = true
        f.hp = f.maxHp * 0.6
        b:label(f, '부활!', '#ffe9a8')
        return true
      end } end })

  -- ── 새 테마 (2/4명, 문 증강체 +1)
  add({ id = 'valhalla', name = '발할라', emoji = '🪓', color = '#8fb8de', tiers = { 2, 4 },
    desc = { '아군이 쓰러질 때마다 발할라 유닛 공격력 +8% (누적).', '+15%씩, 발할라 유닛 흡혈 10%.' },
    mod = function(tier, x) return { id = 'valhalla',
      onStart = function(b, side) if tier >= 2 then each(b, side, has('valhalla'), function(f) f.lifesteal = f.lifesteal + 0.1 * x end) end end,
      onAllyDeath = function(b, dead) each(b, dead.side, has('valhalla'), function(f) f.atk = f.atk * (1 + (tier >= 2 and 0.15 or 0.08) * x) end) end } end })
  add({ id = 'tomb', name = '장례', emoji = '⚱️', color = '#d8b060', tiers = { 2, 4 },
    desc = { '장례 유닛 방어력 +20. 처음 쓰러지는 아군 둘이 1초 뒤 미라(체력 70%·공격력 80%)로 일어난다.', '방어력 +40, 셋이 일어나고 미라 체력 100%.' },
    mod = function(tier, x) return { id = 'tomb',
      onStart = function(b, side) each(b, side, has('tomb'), function(f) f.armor = f.armor + (tier >= 2 and 40 or 20) * x end) end,
      onAllyDeath = function(b, dead)
        if dead.summoned then return end
        b.st_tomb = (b.st_tomb or 0) + 1
        if b.st_tomb > (tier >= 2 and 3 or 2) then return end
        b:later(1, function() b:summon(dead.side, Ux.MUMMY, dead.x, dead.y, { maxHp = dead.maxHp * (tier >= 2 and 1 or 0.7) * x, atk = dead.atk * 0.8, range = dead.range, as = dead.as }) end)
      end } end })
  add({ id = 'plunder', name = '약탈', emoji = '🏴‍☠️', color = '#e8c040', tiers = { 2, 4 },
    desc = { '이기면 골드 +1, 약탈 유닛 공격력 +35%, 치명타 확률 +20%.', '이기면 골드 +3, 공격력 +70%, 치명타 확률 +30%, 체력 +15%.' },
    mod = function(tier, x) return { id = 'plunder',
      onStart = function(b, side) each(b, side, has('plunder'), function(f) f.atk = f.atk * (1 + (tier >= 2 and 0.7 or 0.35) * x); f.crit = f.crit + (tier >= 2 and 0.3 or 0.2) * x
        if tier >= 2 then f.maxHp = f.maxHp * (1 + 0.15 * x); f.hp = f.maxHp end end) end } end })
  add({ id = 'epic', name = '영웅시', emoji = '🏛️', color = '#7ec8ff', tiers = { 2, 4 },
    desc = { '영웅시 유닛 공격력·체력 +8%, 이번 원정의 연승마다 +5% 더 (최대 6연승).', '+15%, 연승마다 +10%, 영웅시 유닛 치명타 확률 +20%.' },
    mod = function(tier, x) return { id = 'epic',
      onStart = function(b, side)
        local n = min(6, (M.ctx and M.ctx.winStreak) or 0)
        local p = ((tier >= 2 and 0.15 or 0.08) + n * (tier >= 2 and 0.1 or 0.05)) * x
        each(b, side, has('epic'), function(f)
          f.atk = f.atk * (1 + p); f.maxHp = f.maxHp * (1 + p); f.hp = f.maxHp
          if tier >= 2 then f.crit = f.crit + 0.2 end
        end)
      end } end })

  -- ── 5골드 고유 특성 (1명이면 켜짐). count = 다른 특성 개수 보탬 (run.synergies가 읽는다)
  local function unique(def)
    def.tiers, def.unique = { 1 }, true
    def.desc = { def.desc }
    add(def)
  end
  unique({ id = 'uq_ancient', name = '고룡의 위엄', emoji = '🐲', color = '#ff7040', count = { dragon = 1 }, desc = '용족 개수 +1. 전투 8초째 하늘에서 불비: 적 전원에게 고룡 공격력 120%.',
    mod = function() return { id = 'uq_ancient', onStart = function(b, side)
      b:later(8, function()
        local f = strongest(b, side, has('uq_ancient'))
        if not f then return end
        b:banner('불비!', '#ff7040')
        for _, e in ipairs(b:alive(1 - side)) do b:damage(f, e, f.atk * 1.2, { kind = 'proc' }) end
      end) end } end })
  unique({ id = 'uq_worldtree', name = '세계수', emoji = '🌳', color = '#7bd36b', desc = '아군 전원 최대 체력 +15%, 5초마다 최대 체력 6% 회복.',
    mod = function() return { id = 'uq_worldtree', onStart = function(b, side)
      each(b, side, all, function(f) f.maxHp = f.maxHp * 1.15; f.hp = f.maxHp end)
      every(b, 5, function() each(b, side, all, function(f) b:heal(f, f.maxHp * 0.06) end) end) end } end })
  unique({ id = 'uq_mountain', name = '산의 왕관', emoji = '👑', color = '#c8a060', count = { dwarf = 1 }, desc = '드워프 개수 +1, 아군 전원 방어력 +20.',
    mod = function() return { id = 'uq_mountain', onStart = function(b, side) each(b, side, all, function(f) f.armor = f.armor + 20 end) end } end })
  unique({ id = 'uq_descent', name = '강림', emoji = '🌟', color = '#ffe9a8', desc = '처음 쓰러지는 아군 셋은 체력 50%로 되살아난다.',
    mod = function() return { id = 'uq_descent', onLethal = function(b, f)
      if f.summoned or f.st.desc or (b.st_desc or 0) >= 3 then return false end
      b.st_desc = (b.st_desc or 0) + 1
      f.st.desc = true
      f.hp = f.maxHp * 0.5
      b:label(f, '강림!', '#ffe9a8')
      return true
    end } end })
  unique({ id = 'uq_deathmarch', name = '죽음의 행진', emoji = '☠️', color = '#62e0c8', desc = '적이 쓰러질 때마다 그 자리에 아군 원혼 (최대 4, 죽음의 기사 능력치의 40%).',
    mod = function() return { id = 'uq_deathmarch', onEnemyDeath = function(b, t)
      local side = 1 - t.side
      b.st_march = b.st_march or 0
      if b.st_march >= 4 then return end
      local k = strongest(b, side, has('uq_deathmarch'))
      if not k then return end
      b.st_march = b.st_march + 1
      b:summon(side, Ux.SPIRIT, t.x, t.y, { maxHp = k.maxHp * 0.4, atk = k.atk * 0.4 }) -- 원혼(망령 특성): 소환사 시너지의 정령과 다른 소환물
    end } end })
  unique({ id = 'uq_wildroar', name = '야생의 포효', emoji = '🦁', color = '#ff9f43', count = { beast = 1 }, desc = '야수 개수 +1, 야수 유닛 공격력 +50%.',
    mod = function() return { id = 'uq_wildroar', onStart = function(b, side) each(b, side, has('beast'), function(f) f.atk = f.atk * 1.5 end) end } end })
  unique({ id = 'uq_timewarp', name = '시간 왜곡', emoji = '⏳', color = '#b07cff', desc = '아군 마나 획득 +40%, 적 공격 속도 -20%.',
    mod = function() return { id = 'uq_timewarp', onStart = function(b, side)
      each(b, side, all, function(f) f.manaGain = f.manaGain + 0.4 end)
      each(b, 1 - side, all, function(f) f.asBonus = f.asBonus - 0.2 end) end } end })
  unique({ id = 'uq_bullseye', name = '백발백중', emoji = '🎯', color = '#5fd068', desc = '전설의 궁수 기본 공격은 늘 치명타. 아군 사냥 유닛 치명타 확률 +20%.',
    mod = function() return { id = 'uq_bullseye', onStart = function(b, side)
      each(b, side, has('uq_bullseye'), function(f) f.crit = 1 end)
      each(b, side, has('hunter'), function(f) f.crit = f.crit + 0.2 end) end } end })
  unique({ id = 'uq_chaos', name = '혼돈', emoji = '🌀', color = '#ff6fae', desc = '전투 시작 때 무작위 셋: 아군 공격력 +25% · 공격 속도 +25% · 보호막 30% · 적 방어력 -30 · 적 체력 -12%.',
    mod = function() return { id = 'uq_chaos', onStart = function(b, side)
      local fx = {
        function() each(b, side, all, function(f) f.atk = f.atk * 1.25 end) end,
        function() each(b, side, all, function(f) f.asBonus = f.asBonus + 0.25 end) end,
        function() each(b, side, all, function(f) f.shield = f.shield + f.maxHp * 0.3 end) end,
        function() each(b, 1 - side, all, function(f) f.armor = f.armor - 30 end) end,
        function() each(b, 1 - side, all, function(f) f.hp = f.hp * 0.88 end) end,
      }
      for _ = 1, 3 do table.remove(fx, floor(b:r() * #fx) + 1)() end end } end })
  unique({ id = 'uq_ragnarok', name = '라그나로크', emoji = '❄️', color = '#8fb8de', desc = '전투 15초째 아군 전원 공격력 +50%, 공격 속도 +30%.',
    mod = function() return { id = 'uq_ragnarok', onStart = function(b, side)
      b:later(15, function() b:banner('라그나로크!', '#8fb8de'); each(b, side, all, function(f) f.atk = f.atk * 1.5; f.asBonus = f.asBonus + 0.3 end) end) end } end })
  unique({ id = 'uq_sunking', name = '태양의 왕', emoji = '☀️', color = '#d8b060', count = { tomb = 1 }, desc = '장례 개수 +1, 아군이 받는 피해 -12%.',
    mod = function() return { id = 'uq_sunking', onStart = function(b, side)
      each(b, side, all, function(f) f.buffs[#f.buffs + 1] = { t = 999, taken = 0.88 } end) end } end })
  unique({ id = 'uq_kraken', name = '심해의 공포', emoji = '🐙', color = '#4ec0c0', desc = '전투 시작 때 적 후열 둘이 촉수에 3초 기절.',
    mod = function() return { id = 'uq_kraken', onStart = function(b, side)
      b:later(0.8, function()
        local es = b:alive(1 - side)
        table.sort(es, function(a, c) if side == 0 then return a.x > c.x end return a.x < c.x end) -- 적 후열 = 아군에게서 먼 쪽
        for i = 1, min(2, #es) do es[i].stunT = max(es[i].stunT, 3); b:emit({ k = 'ring', x = es[i].x, y = es[i].y, r = 0.7, color = '#4ec0c0', style = 'dark' }) end
      end) end } end })
  unique({ id = 'uq_olympus', name = '올림포스', emoji = '⚡', color = '#7ec8ff', desc = '5초마다 체력이 가장 많은 적에게 번개: 번개의 신관 공격력 300%.',
    mod = function() return { id = 'uq_olympus', onStart = function(b, side)
      every(b, 5, function()
        local z = strongest(b, side, has('uq_olympus'))
        if not z then return end
        local t
        for _, e in ipairs(b:alive(1 - side)) do if not t or e.hp > t.hp then t = e end end
        if t then b:emit({ k = 'shot', x1 = t.x, y1 = t.y - 4, x2 = t.x, y2 = t.y, color = '#7ec8ff', style = 'snipe' }); b:damage(z, t, z.atk * 3, { kind = 'proc' }) end
      end) end } end })
  unique({ id = 'uq_pearl', name = '여의주', emoji = '🔮', color = '#dad45e', count = { east = 1 }, desc = '동방 개수 +1, 아군 전원 마나 +30으로 시작, 스킬 피해 +15%.',
    mod = function() return { id = 'uq_pearl', onStart = function(b, side) each(b, side, all, function(f) if f.maxMana > 0 then f.mana = f.mana + 30 end f.spell = f.spell + 0.15 end) end } end })
  unique({ id = 'uq_peerless', name = '천하제일', emoji = '🥇', color = '#e8a35a', count = { wulin = 1 }, desc = '무림 개수 +1, 무림 유닛 공격력 +30%.',
    mod = function() return { id = 'uq_peerless', onStart = function(b, side) each(b, side, has('wulin'), function(f) f.atk = f.atk * 1.3 end) end } end })
  unique({ id = 'uq_matchless', name = '천하무쌍', emoji = '🐎', color = '#d04648', count = { sanguo = 1 }, desc = '군략 개수 +1. 적토마 맹장은 적을 처치할 때마다 공격력 +12%.',
    mod = function() return { id = 'uq_matchless', onEnemyDeath = function(b, t, src) if src and src.alive and is(src, 'uq_matchless') then src.atk = src.atk * 1.12 end end } end })
end
