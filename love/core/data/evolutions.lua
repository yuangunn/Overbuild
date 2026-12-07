-- ★3 진화: src/core/data/evolutions.ts. ★3 유닛이 정해진 아이템(또는 그 아이템이 재료인 조합 아이템)을 들면 스킬이 바뀐다.
-- { item, name, desc, skill(b, f), own?() } — run.buildBattle이 템플릿의 스킬을 바꿔 끼운다
local U = require 'core.data.units'
local max, abs = math.max, math.abs
local foe, aim, fwd = U.foe, U.aim, U.fwd

local function fireball(b, f, t)
  b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = '#ff9d3c', style = 'fire' })
  for _, e in ipairs(b:inRadius(t.x, t.y, 1.2, foe(f))) do b:damage(f, e, f.atk * (e == t and 3 or 1.2), { kind = 'skill' }) end
  b:emit({ k = 'ring', x = t.x, y = t.y, r = 1.2, color = '#ff9d3c', style = 'fire' })
end

return {
  shieldbearer = {
    item = 'helm', name = '철벽 요새', desc = '자신은 최대 체력 70%, 아군 전체는 각자 30% 보호막. 넓게 도발한다.',
    skill = function(b, f)
      f.shield = f.shield + f.maxHp * 0.7
      for _, a in ipairs(b:alive(f.side)) do if a ~= f then a.shield = a.shield + a.maxHp * 0.3 end end
      for _, e in ipairs(b:inRadius(f.x, f.y, 3.5, foe(f))) do e.target = f; e.retarget = 3 end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 3.5, color = '#7fb4ff', style = 'shield' })
    end,
  },
  apprentice = {
    item = 'rune', name = '유성우', desc = '서로 다른 적 셋에게 화염구 (대상 300%, 주변 120%).',
    skill = function(b, f)
      local first = aim(b, f)
      if not first then return end
      local ts = { first }
      for _, e in ipairs(b:nearestN(first.x, first.y, foe(f), 2, 9, first)) do ts[#ts + 1] = e end
      for i, t in ipairs(ts) do b:later((i - 1) * 0.15, function() if f.alive and t.alive then fireball(b, f, t) end end) end
    end,
  },
  ranger = {
    item = 'feather', name = '화살 폭풍', desc = '6초 동안 공격 속도 +200%, 기본 공격마다 근처 다른 적에게 60% 화살.',
    skill = function(b, f) f.buffs[#f.buffs + 1] = { t = 6, as = 2 }; f.st.storm = b.t + 6 end,
    own = function() return { {
      id = 'arrowstorm',
      onAttack = function(b, f, t)
        if not (b.t < (f.st.storm or 0)) then return end
        local o = b:nearest(t.x, t.y, t.side, function(e) return e ~= t end, 2.5)
        if not o then return end
        b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = o.x, y2 = o.y, color = '#b6f36b' })
        b:damage(f, o, f.atk * 0.6, { kind = 'proc' })
      end,
    } } end,
  },
  cutthroat = {
    item = 'dice', name = '암살', desc = '대상에게 공격력 300% 확정 치명타. 처치하면 마나가 다시 가득 찬다.',
    skill = function(b, f)
      local t = aim(b, f)
      if not t then return end
      b:damage(f, t, f.atk * 3, { kind = 'skill', force = true })
      if not t.alive then
        f.st.chain = (f.st.chain or 0) + 1
        if f.st.chain <= 6 then f.mana = f.maxMana; b:label(f, '연쇄 암살!', '#ff6fae') end
      end
    end,
  },
  skeleton_w = {
    item = 'charm', name = '불멸의 뼈', desc = '체력 50% 회복, 6초간 방어력 +100. 주변 아군도 체력 20% 회복.',
    skill = function(b, f)
      b:heal(f, f.maxHp * 0.5)
      f.buffs[#f.buffs + 1] = { t = 6, armor = 100 }
      for _, a in ipairs(b:inRadius(f.x, f.y, 2, f.side)) do if a ~= f then b:heal(a, a.maxHp * 0.2) end end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 2, color = '#9dffb0', style = 'holy' })
    end,
  },
  wolf = {
    item = 'fang', name = '피의 사냥', desc = '가장 약한 적에게 도약해 공격력 260% (치명 가능). 처치하면 다음 적에게 다시 도약 (3번까지).',
    skill = function(b, f)
      for _ = 1, 3 do
        local t = b:lowest(foe(f))
        if not t or not f.alive then return end
        b:teleport(f, t.x - fwd(f) * 0.6, t.y)
        f.target = t
        f.retarget = 3
        b:damage(f, t, f.atk * 2.6, { kind = 'skill', canCrit = true })
        if t.alive then return end
      end
    end,
  },
  frostwitch = {
    item = 'crystal', name = '절대 영도', desc = '대상 주변 넓게 공격력 220% 피해, 2초 빙결.',
    skill = function(b, f)
      local t = aim(b, f)
      if not t then return end
      for _, e in ipairs(b:inRadius(t.x, t.y, 2.4, foe(f))) do b:damage(f, e, f.atk * 2.2, { kind = 'skill' }); e.stunT = max(e.stunT, 2) end
      b:emit({ k = 'ring', x = t.x, y = t.y, r = 2.4, color = '#8fe3ff', style = 'ice' })
    end,
  },
  sniper = {
    item = 'sword', name = '삼연 저격', desc = '체력 비율이 가장 낮은 적에게 공격력 450% 저격을 세 번 (치명 가능).',
    skill = function(b, f)
      for i = 0, 2 do
        b:later(i * 0.25, function()
          local t = b:lowest(foe(f))
          if not t or not f.alive then return end
          b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = '#fff176', style = 'snipe' })
          b:damage(f, t, f.atk * 4.5, { kind = 'skill', canCrit = true })
        end)
      end
    end,
  },
  golem = {
    item = 'helm', name = '대지 분쇄', desc = '넓은 범위에 공격력 300% 피해, 2.5초 기절. 자신은 체력 40% 보호막.',
    skill = function(b, f)
      for _, e in ipairs(b:inRadius(f.x, f.y, 2.2, foe(f))) do b:damage(f, e, f.atk * 3, { kind = 'skill' }); e.stunT = max(e.stunT, 2.5) end
      f.shield = f.shield + f.maxHp * 0.4
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 2.2, color = '#c9a36b', style = 'earth' })
      b:emit({ k = 'shake', v = 6 })
    end,
  },
  necromancer = {
    item = 'ring', name = '망자의 군단', desc = '능력치 70%인 해골 졸개 (3+★)기를 소환한다.',
    skill = function(b, f)
      for i = 0, 3 + f.star - 1 do
        b:summon(f.side, U.SKELETON, f.x + fwd(f) * 0.9, f.y + (i - (2 + f.star) / 2) * 0.45, { maxHp = f.maxHp * 0.7, atk = f.atk * 0.7 })
      end
    end,
  },
  bear = {
    item = 'fang', name = '광포한 포효', desc = '주변 적에게 공격력 260% 피해, 아군 전체 공격 속도 +60%·피해 +25% (6초).',
    skill = function(b, f)
      for _, e in ipairs(b:inRadius(f.x, f.y, 1.8, foe(f))) do b:damage(f, e, f.atk * 2.6, { kind = 'skill' }) end
      for _, a in ipairs(b:alive(f.side)) do a.buffs[#a.buffs + 1] = { t = 6, as = 0.6, dmg = 0.25 } end
      b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.8, color = '#ffb74d', style = 'roar' })
      b:emit({ k = 'shake', v = 6 })
    end,
  },
  stormcaller = {
    item = 'rune', name = '뇌신의 심판', desc = '번개가 적 사이를 (8+★)번 튕기며 매번 공격력 220% 피해 (줄지 않음).',
    skill = function(b, f)
      local cur = aim(b, f)
      local px, py = f.x, f.y
      local last = nil
      local i = 0
      while i < 8 + f.star and cur do
        b:emit({ k = 'line', x1 = px, y1 = py, x2 = cur.x, y2 = cur.y, color = '#9be7ff' })
        b:damage(f, cur, f.atk * 2.2, { kind = 'skill' })
        px, py, last = cur.x, cur.y, cur
        cur = b:nearest(px, py, foe(f), function(e) return e ~= last end, 4)
        if not cur and last.alive then cur = last end
        i = i + 1
      end
    end,
  },
  bladedancer = {
    item = 'dice', name = '천 개의 칼날', desc = '3초간 넓게 16번 공격력 75% 피해 (치명 가능).',
    skill = function(b, f)
      for k = 0, 15 do
        b:later(k * 0.19, function()
          if not f.alive then return end
          for _, e in ipairs(b:inRadius(f.x, f.y, 1.8, foe(f))) do b:damage(f, e, f.atk * 0.75, { kind = 'skill', canCrit = true }) end
          b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.8, color = '#ff6fae', style = 'blade' })
        end)
      end
    end,
  },
  phoenix = {
    item = 'charm', name = '영원의 불꽃', desc = '모든 적에게 공격력 200% 피해, 3초 동안 공격력 30%씩 세 번 불태운다.',
    skill = function(b, f)
      for _, e in ipairs(b:alive(foe(f))) do
        b:emit({ k = 'ring', x = e.x, y = e.y, r = 0.8, color = '#ff7043', style = 'fire' })
        b:damage(f, e, f.atk * 2, { kind = 'skill' })
        for d = 1, 3 do b:later(d, function() b:damage(f, e, f.atk * 0.3, { kind = 'proc' }) end) end
      end
      b:emit({ k = 'shake', v = 5 })
    end,
  },
  dragonknight = {
    item = 'sword', name = '용왕의 분노', desc = '앞쪽 가로 한 줄 전체에 공격력 350% 피해, 자신에게 체력 50% 보호막.',
    skill = function(b, f)
      for _, e in ipairs(b:alive(foe(f))) do
        if abs(e.y - f.y) < 1.3 and (e.x - f.x) * fwd(f) > -0.5 then b:damage(f, e, f.atk * 3.5, { kind = 'skill' }) end
      end
      f.shield = f.shield + f.maxHp * 0.5
      for i = 1, 4 do b:emit({ k = 'ring', x = f.x + fwd(f) * i * 1.6, y = f.y, r = 1.3, color = '#ff8a3d', style = 'fire' }) end
      b:emit({ k = 'shake', v = 6 })
    end,
  },
  shadowlord = {
    item = 'ring', name = '그림자 군단', desc = '자신의 능력치 70%를 가진 그림자 분신 4기를 소환한다.',
    skill = function(b, f)
      for i = 0, 3 do
        b:summon(f.side, U.SHADE, f.x, f.y + (i - 1.5) * 0.5, { maxHp = f.maxHp * 0.7, atk = f.atk * 0.7, as = f.as, crit = f.crit, critDmg = f.critDmg })
      end
    end,
  },
}
