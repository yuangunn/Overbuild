-- 적 유닛과 라운드별 웨이브: src/core/data/enemies.ts. 난이도 곡선은 enemyMult 하나로 조절한다.
local U = require 'core.data.units'
local R = require 'core.rng'
local pick, pickW, rand, shuffle = R.pick, R.pickW, R.rand, R.shuffle
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local M = {}
local foe = U.foe

-- 폭발: 주변 r 안의 sides 진영에게 피해 (자폭 고블린은 제 편도 휘말린다)
local function blast(b, f, r, dmg, sides, color)
  b:emit({ k = 'ring', x = f.x, y = f.y, r = r, color = color, style = 'fire' })
  b:emit({ k = 'shake', v = 4 })
  for _, side in ipairs(sides) do
    for _, e in ipairs(b:inRadius(f.x, f.y, r, side)) do
      if e ~= f then b:damage(f, e, dmg, { kind = 'proc', noMult = true }) end
    end
  end
end

M.ENEMY_LIST = {} -- 정의 순서 그대로 (TS Object.values(ENEMIES)와 같은 순서)
local function E(o)
  M.ENEMY_LIST[#M.ENEMY_LIST + 1] = o
  o.cost = o.cost or 0
  o.traits = o.traits or {}
  o.skillName = o.skillName or ''
  o.skillDesc = o.skillDesc or ''
  return o
end

local EN = {}
M.ENEMIES = EN

EN.slime = E({ id = 'slime', name = '슬라임', emoji = '🟢', hp = 420, atk = 34, as = 0.7, range = 1, armor = 5, mana = 0 })
EN.goblin = E({ id = 'goblin', name = '고블린', emoji = '👺', hp = 360, atk = 40, as = 0.95, range = 1, armor = 5, mana = 0 })
EN.thrower = E({ id = 'thrower', name = '고블린 투척수', emoji = '💣', hp = 300, atk = 42, as = 0.7, range = 3, armor = 0, mana = 0 })
EN.orc = E({
  id = 'orc', name = '오크 전사', emoji = '👹', hp = 800, atk = 55, as = 0.65, range = 1, armor = 30, mana = 80,
  skillName = '강타', skillDesc = '대상에게 공격력 250% 피해, 1.2초 기절.',
  skill = function(b, f)
    local t = f.target
    if not (t and t.alive) then return end
    b:damage(f, t, f.atk * 2.5, { kind = 'skill' })
    t.stunT = max(t.stunT, 1.2)
  end,
})
EN.bat = E({
  id = 'bat', name = '박쥐', emoji = '🦇', hp = 340, atk = 45, as = 1.0, range = 1, armor = 5, mana = 100, startMana = 100,
  skillName = '급습', skillDesc = '적 후열로 날아간다.',
  skill = function(b, f)
    local t = b:backline(foe(f))
    if not t then return end
    b:teleport(f, max(0.3, t.x - 0.7), t.y)
    f.target = t
    f.retarget = 3
  end,
})
EN.shaman = E({
  id = 'shaman', name = '도마뱀 주술사', emoji = '🦎', hp = 420, atk = 34, as = 0.7, range = 3, armor = 10, mana = 70,
  skillName = '치유', skillDesc = '체력 비율이 가장 낮은 아군을 공격력 500%만큼 치유.',
  skill = function(b, f)
    local a = b:lowest(f.side)
    if a then
      b:heal(a, f.atk * 5)
      b:emit({ k = 'ring', x = a.x, y = a.y, r = 0.8, color = '#9dffb0', style = 'holy' })
    end
  end,
})
EN.skelarcher = E({ id = 'skelarcher', name = '해골 궁수', emoji = '☠️', hp = 420, atk = 50, as = 0.75, range = 4, armor = 10, mana = 0 })
EN.demon = E({
  id = 'demon', name = '악마 병사', emoji = '👿', hp = 950, atk = 70, as = 0.75, range = 1, armor = 35, mana = 70,
  skillName = '지옥불', skillDesc = '주변 적에게 공격력 200% 피해.',
  skill = function(b, f)
    for _, e in ipairs(b:inRadius(f.x, f.y, 1.5, foe(f))) do b:damage(f, e, f.atk * 2, { kind = 'skill' }) end
    b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.5, color = '#ff5252', style = 'fire' })
  end,
})
EN.spider = E({
  id = 'spider', name = '독거미', emoji = '🕷️', hp = 650, atk = 55, as = 0.75, range = 3, armor = 15, mana = 60,
  skillName = '거미줄', skillDesc = '대상에게 공격력 150% 피해, 2초 기절.',
  skill = function(b, f)
    local t = f.target
    if not (t and t.alive) then return end
    b:damage(f, t, f.atk * 1.5, { kind = 'skill' })
    t.stunT = max(t.stunT, 2)
  end,
})
EN.troll = E({
  id = 'troll', name = '트롤 족장', emoji = '🦍', size = 0.95, hp = 3200, atk = 115, as = 0.7, range = 1, armor = 40, mana = 80,
  skillName = '대지 분쇄', skillDesc = '주변 적에게 공격력 220% 피해, 1초 기절.',
  skill = function(b, f)
    for _, e in ipairs(b:inRadius(f.x, f.y, 2, foe(f))) do b:damage(f, e, f.atk * 2.2, { kind = 'skill' }); e.stunT = max(e.stunT, 1) end
    b:emit({ k = 'ring', x = f.x, y = f.y, r = 2, color = '#a1887f', style = 'earth' })
    b:emit({ k = 'shake', v = 6 })
  end,
})
EN.scorpion = E({
  id = 'scorpion', name = '심연 전갈', emoji = '🦂', size = 0.95, hp = 3300, atk = 98, as = 0.8, range = 1, armor = 50, mana = 60,
  skillName = '독침', skillDesc = '대상에게 공격력 300% 피해, 주변 적 둔화.',
  skill = function(b, f)
    local t = f.target
    if not (t and t.alive) then return end
    b:damage(f, t, f.atk * 3, { kind = 'skill' })
    for _, e in ipairs(b:inRadius(t.x, t.y, 2, foe(f))) do e.slowT = 3 end
    b:emit({ k = 'ring', x = t.x, y = t.y, r = 2, color = '#b2ff59', style = 'poison' })
  end,
})
-- ── 기믹 적
EN.kingslime = E({
  id = 'kingslime', name = '왕슬라임', emoji = '🟠', size = 0.88, hp = 560, atk = 36, as = 0.7, range = 1, armor = 5, mana = 0,
  skillName = '분열', skillDesc = '쓰러지면 체력·공격력 45%인 꼬마 슬라임 둘로 나뉜다.',
  own = function() return { {
    id = 'split',
    onDeath = function(b, f)
      for _, dy in ipairs({ -0.45, 0.45 }) do b:summon(f.side, EN.slimelet, f.x, f.y + dy, { maxHp = f.maxHp * 0.45, atk = f.atk * 0.45 }) end
      b:label(f, '분열!', '#6daa2c')
    end,
  } } end,
})
EN.slimelet = E({ id = 'slimelet', name = '꼬마 슬라임', emoji = '🟢', size = 0.55, hp = 200, atk = 18, as = 0.9, range = 1, armor = 0, mana = 0 })
EN.bomber = E({
  id = 'bomber', name = '자폭 고블린', emoji = '🧨', hp = 260, atk = 55, as = 1, range = 1, armor = 0, mana = 0, speed = 2.6,
  skillName = '자폭', skillDesc = '붙자마자 터져 주변(아군·적 모두)에게 공격력 350% 피해. 쓰러져도 터진다.',
  own = function() return { {
    id = 'bomb',
    onAttack = function(b, f) b:kill(f, nil) end,
    onDeath = function(b, f) b:label(f, '펑!', '#ff7a2e'); blast(b, f, 1.5, f.atk * 3.5, { 0, 1 }, '#ff7a2e') end,
  } } end,
})
EN.treasure = E({
  id = 'treasure', name = '보물 고블린', emoji = '💰', hp = 360, atk = 0, as = 0.5, range = 1, armor = 0, mana = 0, speed = 1.5, flee = 10,
  skillName = '도주', skillDesc = '싸우지 않고 도망치다 10초 뒤 사라진다. 잡으면 골드를 쏟는다.',
  own = function() return { { id = 'treasure', onDeath = function(b, f) b:count('treasure', f); b:banner('보물 고블린 처치!', '#dad45e') end } } end,
})
EN.priest = E({
  id = 'priest', name = '강령 사제', emoji = '🧟', hp = 480, atk = 40, as = 0.7, range = 3, armor = 10, mana = 70, startMana = 35,
  skillName = '해골 부르기', skillDesc = '해골 졸개 2기를 부른다.',
  skill = function(b, f)
    for _, dy in ipairs({ -0.6, 0.6 }) do b:summon(f.side, U.SKELETON, f.x - 0.9, f.y + dy, { maxHp = f.maxHp * 0.5, atk = f.atk * 0.8 }) end
    b:emit({ k = 'ring', x = f.x, y = f.y, r = 1, color = '#6dc2ca', style = 'spirit' })
  end,
})
EN.wraith = E({
  id = 'wraith', name = '망령 기사', emoji = '⚔️', hp = 640, atk = 55, as = 0.75, range = 1, armor = 25, mana = 0,
  skillName = '불사', skillDesc = '처음 쓰러지면 체력 50%로 되살아난다.',
  own = function() return { {
    id = 'undying',
    onLethal = function(b, f)
      if f.st.rev then return false end
      f.st.rev = 1
      f.hp = f.maxHp * 0.5
      b:label(f, '되살아남!', '#6dc2ca')
      return true
    end,
  } } end,
})
-- ── 동방에서 흘러든 요괴
EN.dokkaebi = E({
  id = 'dokkaebi', name = '도깨비', emoji = '👹', hp = 540, atk = 45, as = 0.75, range = 1, armor = 20, mana = 0,
  skillName = '도깨비불', skillDesc = '쓰러지면 도깨비불 둘이 튀어나와 달려든다 (닿으면 터짐).',
  own = function() return { {
    id = 'wisps',
    onDeath = function(b, f)
      for _, dy in ipairs({ -0.45, 0.45 }) do b:summon(f.side, EN.wisp, f.x, f.y + dy, { maxHp = f.maxHp * 0.25, atk = f.atk * 0.6 }) end
      b:label(f, '도깨비불!', '#d27d2c')
    end,
  } } end,
})
EN.wisp = E({
  id = 'wisp', name = '도깨비불', emoji = '🔥', size = 0.55, hp = 170, atk = 40, as = 1, range = 1, armor = 0, mana = 0, speed = 2.8,
  skillName = '불씨', skillDesc = '닿으면 터져 주변 적에게 공격력 150% 피해.',
  own = function() return { {
    id = 'wispbomb',
    onAttack = function(b, f) b:kill(f, nil) end,
    onDeath = function(b, f) blast(b, f, 1.1, f.atk * 1.5, { foe(f) }, '#d27d2c') end,
  } } end,
})
EN.clubber = E({
  id = 'clubber', name = '방망이 도깨비', emoji = '👺', hp = 420, atk = 46, as = 0.7, range = 3, armor = 10, mana = 80, startMana = 20,
  skillName = '뚝딱', skillDesc = '방망이를 두드려 모든 아군에게 공격력 180% 보호막.',
  skill = function(b, f)
    for _, a in ipairs(b:alive(f.side)) do a.shield = a.shield + f.atk * 1.8 end
    b:label(f, '뚝딱!', '#dad45e')
    b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.5, color = '#dad45e', style = 'shield' })
  end,
})
EN.lantern = E({
  id = 'lantern', name = '등롱 요괴', emoji = '🏮', hp = 440, atk = 42, as = 0.7, range = 3, armor = 10, mana = 70,
  skillName = '도깨비 등불', skillDesc = '대상 주변에 불을 뿌려 공격력 140% 피해, 1.5초 동안 화상 (그 피해의 30%).',
  skill = function(b, f)
    local t = (f.target and f.target.alive) and f.target or b:nearest(f.x, f.y, foe(f))
    if not t then return end
    for _, e in ipairs(b:inRadius(t.x, t.y, 1, foe(f))) do
      local d = b:damage(f, e, f.atk * 1.4, { kind = 'skill' })
      for _, s in ipairs({ 0.5, 1, 1.5 }) do b:later(s, function() b:damage(f, e, d * 0.1, { kind = 'proc', noMult = true }) end) end
    end
    b:emit({ k = 'ring', x = t.x, y = t.y, r = 1, color = '#d27d2c', style = 'fire' })
  end,
})
EN.jiangshi = E({
  id = 'jiangshi', name = '강시', emoji = '🧟', hp = 820, atk = 50, as = 0.6, range = 1, armor = 35, mana = 0, speed = 1.2,
  skillName = '흡기', skillDesc = '때린 대상의 체력을 빨아들이고 둔화시킨다.',
  own = U.jiangshiOwn,
})
-- ── 정예 (라운드마다 둘 중 하나, 원정 시작 때 정해져 미리 보인다)
EN.goblinking = E({
  id = 'goblinking', name = '고블린 왕', emoji = '👑', size = 0.95, hp = 2900, atk = 80, as = 0.8, range = 1, armor = 30, mana = 70, startMana = 20,
  skillName = '징집', skillDesc = '고블린 2기를 부르고, 모든 적 공격 속도 +40% (4초).',
  skill = function(b, f)
    local g = EN.goblin
    for _, dy in ipairs({ -0.7, 0.7 }) do b:summon(f.side, g, f.x + 0.6, f.y + dy, { maxHp = g.hp * f.st.mult, atk = g.atk * f.st.mult }) end
    for _, a in ipairs(b:alive(f.side)) do a.buffs[#a.buffs + 1] = { t = 4, as = 0.4 } end
    b:banner('고블린 왕의 징집!', '#6daa2c')
    b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.6, color = '#6daa2c', style = 'roar' })
  end,
})
EN.lich = E({
  id = 'lich', name = '리치', emoji = '☠️', size = 0.95, hp = 3400, atk = 95, as = 0.7, range = 3, armor = 30, mana = 80, startMana = 30,
  skillName = '망자 소생', skillDesc = '쓰러진 적 2명을 체력 60%로 되살린다. 되살릴 적이 없으면 대상 주변에 공격력 220% 피해와 둔화.',
  skill = function(b, f)
    local all = {}
    for _, x in ipairs(b.fighters) do
      if x.side == f.side and not x.alive and not x.boss and not x.summoned and not x.tpl.flee then all[#all + 1] = x end
    end
    local dead = {}
    for i = max(1, #all - 1), #all do dead[#dead + 1] = all[i] end
    for _, x in ipairs(dead) do
      x.alive = true
      x.hp = x.maxHp * 0.6
      x.stunT = 0
      x.cd = 0.5
      b:emit({ k = 'spawn', uid = x.uid })
      x.st.raised = 1
      b:label(x, '소생!', '#6dc2ca')
    end
    if #dead > 0 then b:banner('리치가 망자를 일으킨다!', '#6dc2ca'); return end
    local t = (f.target and f.target.alive) and f.target or b:nearest(f.x, f.y, foe(f))
    if not t then return end
    for _, e in ipairs(b:inRadius(t.x, t.y, 1.8, foe(f))) do b:damage(f, e, f.atk * 2.2, { kind = 'skill' }); e.slowT = 2 end
    b:emit({ k = 'ring', x = t.x, y = t.y, r = 1.8, color = '#6dc2ca', style = 'ice' })
  end,
})
EN.gumiho = E({
  id = 'gumiho', name = '구미호', emoji = '🦊', size = 0.95, hp = 2400, atk = 80, as = 0.85, range = 2, armor = 25, mana = 80, dodge = 0.3,
  skillName = '여우불', skillDesc = '무작위 적 넷에게 여우불을 날려 공격력 150% 피해. 기본 공격 30%를 피하고, 체력 60%·30%에서 꼬리 분신 둘을 부른다.',
  skill = function(b, f)
    local es = b:alive(foe(f))
    local i = 0
    while i < 4 and #es > 0 do
      local t = es[floor(b:r() * #es) + 1]
      b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = '#6dc2ca', style = 'spirit' })
      b:damage(f, t, f.atk * 1.5, { kind = 'skill' })
      i = i + 1
    end
    b:banner('구미호의 여우불!', '#6dc2ca')
  end,
  own = function() return { {
    id = 'tails',
    onDamaged = function(b, f)
      local ph = f.st.phase or 0
      local th = ({ 0.6, 0.3 })[ph + 1]
      if th == nil or f.hp >= f.maxHp * th then return end
      f.st.phase = ph + 1
      b:banner('구미호가 꼬리를 나눈다!', '#6dc2ca')
      for _, dy in ipairs({ -0.8, 0.8 }) do b:summon(f.side, EN.foxclone, f.x - 0.5, f.y + dy, { maxHp = f.maxHp * 0.2, atk = f.atk * 0.4 }) end
    end,
  } } end,
})
EN.foxclone = E({ id = 'foxclone', name = '꼬리 분신', emoji = '🦊', size = 0.6, hp = 600, atk = 40, as = 0.9, range = 1, armor = 10, mana = 0, dodge = 0.3 })
EN.boss = E({
  id = 'boss', name = '심연의 군주', emoji = '😈', boss = true, hp = 8500, atk = 120, as = 0.7, range = 1.5, armor = 60, mana = 60,
  skillName = '멸망의 파동', skillDesc = '모든 적에게 최대 체력 18% + 공격력 50% 피해. 체력 66%·33%에서 격노하며 악마를 부른다.',
  skill = function(b, f)
    for _, e in ipairs(b:alive(foe(f))) do b:damage(f, e, e.maxHp * 0.18 + f.atk * 0.5, { kind = 'skill' }) end
    b:banner('멸망의 파동', '#ff4d6d')
    b:emit({ k = 'ring', x = f.x, y = f.y, r = 9, color = '#ff4d6d', style = 'dark' })
    b:emit({ k = 'shake', v = 10 })
  end,
  own = function() return { {
    id = 'phase',
    onDamaged = function(b, f)
      local ph = f.st.phase or 0
      local th = ({ 0.66, 0.33 })[ph + 1]
      if th == nil or f.hp >= f.maxHp * th then return end
      f.st.phase = ph + 1
      f.asBonus = f.asBonus + 0.35
      b:banner('심연의 군주가 격노한다!', '#ff4d6d')
      local d = EN.demon
      for i = 0, 1 do b:summon(f.side, d, f.x - 0.8, f.y + (i ~= 0 and 0.8 or -0.8), { maxHp = d.hp * f.st.mult, atk = d.atk * f.st.mult }) end
    end,
  } } end,
})

-- ── 정예 접두사 (이름 앞에 붙고 오라 색으로 보인다)
local function affMod(m) return function(f) f.own[#f.own + 1] = m end end
M.AFFIXES = {
  {
    id = 'fire', name = '화염', color = '#ff7a2e', desc = '때린 대상을 1.5초 동안 불태운다 (그 피해의 45%).',
    apply = affMod({
      id = 'fire',
      onHit = function(b, f, t, dealt, info)
        if info.kind == 'proc' then return end
        for _, d in ipairs({ 0.5, 1, 1.5 }) do b:later(d, function() b:damage(f, t, dealt * 0.15, { kind = 'proc', noMult = true }) end) end
      end,
    }),
  },
  {
    id = 'frost', name = '서리', color = '#8fe3ff', desc = '때린 대상을 둔화시키고, 쓰러지면 주변 아군을 1.2초 얼린다.',
    apply = affMod({
      id = 'frost',
      onHit = function(_, _, t, _, info) if info.kind ~= 'proc' then t.slowT = max(t.slowT, 1.5) end end,
      onDeath = function(b, f)
        for _, e in ipairs(b:inRadius(f.x, f.y, 1.6, foe(f))) do e.stunT = max(e.stunT, 1.2) end
        b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.6, color = '#8fe3ff', style = 'ice' })
      end,
    }),
  },
  {
    id = 'volt', name = '과부하', color = '#6dc2ca', desc = '체력 50% 보호막. 쓰러지면 폭발해 주변 아군에게 최대 체력 25% 피해.',
    apply = function(f)
      f.shield = f.shield + f.maxHp * 0.5
      f.own[#f.own + 1] = { id = 'volt', onDeath = function(b, d) blast(b, d, 1.6, d.maxHp * 0.25, { foe(d) }, '#6dc2ca') end }
    end,
  },
  { id = 'giant', name = '거대', color = '#dad45e', desc = '체력 2배, 공격력 +20%, 몸집이 커진다.', apply = function(f) f.maxHp = f.maxHp * 2; f.atk = f.atk * 1.2; f.size = max(f.size, 0.92) end },
}
M.AFFIX = {}
for _, a in ipairs(M.AFFIXES) do M.AFFIX[a.id] = a end
function M.applyAffix(f, id)
  local a = M.AFFIX[id]
  if not a then return end
  a.apply(f)
  f.name = a.name .. ' ' .. f.name
  f.glow = a.color
end

-- ponytail: 난이도 곡선은 이 한 줄. 무한 원정(16R~)은 15R 배율에서 n라운드 뒤 ×1.3ⁿ × 1.01^(n²)
M.ENDLESS_ARMOR = 30
local function quad(r) return 1 + 0.35 * (r - 1) + 0.045 * (r - 1) ^ 2 end
-- 거듭제곱은 곱셈을 되풀이한다 (pow는 V8과 마지막 자리가 달라 TS판과 갈라진다)
local function powi(b, n) local v = 1; for _ = 1, n do v = v * b end; return v end
function M.enemyMult(r) return r <= 15 and quad(r) or quad(15) * powi(1.3, r - 15) * powi(1.01, (r - 15) ^ 2) end

M.ZONE = { '고블린 숲', '망자의 폐허', '심연의 문' }
local COUNT = { 2, 3, 3, 4, 0, 4, 5, 5, 6, 0, 6, 7, 7, 8, 0 }
M.ELITES = { [5] = { 'troll', 'goblinking' }, [10] = { 'scorpion', 'lich', 'gumiho' }, [15] = { 'boss' } }
local ESCORT = {
  troll = { 'goblin', 'goblin', 'thrower' }, goblinking = { 'goblin', 'thrower', 'thrower' },
  scorpion = { 'orc', 'spider', 'skelarcher' }, lich = { 'wraith', 'skelarcher', 'skelarcher' }, gumiho = { 'dokkaebi', 'lantern', 'clubber' }, boss = { 'demon', 'demon', 'shaman' },
}
function M.pickElites(rng)
  local a = pick(rng, M.ELITES[5])
  return { [5] = a, [10] = pick(rng, M.ELITES[10]), [15] = 'boss' }
end
-- 무한 원정: 20·30·40… 정예(넷 중 하나), 25·35·45… 최종 보스 재등장
function M.endlessElites(rng)
  local pool = {}
  for _, k in ipairs({ 5, 10 }) do for _, x in ipairs(M.ELITES[k]) do pool[#pool + 1] = x end end
  local out = {}
  for i = 0, 16 do
    local r = 20 + i * 5
    out[r] = r % 10 == 5 and 'boss' or pick(rng, pool)
  end
  return out
end

-- 구역별 편성: n = 이번 라운드 적 수. 각 편성은 기믹 하나를 가진다
local function fill(n, head, rest, rng)
  local out = {}
  for i, v in ipairs(head) do out[i] = v end
  for _ = 1, max(0, n - #head) do out[#out + 1] = pick(rng, rest) end
  for i = #out, n + 1, -1 do out[i] = nil end
  return out
end
local function enc(name, from, make, hint, affixes) return { name = name, from = from, make = make, hint = hint, affixes = affixes } end
local function F(head, rest) return function(n, rng) return fill(n, head, rest, rng) end end
local ENCOUNTERS = {
  {
    enc('고블린 약탈대', 1, F({ 'thrower' }, { 'goblin', 'goblin', 'slime' })),
    enc('슬라임 둥지', 1, F({ 'kingslime' }, { 'slime', 'kingslime', 'thrower' }), '왕슬라임은 쓰러지면 둘로 나뉨'),
    enc('도깨비 장난', 3, F({ 'dokkaebi' }, { 'goblin', 'dokkaebi', 'thrower' }), '도깨비는 쓰러지면 도깨비불 둘이 튀어나와 터짐'),
    enc('자폭 부대', 3, F({ 'bomber', 'goblin' }, { 'bomber', 'goblin', 'thrower' }), '자폭 고블린은 붙으면 터짐 — 멀리서 잡으면 적이 휘말림'),
  },
  {
    enc('해골 궁수대', 6, F({ 'orc', 'skelarcher', 'skelarcher' }, { 'orc', 'skelarcher', 'goblin' })),
    enc('강령 의식', 6, F({ 'priest', 'wraith' }, { 'priest', 'skelarcher', 'orc' }), '강령 사제가 해골을 계속 부름 — 먼저 노리기'),
    enc('박쥐 떼', 7, F({ 'orc', 'shaman' }, { 'bat', 'bat', 'skelarcher' }), '박쥐가 후열로 날아듦'),
    enc('강시 행렬', 7, F({ 'jiangshi', 'jiangshi', 'lantern' }, { 'jiangshi', 'skelarcher', 'lantern' }), '강시는 때린 대상의 체력을 빨아들이고 둔화시킴'),
    enc('망령 기사단', 8, F({ 'wraith', 'wraith', 'shaman' }, { 'wraith', 'skelarcher', 'priest' }), '망령 기사는 한 번 되살아남'),
  },
  {
    enc('악마 군단', 11, F({ 'demon', 'demon', 'shaman' }, { 'demon', 'skelarcher', 'orc' }), nil, 1),
    enc('독거미 둥지', 11, F({ 'orc', 'spider', 'spider' }, { 'spider', 'skelarcher', 'bat' }), '거미줄에 걸리면 2초 기절', 1),
    enc('사령 군단', 12, F({ 'priest', 'wraith', 'demon' }, { 'wraith', 'priest', 'skelarcher', 'demon' }), '사제·기사가 망자를 계속 세움', 1),
    enc('백귀야행', 12, F({ 'dokkaebi', 'clubber', 'lantern' }, { 'dokkaebi', 'jiangshi', 'lantern', 'clubber' }), '동방 요괴 행렬 — 도깨비불·화상·보호막', 1),
    enc('심연 균열', 13, F({ 'demon', 'spider' }, { 'orc', 'demon', 'spider', 'bat', 'skelarcher', 'shaman', 'bomber' }), '접두사 정예 둘', 2),
  },
}
local TREASURE = 0.22

-- 웨이브: { label, kind, spawns = { {tpl, cell, mult, aff?, armor?}… }, hint? }. 칸 번호는 TS와 같은 0부터
function M.makeWave(r, rng, elites)
  elites = elites or { [5] = 'troll', [10] = 'scorpion', [15] = 'boss' }
  local m = M.enemyMult(r)
  local used = {}
  -- 적 칸: col 0 = 전열, 2 = 후열
  local function S(tpl, col)
    if col == nil then col = (EN[tpl].range >= 3 or EN[tpl].flee) and 2 or 0 end
    for _, c in ipairs({ col, 1, 2 - col }) do
      for _, row in ipairs(shuffle(rng, { 0, 1, 2, 3 })) do
        local cell = c * 4 + row
        if not used[cell] then
          used[cell] = true
          return { tpl = tpl, cell = cell, mult = m, armor = r > 15 and M.ENDLESS_ARMOR * (r - 15) or nil }
        end
      end
    end
    return { tpl = tpl, cell = 0, mult = m }
  end
  local endless = max(0, r - 15)
  local boss = elites[r] or (r == 15 and 'boss' or nil)
  if boss then
    local kind = boss == 'boss' and 'boss' or 'elite'
    local spawns = { S(boss, 1) }
    for _, t in ipairs(ESCORT[boss]) do spawns[#spawns + 1] = S(t) end
    if endless > 0 then for _, sp in ipairs(spawns) do sp.aff = pick(rng, M.AFFIXES).id end end
    return { label = (kind == 'boss' and '최종 보스' or '정예') .. ' · ' .. EN[boss].name, kind = kind, spawns = spawns, hint = EN[boss].skillName .. ': ' .. EN[boss].skillDesc }
  end
  local z = r < 5 and 1 or r < 10 and 2 or 3
  local cand = {}
  for _, e in ipairs(ENCOUNTERS[z]) do if r >= e.from then cand[#cand + 1] = e end end
  local e = pickW(rng, cand, function() return 1 end)
  local spawns = {}
  for i, t in ipairs(e.make(endless > 0 and min(12, 8 + floor(endless / 3)) or COUNT[r], rng)) do spawns[i] = S(t) end
  -- 무한 원정은 접두사가 3라운드마다 하나씩 더 붙는다
  local sh = {}
  for i, sp in ipairs(spawns) do sh[i] = sp end
  shuffle(rng, sh)
  for i = 1, min(#sh, (e.affixes or 0) + ceil(endless / 3)) do sh[i].aff = pick(rng, M.AFFIXES).id end
  local hints = {}
  if e.hint then hints[1] = e.hint end
  if r >= 2 and rand(rng) < TREASURE then
    spawns[#spawns + 1] = S('treasure')
    hints[#hints + 1] = '보물 고블린: 10초 안에 잡으면 골드'
  end
  return { label = M.ZONE[z] .. ' · ' .. e.name, kind = 'normal', spawns = spawns, hint = #hints > 0 and table.concat(hints, ' · ') or nil }
end

-- 갈림길 보물 방: 그 라운드 편성에서 둘만 남기고 보물 고블린 셋
function M.treasureWave(r, rng)
  local keep = {}
  for _, sp in ipairs(M.makeWave(r, rng, {}).spawns) do
    if sp.tpl ~= 'treasure' and #keep < 2 then keep[#keep + 1] = sp end
  end
  local spawns = {}
  for i, sp in ipairs(keep) do spawns[i] = sp end
  local gob = 0
  for _, c in ipairs({ 8, 9, 10, 11, 4, 5, 6, 7 }) do
    local taken = false
    for _, sp in ipairs(keep) do if sp.cell == c then taken = true end end
    if not taken and gob < 3 then
      gob = gob + 1
      spawns[#spawns + 1] = { tpl = 'treasure', cell = c, mult = M.enemyMult(r) }
    end
  end
  return { label = '보물 창고', kind = 'normal', spawns = spawns, hint = '보물 고블린 셋 — 도망치기 전에 잡을수록 골드' }
end

return M
