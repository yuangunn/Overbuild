-- 아군 유닛 데이터: src/core/data/units.ts. 새 유닛 = UNITS에 표 하나 추가.
local B = require 'core.battle'
local hypot = require('core.rng').hypot
local floor = math.floor

local M = {}

local function foe(f) return 1 - f.side end
local function aim(b, f) if f.target and f.target.alive then return f.target end return b:nearest(f.x, f.y, foe(f)) end
local function fwd(f) return f.side == 0 and 1 or -1 end
M.foe, M.aim, M.fwd = foe, aim, fwd

local function summonTpl(id, name, emoji, traits)
  return { id = id, name = name, emoji = emoji, cost = 0, traits = traits, hp = 1, atk = 1, as = 0.8, range = 1, armor = 15, mana = 0, skillName = '', skillDesc = '' }
end

M.SKELETON = summonTpl('skeleton', '해골 졸개', '🦴', { 'undead' })
M.SPIRIT = summonTpl('spirit', '원혼', '👻', { 'undead' })
M.SHADE = summonTpl('shade', '그림자 분신', '👥', { 'shadow' })
-- 강시: 때린 대상의 체력을 빨아들이고 둔화 (흑도사의 소환수, 적 강시도 같은 패시브)
function M.jiangshiOwn()
  return { {
    id = 'drain',
    onHit = function(b, f, t, dealt, info)
      if info.kind ~= 'atk' then return end
      t.slowT = math.max(t.slowT, 1.2)
      b:heal(f, dealt * 0.6)
    end,
  } }
end
M.JIANGSHI = summonTpl('jiangshi_s', '강시', '🧟', { 'undead', 'east' })
M.JIANGSHI.armor, M.JIANGSHI.speed, M.JIANGSHI.own = 30, 1.2, M.jiangshiOwn

