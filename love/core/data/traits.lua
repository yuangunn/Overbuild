-- 시너지(특성): src/core/data/traits.ts. tier 1·2 = 2명·4명 달성. x = 문장 증강체가 있으면 2 (효과 2배).
local M = {}
local floor = math.floor

local function is(f, t)
  for _, x in ipairs(f.traits) do if x == t then return true end end
  return false
end
M.is = is

local T = {}
M.TRAITS = T
M.TRAIT_IDS = { 'guard', 'arcane', 'hunter', 'shadow', 'undead', 'beast', 'east' }

T.guard = {
  id = 'guard', name = '수호', emoji = '🛡️', color = '#5b9bff', tiers = { 2, 4 },
  desc = { '모든 아군이 최대 체력 20% 보호막을 얻고, 수호 유닛 방어력 +25.', '보호막 45%, 수호 유닛 방어력 +60, 수호 유닛이 받은 피해 25%를 반사.' },
  mod = function(tier, x) return {
    id = 'guard',
    onStart = function(b, side)
      for _, f in ipairs(b:alive(side)) do
        f.shield = f.shield + f.maxHp * (tier > 1 and 0.45 or 0.2) * x
        if is(f, 'guard') then f.armor = f.armor + (tier > 1 and 60 or 25) * x end
      end
    end,
    onDamaged = function(b, f, src, dealt)
      if tier > 1 and src and src.alive and is(f, 'guard') then b:damage(f, src, dealt * 0.25 * x, { kind = 'proc', noMult = true }) end
    end,
  } end,
}

T.arcane = {
  id = 'arcane', name = '비전', emoji = '🔮', color = '#b07cff', tiers = { 2, 4 },
  desc = { '모든 아군 스킬 피해 +20%, 비전 유닛 마나 획득 +30%.', '스킬 피해 +50%, 비전 유닛 마나 획득 +60%, 비전 유닛은 마나 50%로 시작.' },
  mod = function(tier, x) return {
    id = 'arcane',
    onStart = function(b, side)
      for _, f in ipairs(b:alive(side)) do
        f.spell = f.spell + (tier > 1 and 0.5 or 0.2) * x
        if is(f, 'arcane') then
          f.manaGain = f.manaGain + (tier > 1 and 0.6 or 0.3) * x
          if tier > 1 then f.mana = f.mana + f.maxMana * 0.5 end
        end
      end
    end,
  } end,
}

T.hunter = {
  id = 'hunter', name = '사냥', emoji = '🏹', color = '#5fd068', tiers = { 2, 4 },
  desc = { '사냥 유닛 공격 속도 +30%.', '사냥 유닛 공격 속도 +70%, 기본 공격이 대상 옆의 적 1명을 관통 (50% 피해).' },
  mod = function(tier, x) return {
    id = 'hunter',
    onStart = function(b, side)
      for _, f in ipairs(b:alive(side)) do if is(f, 'hunter') then f.asBonus = f.asBonus + (tier > 1 and 0.7 or 0.3) * x end end
    end,
    onAttack = function(b, f, t)
      if tier < 2 or not is(f, 'hunter') or f.range < 2 then return end
      local e = b:nearest(t.x, t.y, t.side, function(o) return o ~= t end, 1.6)
      if not e then return end
      b:emit({ k = 'line', x1 = t.x, y1 = t.y, x2 = e.x, y2 = e.y, color = '#8dff9a' })
      b:damage(f, e, f.atk * 0.5 * x, { kind = 'proc' })
    end,
  } end,
}

T.shadow = {
  id = 'shadow', name = '그림자', emoji = '🗡️', color = '#ff6fae', tiers = { 2, 4 },
  desc = { '그림자 유닛 치명타 확률 +20%, 치명타 피해 +40%.', '치명타 확률 +40%, 치명타 피해 +90%. 근접 그림자 유닛은 시작하자마자 적 후열로 순간이동해 1.5초간 은신 (피해 무시).' },
  mod = function(tier, x) return {
    id = 'shadow',
    onStart = function(b, side)
      for _, f in ipairs(b:alive(side)) do
        if is(f, 'shadow') then
          f.crit = f.crit + (tier > 1 and 0.4 or 0.2) * x
          f.critDmg = f.critDmg + (tier > 1 and 0.9 or 0.4) * x
          if tier >= 2 and f.range < 2 then
            local e = b:backline(1 - side)
            if e then
              b:teleport(f, e.x + (side == 0 and 0.7 or -0.7), e.y)
              f.target = e
              f.retarget = 2
              f.invulnT = 1.5 -- 은신에서 튀어나온 직후 집중 공격에 바로 녹지 않게
            end
          end
        end
      end
    end,
  } end,
}

T.undead = {
  id = 'undead', name = '망령', emoji = '💀', color = '#62e0c8', tiers = { 2, 4 },
  desc = { '아군이 쓰러질 때마다 망령 유닛 피해 +12%, 공격 속도 +8% (누적).', '수치 2배. 망령 유닛은 처음 쓰러질 때 체력 50%로 되살아난다.' },
  mod = function(tier, x) return {
    id = 'undead',
    onAllyDeath = function(b, dead)
      local a = (tier > 1 and 0.24 or 0.12) * x
      for _, f in ipairs(b:alive(dead.side)) do
        if is(f, 'undead') then
          f.dmgMult = f.dmgMult + a
          f.asBonus = f.asBonus + a * 0.66
        end
      end
    end,
    onLethal = function(b, f)
      if tier < 2 or not is(f, 'undead') or f.summoned or f.st.rev then return false end
      f.st.rev = 1
      f.hp = f.maxHp * math.min(1, 0.5 * x)
      b:count('undead', f)
      b:label(f, '되살아남!', '#62e0c8')
      return true
    end,
  } end,
}

T.beast = {
  id = 'beast', name = '야수', emoji = '🦁', color = '#ff9f43', tiers = { 2, 4 },
  desc = { '야수 유닛은 기본 공격마다 공격 속도 +4% (최대 20번).', '공격마다 +7% (한도 없음), 야수 유닛 흡혈 20%.' },
  mod = function(tier, x) return {
    id = 'beast',
    onStart = function(b, side)
      if tier > 1 then for _, f in ipairs(b:alive(side)) do if is(f, 'beast') then f.lifesteal = f.lifesteal + 0.2 * x end end end
    end,
    onAttack = function(_, f)
      if not is(f, 'beast') then return end
      local n = f.st.beast or 0
      if tier < 2 and n >= 20 then return end
      f.st.beast = n + 1
      f.asBonus = f.asBonus + (tier > 1 and 0.07 or 0.04) * x
    end,
  } end,
}

T.east = {
  id = 'east', name = '동방', emoji = '☯️', color = '#dad45e', tiers = { 2, 4 },
  desc = { '동방 유닛 회피 25%. 기본 공격을 피하면 공격자에게 공격력 120% 반격, 동방 유닛 스킬 피해 +15%.', '동방 유닛 회피 40%, 반격 220% (치명 가능), 피할 때마다 마나 +20, 스킬 피해 +35%. 다른 아군도 회피 15%.' },
  mod = function(tier, x) return {
    id = 'east',
    onStart = function(b, side)
      for _, f in ipairs(b:alive(side)) do
        local e = is(f, 'east')
        f.dodge = f.dodge + (e and (tier > 1 and 0.4 or 0.25) or (tier > 1 and 0.15 or 0)) * x
        if e then f.spell = f.spell + (tier > 1 and 0.35 or 0.15) * x end
      end
    end,
    onDodge = function(b, f, src)
      if not is(f, 'east') or not src.alive then return end
      b:damage(f, src, f.atk * (tier > 1 and 2.2 or 1.2) * x, { kind = 'proc', canCrit = tier > 1 })
      if tier > 1 and f.maxMana > 0 then f.mana = f.mana + 20 * f.manaGain end
    end,
  } end,
}