-- 선분 (f → x2,y2) 가까이에 있는 적 (관통 화살·일섬)
local function onLine(b, f, x2, y2, w)
  local dx, dy = x2 - f.x, y2 - f.y
  local l2 = dx * dx + dy * dy
  if l2 == 0 then l2 = 1 end
  local out = {}
  for _, e in ipairs(b:alive(foe(f))) do
    local t = ((e.x - f.x) * dx + (e.y - f.y) * dy) / l2
    if t >= 0 and t <= 1 and hypot(f.x + dx * t - e.x, f.y + dy * t - e.y) < w then out[#out + 1] = e end
  end
  return out
end

local U = {
  -- ── 1골드
  {
    id = 'shieldbearer', name = '방패병', emoji = '🛡️', cost = 1, traits = { 'guard', 'beast' },
    hp = 700, atk = 45, as = 0.7, range = 1, armor = 35, mana = 80, startMana = 20,
    skillName = '방벽', skillDesc = '최대 체력 45% 보호막을 얻고 주변 적을 도발한다.',
    skill = function(b, f)
      f.shield = f.shield + f.maxHp * 0.45
      for _, e in ipairs(b:inRadius(f.x, f.y, 2.5, foe(f))) do e.target = f; e.retarget = 2.5 end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 2.5, color = '#7fb4ff', style = 'shield' })
    end,
  },
  {
    id = 'apprentice', name = '불꽃 견습생', emoji = '🧙', cost = 1, traits = { 'arcane', 'hunter' },
    hp = 450, atk = 45, as = 0.7, range = 3, armor = 10, mana = 60,
    skillName = '화염구', skillDesc = '대상에게 공격력 300%, 주변 적에게 120% 피해.',
    skill = function(b, f)
      local t = aim(b, f)
      if not t then return end
      b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = '#ff9d3c', style = 'fire' })
      for _, e in ipairs(b:inRadius(t.x, t.y, 1.2, foe(f))) do b:damage(f, e, f.atk * (e == t and 3 or 1.2), { kind = 'skill' }) end
      b:emit({ k = 'ring', x = t.x, y = t.y, r = 1.2, color = '#ff9d3c', style = 'fire' })
    end,
  },
  {
    id = 'ranger', name = '숲 사냥꾼', emoji = '🏹', cost = 1, traits = { 'hunter', 'beast' },
    hp = 480, atk = 48, as = 0.8, range = 4, armor = 10, mana = 70,
    skillName = '속사', skillDesc = '4초 동안 공격 속도 +120%.',
    skill = function(_, f) f.buffs[#f.buffs + 1] = { t = 4, as = 1.2 } end,
  },
  {
    id = 'cutthroat', name = '그림자 칼잡이', emoji = '🗡️', cost = 1, traits = { 'shadow', 'undead' },
    hp = 520, atk = 55, as = 0.8, range = 1, armor = 15, mana = 50, crit = 0.2,
    skillName = '급소 찌르기', skillDesc = '대상에게 공격력 220% 확정 치명타.',
    skill = function(b, f) local t = aim(b, f); if t then b:damage(f, t, f.atk * 2.2, { kind = 'skill', force = true }) end end,
  },
  {
    id = 'skeleton_w', name = '해골 병사', emoji = '💀', cost = 1, traits = { 'guard', 'undead' },
    hp = 650, atk = 42, as = 0.7, range = 1, armor = 30, mana = 70,
    skillName = '뼈 갑옷', skillDesc = '체력 30% 회복, 4초간 방어력 +60.',
    skill = function(b, f)
      b:heal(f, f.maxHp * 0.3)
      f.buffs[#f.buffs + 1] = { t = 4, armor = 60 }
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 0.8, color = '#9dffb0', style = 'holy' })
    end,
  },
  -- ── 2골드
  {
    id = 'wolf', name = '그림자 늑대', emoji = '🐺', cost = 2, traits = { 'beast', 'shadow' },
    hp = 620, atk = 60, as = 0.85, range = 1, armor = 20, mana = 60, crit = 0.15,
    skillName = '사냥 본능', skillDesc = '체력 비율이 가장 낮은 적에게 도약해 공격력 260% 피해 (치명 가능).',
    skill = function(b, f)
      local t = b:lowest(foe(f))
      if not t then return end
      b:teleport(f, t.x - fwd(f) * 0.6, t.y)
      f.target = t
      f.retarget = 3
      b:damage(f, t, f.atk * 2.6, { kind = 'skill', canCrit = true })
    end,
  },
  {
    id = 'frostwitch', name = '서리 마녀', emoji = '❄️', cost = 2, traits = { 'arcane', 'undead' },
    hp = 520, atk = 50, as = 0.7, range = 3, armor = 15, mana = 75,
    skillName = '눈보라', skillDesc = '대상 주변 적에게 공격력 220% 피해, 2.5초 둔화.',
    skill = function(b, f)
      local t = aim(b, f)
      if not t then return end
      for _, e in ipairs(b:inRadius(t.x, t.y, 1.6, foe(f))) do b:damage(f, e, f.atk * 2.2, { kind = 'skill' }); e.slowT = 2.5 end
      b:emit({ k = 'ring', x = t.x, y = t.y, r = 1.6, color = '#8fe3ff', style = 'ice' })
    end,
  },
  {
    id = 'sniper', name = '저격수', emoji = '🎯', cost = 2, traits = { 'hunter', 'shadow' },
    hp = 480, atk = 70, as = 0.65, range = 6, armor = 10, mana = 70, crit = 0.15,
    skillName = '저격', skillDesc = '체력 비율이 가장 낮은 적에게 공격력 450% 피해 (치명 가능).',
    skill = function(b, f)
      local t = b:lowest(foe(f))
      if not t then return end
      b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = '#fff176', style = 'snipe' })
      b:damage(f, t, f.atk * 4.5, { kind = 'skill', canCrit = true })
    end,
  },
  {
    id = 'golem', name = '룬 골렘', emoji = '🗿', cost = 2, traits = { 'guard', 'arcane' },
    hp = 900, atk = 50, as = 0.6, range = 1, armor = 45, mana = 90, startMana = 30,
    skillName = '대지 강타', skillDesc = '주변 적에게 공격력 180% 피해, 1.5초 기절.',
    skill = function(b, f)
      for _, e in ipairs(b:inRadius(f.x, f.y, 1.5, foe(f))) do b:damage(f, e, f.atk * 1.8, { kind = 'skill' }); e.stunT = math.max(e.stunT, 1.5) end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.5, color = '#c9a36b', style = 'earth' })
      b:emit({ k = 'shake', v = 4 })
    end,
  },
  -- ── 3골드
  {
    id = 'necromancer', name = '강령술사', emoji = '🧟', cost = 3, traits = { 'undead', 'arcane' },
    hp = 650, atk = 60, as = 0.7, range = 3, armor = 15, mana = 80, startMana = 20,
    skillName = '해골 소환', skillDesc = '해골 졸개 (1+★)기를 소환한다.',
    skill = function(b, f)
      for i = 0, f.star do
        b:summon(f.side, M.SKELETON, f.x + fwd(f) * 0.9, f.y + (i - f.star / 2) * 0.6, { maxHp = f.maxHp * 0.45, atk = f.atk * 0.55 })
      end
    end,
  },
  {
    id = 'bear', name = '곰 전사', emoji = '🐻', cost = 3, traits = { 'beast', 'guard' },
    hp = 1100, atk = 75, as = 0.75, range = 1, armor = 40, mana = 90,
    skillName = '포효', skillDesc = '주변 적에게 공격력 200% 피해, 아군 전체 공격 속도 +35% (4초).',
    skill = function(b, f)
      for _, e in ipairs(b:inRadius(f.x, f.y, 1.6, foe(f))) do b:damage(f, e, f.atk * 2, { kind = 'skill' }) end
      for _, a in ipairs(b:alive(f.side)) do a.buffs[#a.buffs + 1] = { t = 4, as = 0.35 } end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.6, color = '#ffb74d', style = 'roar' })
      b:emit({ k = 'shake', v = 5 })
    end,
  },
  {
    id = 'stormcaller', name = '폭풍 마도사', emoji = '⚡', cost = 3, traits = { 'arcane', 'hunter' },
    hp = 600, atk = 70, as = 0.75, range = 4, armor = 15, mana = 80,
    skillName = '연쇄 번개', skillDesc = '번개가 적 사이를 (4+★)번 튕기며 공격력 220% 피해.',
    skill = function(b, f)
      local cur = aim(b, f)
      local hit = {}
      local px, py, dmg = f.x, f.y, f.atk * 2.2
      local i = 0
      while i < 4 + f.star and cur do
        hit[cur] = true
        b:emit({ k = 'line', x1 = px, y1 = py, x2 = cur.x, y2 = cur.y, color = '#9be7ff' })
        b:damage(f, cur, dmg, { kind = 'skill' })
        px, py, dmg = cur.x, cur.y, dmg * 0.9
        cur = b:nearest(px, py, foe(f), function(e) return not hit[e] end, 3)
        i = i + 1
      end
    end,
  },
  {
    id = 'bladedancer', name = '칼날 춤꾼', emoji = '🌀', cost = 3, traits = { 'shadow', 'beast' },
    hp = 800, atk = 80, as = 0.85, range = 1, armor = 25, mana = 70, crit = 0.2,
    skillName = '칼날 폭풍', skillDesc = '2초간 주변 적에게 8번 공격력 75% 피해 (치명 가능).',
    skill = function(b, f)
      for k = 0, 7 do
        b:later(k * 0.25, function()
          if not f.alive then return end
          for _, e in ipairs(b:inRadius(f.x, f.y, 1.4, foe(f))) do b:damage(f, e, f.atk * 0.75, { kind = 'skill', canCrit = true }) end
          b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.4, color = '#ff6fae', style = 'blade' })
        end)
      end
    end,
  },
  -- ── 동방: 먼 동쪽 땅에서 건너온 무인들 (특성 하나는 기존 특성이라 판타지 유닛과 섞어 시너지를 맞춘다)
  {
    id = 'monk', name = '무승', emoji = '🧘', cost = 1, traits = { 'guard', 'east' }, theme = 'east',
    hp = 680, atk = 44, as = 0.75, range = 1, armor = 30, mana = 70, startMana = 10,
    skillName = '금강장', skillDesc = '주변 적에게 공격력 160% 피해, 3초간 방어력 +70.',
    skill = function(b, f)
      for _, e in ipairs(b:inRadius(f.x, f.y, 1.4, foe(f))) do b:damage(f, e, f.atk * 1.6, { kind = 'skill' }) end
      f.buffs[#f.buffs + 1] = { t = 3, armor = 70 }
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.4, color = '#dad45e', style = 'holy' })
    end,
  },
  {
    id = 'archer', name = '명궁', emoji = '🏹', cost = 1, traits = { 'hunter', 'east' }, theme = 'east',
    hp = 470, atk = 50, as = 0.75, range = 4, armor = 10, mana = 70,
    skillName = '관통시', skillDesc = '대상 쪽으로 화살을 쏘아 지나는 길의 모든 적에게 공격력 240% 피해.',
    skill = function(b, f)
      local t = aim(b, f)
      if not t then return end
      local d = hypot(t.x - f.x, t.y - f.y)
      if d == 0 then d = 1 end
      local x2, y2 = f.x + ((t.x - f.x) / d) * 7, f.y + ((t.y - f.y) / d) * 7
      b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = x2, y2 = y2, color = '#dad45e', style = 'snipe' })
      for _, e in ipairs(onLine(b, f, x2, y2, 0.55)) do b:damage(f, e, f.atk * 2.4, { kind = 'skill' }) end
    end,
  },
  {
    id = 'swordsman', name = '삿갓 검객', emoji = '⚔️', cost = 2, traits = { 'shadow', 'east' }, theme = 'east',
    hp = 600, atk = 62, as = 0.9, range = 1, armor = 20, mana = 60, crit = 0.2,
    skillName = '일섬', skillDesc = '적 후열까지 단숨에 베고 지나가며 길 위의 모든 적에게 공격력 200% 피해 (치명 가능).',
    skill = function(b, f)
      local t = b:backline(foe(f))
      if not t then return end
      local hit, x1, y1 = onLine(b, f, t.x, t.y, 0.6), f.x, f.y
      b:teleport(f, t.x + fwd(f) * 0.6, t.y)
      b:emit({ k = 'line', x1 = x1, y1 = y1, x2 = f.x, y2 = f.y, color = '#ffffff' })
      for _, e in ipairs(hit) do b:damage(f, e, f.atk * 2, { kind = 'skill', canCrit = true }) end
      f.target = t
      f.retarget = 2
    end,
  },
  {
    id = 'taoist', name = '노도사', emoji = '📜', cost = 2, traits = { 'arcane', 'east' }, theme = 'east',
    hp = 500, atk = 48, as = 0.7, range = 3, armor = 15, mana = 70,
    skillName = '봉인 부적', skillDesc = '공격력이 가장 높은 적 (1+★)명에게 부적을 붙여 공격력 150% 피해, 2초 기절.',
    skill = function(b, f)
      local es = B.sort(b:alive(foe(f)), function(x, y) return y.atk - x.atk end)
      for i = 1, math.min(#es, 1 + f.star) do
        local e = es[i]
        b:damage(f, e, f.atk * 1.5, { kind = 'skill' })
        e.stunT = math.max(e.stunT, 2)
        b:emit({ k = 'ring', x = e.x, y = e.y, r = 0.6, color = '#dad45e', style = 'holy' })
      end
    end,
  },
  {
    id = 'jiangshimaster', name = '흑도사', emoji = '🧙', cost = 3, traits = { 'undead', 'east' }, theme = 'east',
    hp = 640, atk = 58, as = 0.7, range = 3, armor = 15, mana = 85, startMana = 20,
    skillName = '강시 부르기', skillDesc = '강시 (★)기를 부른다. 강시는 단단하고, 때린 대상의 체력을 빨아들이며 둔화시킨다.',
    skill = function(b, f)
      for i = 0, f.star - 1 do
        b:summon(f.side, M.JIANGSHI, f.x + fwd(f) * 0.9, f.y + (i - (f.star - 1) / 2) * 0.6, { maxHp = f.maxHp * 0.7, atk = f.atk * 0.6 })
      end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 1, color = '#6daa2c', style = 'spirit' })
    end,
  },
  {
    id = 'monkeyking', name = '원숭이 권사', emoji = '🐒', cost = 3, traits = { 'beast', 'east' }, theme = 'east',
    hp = 820, atk = 78, as = 0.9, range = 1, armor = 25, mana = 75,
    skillName = '천변만화', skillDesc = '적 (3+★)명에게 차례로 순간이동하며 공격력 130% 피해 (치명 가능).',
    skill = function(b, f)
      for k = 0, 2 + f.star do
        b:later(k * 0.22, function()
          local es = b:alive(foe(f))
          if not f.alive or #es == 0 then return end
          local t = es[floor(b:r() * #es) + 1]
          b:teleport(f, t.x - fwd(f) * 0.6, t.y)
          f.target = t
          f.retarget = 1
          b:damage(f, t, f.atk * 1.3, { kind = 'skill', canCrit = true })
        end)
      end
    end,
  },
  -- ── 해금 유닛
  {
    id = 'general', name = '청룡도 장수', emoji = '🐉', cost = 3, traits = { 'guard', 'east' }, theme = 'east', locked = true,
    hp = 1250, atk = 85, as = 0.7, range = 1, armor = 45, mana = 100, startMana = 20,
    skillName = '청룡언월', skillDesc = '청룡도를 크게 휘둘러 주변 적에게 공격력 250% 피해, 쓰러뜨린 적마다 최대 체력 12% 보호막. 체력이 처음 절반 아래로 떨어지면 공격력 +50%.',
    skill = function(b, f)
      for _, e in ipairs(b:inRadius(f.x, f.y, 2, foe(f))) do
        b:damage(f, e, f.atk * 2.5, { kind = 'skill' })
        if not e.alive then f.shield = f.shield + f.maxHp * 0.12 end
      end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 2, color = '#6daa2c', style = 'blade' })
      b:emit({ k = 'shake', v = 5 })
    end,
    own = function() return { {
      id = 'wrath',
      onDamaged = function(b, f)
        if f.st.wrath or f.hp >= f.maxHp * 0.5 then return end
        f.st.wrath = 1
        f.dmgMult = f.dmgMult + 0.5
        b:label(f, '분노!', '#d34549')
      end,
    } } end,
  },
  {
    id = 'phoenix', name = '불사조', emoji = '🔥', cost = 3, traits = { 'arcane', 'undead' }, locked = true,
    hp = 700, atk = 70, as = 0.7, range = 3, armor = 20, mana = 90,
    skillName = '화염 폭풍', skillDesc = '모든 적에게 공격력 130% 피해. 처음 쓰러지면 체력을 모두 회복하며 되살아나 폭발한다.',
    skill = function(b, f)
      for _, e in ipairs(b:alive(foe(f))) do
        b:emit({ k = 'ring', x = e.x, y = e.y, r = 0.7, color = '#ff7043', style = 'fire' })
        b:damage(f, e, f.atk * 1.3, { kind = 'skill' })
      end
      b:emit({ k = 'shake', v = 4 })
    end,
    own = function() return { {
      id = 'rebirth',
      onLethal = function(b, f)
        if f.st.reborn then return false end
        f.st.reborn = 1
        f.hp = f.maxHp
        b:count('rebirth', f)
        b:banner('불사조 부활!', '#ffb74d')
        for _, e in ipairs(b:inRadius(f.x, f.y, 2, foe(f))) do b:damage(f, e, f.atk * 3, { kind = 'skill' }) end
        b:emit({ k = 'ring', x = f.x, y = f.y, r = 2, color = '#ff7043', style = 'fire' })
        return true
      end,
    } } end,
  },
  {
    id = 'dragonknight', name = '용기사', emoji = '🐲', cost = 3, traits = { 'guard', 'beast' }, locked = true,
    hp = 1200, atk = 80, as = 0.7, range = 1, armor = 45, mana = 100,
    skillName = '용의 숨결', skillDesc = '앞쪽 넓은 범위에 공격력 260% 피해, 자신에게 체력 30% 보호막.',
    skill = function(b, f)
      local cx = f.x + fwd(f) * 1.2
      for _, e in ipairs(b:inRadius(cx, f.y, 1.8, foe(f))) do b:damage(f, e, f.atk * 2.6, { kind = 'skill' }) end
      f.shield = f.shield + f.maxHp * 0.3
      b:emit({ k = 'ring', x = cx, y = f.y, r = 1.8, color = '#ff8a3d', style = 'fire' })
    end,
  },
  {
    id = 'shadowlord', name = '그림자 군주', emoji = '👤', cost = 3, traits = { 'shadow', 'undead' }, locked = true,
    hp = 750, atk = 85, as = 0.8, range = 1, armor = 20, mana = 80, crit = 0.25,
    skillName = '분신술', skillDesc = '자신의 능력치 50%를 가진 그림자 분신 2기를 소환한다.',
    skill = function(b, f)
      for i = 0, 1 do
        b:summon(f.side, M.SHADE, f.x, f.y + (i ~= 0 and 0.6 or -0.6), { maxHp = f.maxHp * 0.5, atk = f.atk * 0.5, as = f.as, crit = f.crit, critDmg = f.critDmg })
      end
    end,
  },
}
M.UNITS = U
M.UNIT = {}
for _, u in ipairs(U) do M.UNIT[u.id] = u end

return M