-- ── LÖVE판에만 있는 테마 특성 (core/extra.lua가 켜져 있을 때)
if require('core.extra').on then
  -- 무림: 기본 공격으로 내공을 쌓아(최대 8) 공격 속도를 올리고, 스킬을 쓰면 다 써서 그 스킬을 키운다
  T.wulin = {
    id = 'wulin', name = '무림', emoji = '🥋', color = '#e8a35a', tiers = { 2, 4 },
    desc = { '무림 유닛은 내공 4로 시작하고 기본 공격마다 내공 +1 (최대 8). 내공 1당 공격 속도 +8%, 스킬 피해 +10%. 스킬을 쓰면 내공이 절반으로 준다.', '내공 6으로 시작, 내공 1당 공격 속도 +12%, 스킬 피해 +15%. 내공 6 이상이면 받는 피해 -20%, 흡혈 15%.' },
    mod = function(tier, x)
      local P = tier > 1 and { start = 6, as = 0.12, sp = 0.15, dr = 0.8, ls = 0.15 } or { start = 4, as = 0.08, sp = 0.10 }
      local function setQi(f, q)
        local d = q - (f.st.qi or 0)
        f.st.qi = q
        f.asBonus = f.asBonus + d * P.as * x
        f.spell = f.spell + d * P.sp * x
        if P.dr then
          local on = q >= 6
          if on ~= (f.st.qiOn or false) then f.lifesteal = f.lifesteal + (on and P.ls or -P.ls) * x; f.st.qiOn = on end
          f.takenMult = on and P.dr or nil; f.glow = on and '#e8a35a' or ''
        end
      end
      return {
        id = 'wulin',
        onStart = function(b, side) for _, f in ipairs(b:alive(side)) do if is(f, 'wulin') then setQi(f, P.start) end end end,
        onAttack = function(b, f) if is(f, 'wulin') and (f.st.qi or 0) < 8 then setQi(f, (f.st.qi or 0) + 1) end end,
        -- 스킬은 지금 내공만큼 강해진 채로 나가고, 그 뒤 내공은 절반만 남는다
        onCast = function(b, f) if is(f, 'wulin') and (f.st.qi or 0) > 0 then setQi(f, floor((f.st.qi or 0) / 2)) end end,
      }
    end,
  }
  -- 군략: 진형(공격력·같은 가로줄 방어력·공격력) + 4명이면 전투 3초째 화계
  T.sanguo = {
    id = 'sanguo', name = '군략', emoji = '🚩', color = '#d04648', tiers = { 2, 4 },
    desc = { '군략 유닛 공격력 +20%. 군략 유닛과 같은 가로줄의 아군 방어력 +30, 공격력 +10%.', '군략 유닛 공격력 +35%, 같은 가로줄 아군 방어력 +50·공격력 +15%. 전투 3초째 적이 가장 몰린 곳에 화계: 4초 동안 초당 최대 체력 7% 피해 (보스는 3분의 1).' },
    mod = function(tier, x) return {
      id = 'sanguo',
      onStart = function(b, side)
        local P = tier > 1 and { atk = 0.35, armor = 50, rowAtk = 0.15 } or { atk = 0.2, armor = 30, rowAtk = 0.1 }
        local rows = {}
        for _, f in ipairs(b:alive(side)) do if is(f, 'sanguo') then f.atk = f.atk * (1 + P.atk * x); rows[f.y] = true end end
        for _, f in ipairs(b:alive(side)) do if rows[f.y] then f.armor = f.armor + P.armor * x; f.atk = f.atk * (1 + P.rowAtk * x) end end
        if tier < 2 then return end
        b:later(3, function()
          local foes = b:alive(1 - side)
          local best, bn = nil, 0
          for _, e in ipairs(foes) do
            local n = #b:inRadius(e.x, e.y, 1.5, 1 - side)
            if n > bn then best, bn = e, n end
          end
          if not best then return end
          local cx, cy = best.x, best.y
          local src
          for _, f in ipairs(b:alive(side)) do if is(f, 'sanguo') and (not src or f.atk > src.atk) then src = f end end
          for k = 0, 7 do
            b:later(k * 0.5, function()
              b:emit({ k = 'ring', x = cx, y = cy, r = 1.5, color = '#ff7a45', style = k == 0 and 'fire' or 'earth' })
              for _, e in ipairs(b:inRadius(cx, cy, 1.5, 1 - side)) do
                b:damage(src and src.alive and src or nil, e, e.maxHp * 0.035 * x * (e.boss and 1 / 3 or 1), { kind = 'proc', noMult = true })
              end
            end)
          end
          b:banner('화계!', '#ff7a45')
        end)
      end,
    } end,
  }
  M.TRAIT_IDS[#M.TRAIT_IDS + 1] = 'wulin'
  M.TRAIT_IDS[#M.TRAIT_IDS + 1] = 'sanguo'
  require('core.data.xtraits')(M, T, is) -- 확장 특성 (docs/EXPANSION.md)
end

return M
