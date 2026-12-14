-- 확장 유닛 67명 (LÖVE판, core/extra.lua): docs/EXPANSION.md. units.lua가 U(유닛 목록)에 붙인다.
-- 스킬은 아래 S의 부품을 조합한다. ph = 그림이 나오기 전까지 빌려 쓰는 기존 유닛 그림 (ui/sprites.lua)
return function(M, U, h)
  local foe, aim, fwd, onLine, hypot, B = h.foe, h.aim, h.fwd, h.onLine, h.hypot, h.B
  local floor, min, max = math.floor, math.min, math.max
  local function clampX(x) return max(0.3, min(B.W - 0.3, x)) end
  local function clampY(y) return max(0.3, min(B.H - 0.3, y)) end

  -- 소환물
  local function tpl(id, name, emoji, ph) return { id = id, name = name, emoji = emoji, cost = 0, traits = {}, hp = 1, atk = 1, as = 0.8, range = 1, armor = 20, mana = 0, skillName = '', skillDesc = '', ph = ph } end
  M.SPIDERLING = tpl('spiderling', '새끼 거미', '🕷️', 'spider')
  M.VINE = tpl('vine_s', '덩굴 정령', '🌿', 'spirit')
  M.BEASTPET = tpl('beastpet', '길든 짐승', '🐻', 'wolf')
  M.TENTACLE = tpl('tentacle', '촉수', '🦑', 'slime')
  M.SPRITE_S = tpl('spirit_s', '소환 정령', '🌀', 'spirit')
  M.SPRITE_S.as, M.SPRITE_S.armor = 0.9, 20
  M.TURRET = tpl('turret', '포탑', '🗼', 'golem')
  M.TURRET.range, M.TURRET.armor, M.TURRET.speed = 5, 40, 0
  M.MUMMY = tpl('mummy_s', '미라', '🧟', 'skeleton_w')
  M.MUMMY.as, M.MUMMY.armor = 0.7, 30
  M.XSUMMONS = { M.SPIDERLING, M.VINE, M.BEASTPET, M.TENTACLE, M.SPRITE_S, M.TURRET, M.MUMMY }

  -- ── 스킬 부품
  local S = {}
  local function opt(o) return o or {} end
  local function cc(e, o)
    if o.stun then e.stunT = max(e.stunT, o.stun) end
    if o.slow then e.slowT = max(e.slowT, o.slow) end
  end
  -- 대상에게 n번 (dt 간격) 공격력 m
  function S.hits(n, m, o) o = opt(o); return function(b, f)
    for k = 0, n - 1 do b:later(k * (o.dt or 0.12), function()
      local t = aim(b, f)
      if not f.alive or not t then return end
      if f.range >= 2 then b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = o.color or '#ffd166' }) end
      b:damage(f, t, f.atk * m, { kind = 'skill', canCrit = o.crit })
      cc(t, o)
    end) end
  end end
  -- 대상 주변 반지름 r에 공격력 m
  function S.blast(r, m, o) o = opt(o); return function(b, f)
    local t = aim(b, f)
    if not t then return end
    if f.range >= 2 then b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = o.color or '#ffd166' }) end
    b:emit({ k = 'ring', x = t.x, y = t.y, r = r, color = o.color or '#ffd166', style = o.style or 'earth' })
    for _, e in ipairs(b:inRadius(t.x, t.y, r, foe(f))) do b:damage(f, e, f.atk * m, { kind = 'skill' }); cc(e, o) end
  end end
  -- 자기 주변
  function S.nova(r, m, o) o = opt(o); return function(b, f)
    b:emit({ k = 'ring', x = f.x, y = f.y, r = r, color = o.color or '#ffffff', style = o.style or 'roar' })
    for _, e in ipairs(b:inRadius(f.x, f.y, r, foe(f))) do b:damage(f, e, f.atk * m, { kind = 'skill', canCrit = o.crit }); cc(e, o) end
  end end
  -- 대상 쪽 직선 (길이 len, 폭 w)
  function S.line(len, m, o) o = opt(o); return function(b, f)
    local t = aim(b, f)
    if not t then return end
    local d = hypot(t.x - f.x, t.y - f.y)
    if d == 0 then d = 1 end
    local x2, y2 = f.x + ((t.x - f.x) / d) * len, f.y + ((t.y - f.y) / d) * len
    b:emit({ k = 'line', x1 = f.x, y1 = f.y, x2 = x2, y2 = y2, color = o.color or '#ffd166' })
    for _, e in ipairs(onLine(b, f, x2, y2, o.w or 0.6)) do b:damage(f, e, f.atk * m, { kind = 'skill', canCrit = o.crit }); cc(e, o) end
  end end
  -- 무작위 적 n에게 반지름 r 폭발 (일제 사격·별비)
  function S.volley(n, m, r, o) o = opt(o); return function(b, f)
    for k = 0, n - 1 do b:later(k * 0.15, function()
      local es = b:alive(foe(f))
      if not f.alive or #es == 0 then return end
      local t = es[floor(b:r() * #es) + 1]
      b:emit({ k = 'ring', x = t.x, y = t.y, r = r, color = o.color or '#ff9d3c', style = o.style or 'fire' })
      for _, e in ipairs(b:inRadius(t.x, t.y, r, foe(f))) do b:damage(f, e, f.atk * m, { kind = 'skill' }); cc(e, o) end
    end) end
  end end
  -- 가장 다친 아군 n에게 최대 체력 p 회복
  function S.heal(n, p) return function(b, f)
    local list = b:alive(f.side)
    table.sort(list, function(a, c) return a.hp / a.maxHp < c.hp / c.maxHp end)
    for i = 1, min(n, #list) do
      b:heal(list[i], list[i].maxHp * p * f.spell)
      b:emit({ k = 'ring', x = list[i].x, y = list[i].y, r = 0.6, color = '#f0e6a0', style = 'holy' })
    end
  end end
  function S.healAll(p) return S.heal(99, p) end
  function S.healArea(r, p) return function(b, f)
    b:emit({ k = 'ring', x = f.x, y = f.y, r = r, color = '#7dffa0', style = 'holy' })
    for _, a in ipairs(b:inRadius(f.x, f.y, r, f.side)) do b:heal(a, a.maxHp * p * f.spell) end
  end end
  -- 보호막: 자신 최대 체력 p, 반지름 r 안 아군 q
  function S.shield(p, q, r) return function(b, f)
    f.shield = f.shield + f.maxHp * p
    if q > 0 then for _, a in ipairs(b:inRadius(f.x, f.y, r or 1.5, f.side)) do if a ~= f then a.shield = a.shield + a.maxHp * q end end end
    b:emit({ k = 'ring', x = f.x, y = f.y, r = r or 1.2, color = '#7fb4ff', style = 'shield' })
  end end
  -- 도발: 반지름 r 안 적이 나를 노리고, 나는 t초 방어력 +a
  function S.taunt(r, a, t) return function(b, f)
    for _, e in ipairs(b:inRadius(f.x, f.y, r, foe(f))) do e.target = f; e.retarget = t end
    f.buffs[#f.buffs + 1] = { t = t, armor = a }
    b:emit({ k = 'ring', x = f.x, y = f.y, r = r, color = '#7fb4ff', style = 'shield' })
  end end
  -- 소환: tp n마리, 능력치 k배
  function S.summon(tp, n, k) return function(b, f)
    for i = 1, n do
      b:summon(f.side, tp, f.x + fwd(f) * 0.5, f.y + (i - (n + 1) / 2) * 0.5, { maxHp = f.maxHp * k, atk = f.atk * k })
    end
  end end
  -- t초 버프: who = 'self' | 'all', dmg·as = 피해·공격 속도 보탬
  function S.buff(who, dmg, as, t) return function(b, f)
    local list = who == 'all' and b:alive(f.side) or { f }
    for _, a in ipairs(list) do a.buffs[#a.buffs + 1] = { t = t, dmg = dmg, as = as } end
    b:emit({ k = 'ring', x = f.x, y = f.y, r = who == 'all' and 3 or 0.8, color = '#ff9f43', style = 'roar' })
  end end
  -- 돌진: 대상 앞으로 뛰어들어 공격력 m
  function S.charge(m, o) o = opt(o); return function(b, f)
    local t = aim(b, f)
    if not t then return end
    b:teleport(f, clampX(t.x - fwd(f) * 0.7), t.y)
    b:damage(f, t, f.atk * m, { kind = 'skill', canCrit = o.crit })
    cc(t, o)
    f.target = t
  end end
  -- 급강하: 적 후열로 뛰어들어 공격력 m
  function S.dive(m, o) o = opt(o); return function(b, f)
    local t = b:backline(foe(f))
    if not t then return end
    b:teleport(f, clampX(t.x - fwd(f) * 0.6), t.y)
    b:damage(f, t, f.atk * m, { kind = 'skill', canCrit = true })
    f.target, f.retarget = t, 2
  end end
  -- 처형: 체력 비율이 가장 낮은 적에게 뛰어들어 공격력 m
  function S.execute(m) return function(b, f)
    local t
    for _, e in ipairs(b:alive(foe(f))) do if not t or e.hp / e.maxHp < t.hp / t.maxHp then t = e end end
    if not t then return end
    b:teleport(f, clampX(t.x - fwd(f) * 0.6), t.y)
    b:damage(f, t, f.atk * m, { kind = 'skill', canCrit = true })
    f.target = t
  end end
  -- 흡수: 대상에게 공격력 m, 준 피해의 p 회복
  function S.drain(m, p) return function(b, f)
    local t = aim(b, f)
    if not t then return end
    b:heal(f, b:damage(f, t, f.atk * m, { kind = 'skill' }) * p)
  end end
  -- 표식: 대상이 t초 받는 피해 +30%, 공격력 m
  function S.mark(m, t) return function(b, f)
    local e = aim(b, f)
    if not e then return end
    e.buffs[#e.buffs + 1] = { t = t, taken = 1.3 }
    b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = e.x, y2 = e.y, color = '#ff6060', style = 'snipe' })
    b:damage(f, e, f.atk * m, { kind = 'skill' })
  end end
  -- 작살: 대상을 내 쪽으로 끌어오고 공격력 m, 1초 기절
  function S.hook(m) return function(b, f)
    local t = aim(b, f)
    if not t then return end
    b:emit({ k = 'line', x1 = f.x, y1 = f.y, x2 = t.x, y2 = t.y, color = '#c8c8c8' })
    if not t.boss then t.x = clampX(f.x + fwd(f) * 1.2) end
    b:damage(f, t, f.atk * m, { kind = 'skill' })
    t.stunT = max(t.stunT, 1)
  end end
  -- 저주: 적 n명 t초 공격력 -30%(피해 배율), 공격력 m
  function S.curse(n, m, t) return function(b, f)
    local es = b:alive(foe(f))
    for i = 1, min(n, #es) do
      local e = es[i]
      e.buffs[#e.buffs + 1] = { t = t, dmg = -0.3 }
      b:emit({ k = 'ring', x = e.x, y = e.y, r = 0.6, color = '#9b7bff', style = 'dark' })
      b:damage(f, e, f.atk * m, { kind = 'skill' })
    end
  end end
  -- 연쇄 번개: n명을 이어 맞힌다 (공격력 m, 튈 때마다 15% 줄어듦)
  function S.chain(n, m) return function(b, f)
    local t, hit, k = aim(b, f), {}, m
    local x0, y0 = f.x, f.y
    for _ = 1, n do
      if not t then break end
      hit[t] = true
      b:emit({ k = 'line', x1 = x0, y1 = y0, x2 = t.x, y2 = t.y, color = '#7ec8ff' })
      b:damage(f, t, f.atk * k, { kind = 'skill' })
      x0, y0, k = t.x, t.y, k * 0.85
      t = b:nearest(t.x, t.y, foe(f), function(e) return not hit[e] end)
    end
  end end
  function S.both(a, c) return function(b, f) a(b, f); c(b, f) end end

  -- ── 유닛 (stats: hp, atk, as, range, armor, mana[, startMana, crit])
  local list = {}
  local function unit(id, name, emoji, cost, traits, st, skillName, skillDesc, skill, ph, theme)
    list[#list + 1] = { id = id, name = name, emoji = emoji, cost = cost, traits = traits, theme = theme,
      hp = st[1], atk = st[2], as = st[3], range = st[4], armor = st[5], mana = st[6], startMana = st[7], crit = st[8],
      skillName = skillName, skillDesc = skillDesc, skill = skill, ph = ph }
  end
  local SK = M.SKELETON
  -- 1골드
  unit('elfscout', '엘프 정찰병', '🏹', 1, { 'elf', 'hunter' }, { 480, 48, 0.85, 4, 10, 60 }, '쌍발', '대상에게 화살 두 발, 공격력 130%씩.', S.hits(2, 1.3), 'ranger')
  unit('tinker', '드워프 견습 기계공', '🔧', 1, { 'dwarf', 'gunner' }, { 520, 42, 0.75, 3, 20, 70 }, '작은 폭탄', '대상 주변 1칸에 공격력 160% 폭발.', S.blast(1, 1.6, { style = 'fire' }), 'sniper')
  unit('squire', '천상 수습 기사', '🛡️', 1, { 'celestial', 'guard' }, { 700, 42, 0.7, 1, 35, 80, 20 }, '방패 막기', '자신에게 최대 체력 40%, 주변 아군에게 15% 보호막.', S.shield(0.4, 0.15, 1.5), 'shieldbearer')
  unit('whelp', '새끼 용', '🐲', 1, { 'dragon', 'arcane' }, { 500, 45, 0.7, 3, 15, 70 }, '작은 화염구', '대상 주변 1칸에 공격력 200% 화염.', S.blast(1, 2, { color = '#ff9d3c', style = 'fire' }), 'phoenix')
  unit('bonearcher', '해골 궁사', '🏹', 1, { 'undead', 'hunter' }, { 460, 50, 0.8, 4, 10, 70 }, '관통 화살', '대상 쪽 일직선의 적에게 공격력 200%.', S.line(6, 2), 'skelarcher')
  unit('boar', '멧돼지 전사', '🐗', 1, { 'beast', 'brawler' }, { 720, 44, 0.75, 1, 25, 70 }, '들이받기', '대상에게 돌진해 공격력 180%, 1초 기절.', S.charge(1.8, { stun = 1 }), 'bear')
  unit('acolyte', '견습 사제', '🙏', 1, { 'celestial', 'healer' }, { 480, 40, 0.7, 3, 10, 70 }, '치유', '가장 다친 아군을 최대 체력 35% 회복.', S.heal(1, 0.35), 'apprentice')
  unit('sprout', '숲 정령 꼬마', '🌱', 1, { 'elf', 'summoner' }, { 500, 40, 0.75, 3, 15, 80 }, '덩굴 정령', '덩굴 정령 하나를 부른다 (능력치 60%).', S.summon(M.VINE, 1, 0.6), 'spirit')
  -- 2골드
  unit('dwarfguard', '드워프 방패병', '🛡️', 2, { 'dwarf', 'guard' }, { 820, 48, 0.7, 1, 45, 80, 20 }, '도발', '주변 2.5칸 적이 나를 노리고, 3초 동안 방어력 +60.', S.taunt(2.5, 60, 3), 'shieldbearer')
  unit('elfblade', '엘프 검무사', '🗡️', 2, { 'elf', 'shadow' }, { 600, 60, 0.9, 1, 20, 60, nil, 0.2 }, '회전 베기', '주변 1.3칸 적에게 공격력 200% (치명 가능).', S.nova(1.3, 2, { crit = true }), 'bladedancer')
  unit('dragonwarrior', '용족 전사', '🐉', 2, { 'dragon', 'brawler' }, { 850, 55, 0.75, 1, 30, 80 }, '꼬리치기', '대상 주변 1칸에 공격력 180%, 1.2초 기절.', S.blast(1, 1.8, { stun = 1.2 }), 'dragonknight')
  unit('bonepriest', '망령 사제', '💀', 2, { 'undead', 'summoner' }, { 560, 48, 0.7, 3, 15, 80 }, '해골 부르기', '해골 졸개 둘을 부른다 (능력치 50%).', S.summon(SK, 2, 0.5), 'necromancer')
  unit('wolfshaman', '늑대 주술사', '🐺', 2, { 'beast', 'healer' }, { 600, 46, 0.75, 3, 15, 75 }, '달빛 치유', '주변 2칸 아군을 최대 체력 18% 회복.', S.healArea(2, 0.18), 'shaman')
  unit('skyarcher', '천상 궁수', '🏹', 2, { 'celestial', 'hunter' }, { 520, 55, 0.8, 4, 10, 75 }, '빛의 화살비', '대상 주변 1.2칸에 공격력 140%.', S.blast(1.2, 1.4, { color = '#ffe9a8', style = 'holy' }), 'archer')
  unit('powderman', '드워프 화약병', '🧨', 2, { 'dwarf', 'gunner' }, { 600, 52, 0.7, 3, 20, 75 }, '화약통', '대상 주변 1.3칸에 공격력 220% 폭발.', S.blast(1.3, 2.2, { style = 'fire' }), 'bomber')
  unit('druid', '엘프 드루이드', '🌿', 2, { 'elf', 'healer' }, { 580, 46, 0.7, 3, 15, 80 }, '가시덩굴', '다친 아군 둘을 20% 회복하고, 대상 주변 적에게 공격력 120%·2초 둔화.', S.both(S.heal(2, 0.2), S.blast(1, 1.2, { slow = 2, color = '#7bd36b' })), 'ranger')
  unit('scalemage', '용 비늘 마법사', '❄️', 2, { 'dragon', 'arcane' }, { 540, 52, 0.7, 3, 15, 75 }, '얼음 비늘', '대상에게 비늘 셋, 공격력 100%씩·1.5초 둔화.', S.hits(3, 1, { slow = 1.5, color = '#8fd8ff' }), 'frostwitch')
  -- 3골드
  unit('steamgolem', '드워프 증기 골렘', '⚙️', 3, { 'dwarf', 'brawler' }, { 1100, 70, 0.7, 1, 45, 90 }, '증기 폭발', '주변 1.6칸 적에게 공격력 220%.', S.nova(1.6, 2.2, { style = 'earth' }), 'golem')
  unit('elfcaptain', '엘프 사냥대장', '🎯', 3, { 'elf', 'hunter' }, { 680, 78, 0.85, 4, 15, 80 }, '표식 사격', '대상에게 공격력 250%, 4초 동안 받는 피해 +30%.', S.mark(2.5, 4), 'ranger')
  unit('paladin', '성기사', '⚒️', 3, { 'celestial', 'guard' }, { 1100, 68, 0.7, 1, 45, 90 }, '신성한 망치', '대상 주변 1.2칸에 공격력 200%, 주변 아군에게 최대 체력 25% 보호막.', S.both(S.blast(1.2, 2, { style = 'holy', color = '#ffe9a8' }), S.shield(0, 0.25, 2)), 'shieldbearer')
  unit('dragonrider', '흑룡 기수', '🐉', 3, { 'dragon', 'shadow' }, { 800, 82, 0.85, 1, 25, 70, nil, 0.2 }, '급강하', '적 후열로 내려꽂혀 공격력 240% (치명 가능).', S.dive(2.4), 'dragonknight')
  unit('spiderqueen', '거미 여왕', '🕷️', 3, { 'beast', 'summoner' }, { 850, 68, 0.75, 2, 25, 85 }, '새끼 거미 떼', '새끼 거미 셋을 부른다 (능력치 35%).', S.summon(M.SPIDERLING, 3, 0.35), 'spider')
  unit('graveknight', '망령 기사', '🗡️', 3, { 'undead', 'brawler' }, { 1000, 72, 0.75, 1, 35, 80 }, '생명 흡수', '대상에게 공격력 220%, 준 피해의 50% 회복.', S.drain(2.2, 0.5), 'wraith')
  -- 4골드
  unit('artillery', '드워프 포병대장', '💣', 4, { 'dwarf', 'gunner' }, { 950, 95, 0.7, 4, 30, 90 }, '일제 사격', '무작위 적 다섯 곳에 포탄, 1칸 공격력 100%.', S.volley(5, 1, 1), 'sniper')
  unit('archmage', '엘프 대마법사', '✨', 4, { 'elf', 'arcane' }, { 850, 90, 0.7, 3, 20, 90 }, '별빛 폭풍', '대상 주변 1.8칸에 공격력 250%.', S.blast(1.8, 2.5, { color = '#c8b0ff', style = 'holy' }), 'stormcaller')
  unit('archangel', '대천사', '👼', 4, { 'celestial', 'healer' }, { 950, 80, 0.7, 3, 25, 90 }, '날개의 축복', '아군 전원을 최대 체력 25% 회복.', S.healAll(0.25), 'phoenix')
  unit('drake', '화염 드레이크', '🔥', 4, { 'dragon', 'gunner' }, { 1200, 95, 0.7, 3, 30, 90 }, '불의 숨결', '대상 쪽 넓은 4칸 직선에 공격력 260%.', S.line(4, 2.6, { w = 1, color = '#ff7040' }), 'phoenix')
  unit('lichpriest', '망령 대사제', '☠️', 4, { 'undead', 'arcane' }, { 900, 88, 0.7, 3, 20, 85 }, '저주', '적 셋에게 공격력 200%, 4초 동안 주는 피해 -30%.', S.curse(3, 2, 4), 'lich')
  unit('wolfking', '늑대왕', '🐺', 4, { 'beast', 'brawler' }, { 1300, 95, 0.85, 1, 35, 80 }, '포효', '주변 1.5칸 적에게 공격력 180%, 5초 동안 아군 전원 공격 속도 +35%.', S.both(S.nova(1.5, 1.8), S.buff('all', 0, 0.35, 5)), 'wolf')
  unit('nightassassin', '밤의 암살자', '🌙', 4, { 'elf', 'shadow' }, { 900, 110, 0.95, 1, 25, 70, nil, 0.25 }, '처형', '체력 비율이 가장 낮은 적에게 뛰어들어 공격력 350% (치명 가능).', S.execute(3.5), 'cutthroat')
  unit('ironguard', '산성 근위대장', '🏰', 4, { 'dwarf', 'guard' }, { 1500, 80, 0.7, 1, 60, 100, 30 }, '철벽', '주변 3칸 적이 4초 동안 나를 노리고, 그동안 방어력 +120.', S.taunt(3, 120, 4), 'shieldbearer')
  unit('dragonslayer', '용사냥꾼', '🪝', 4, { 'dragon', 'hunter' }, { 950, 100, 0.8, 4, 25, 80 }, '작살', '대상을 끌어와 공격력 300%, 1초 기절.', S.hook(3), 'sniper')
  unit('judge', '천상 심판관', '⚖️', 4, { 'celestial', 'brawler' }, { 1350, 95, 0.8, 1, 40, 90 }, '심판의 검', '주변 1.8칸 적에게 공격력 280%.', S.nova(1.8, 2.8, { style = 'holy', color = '#ffe9a8' }), 'general')
  unit('bonedragon', '본 드래곤', '🦴', 4, { 'undead', 'gunner' }, { 1150, 95, 0.7, 3, 30, 90 }, '뼈 숨결', '대상 쪽 넓은 4칸 직선에 공격력 240%.', S.line(4, 2.4, { w = 1, color = '#c8f0e0' }), 'dragonknight')
  unit('beastmaster', '야수 조련사', '🦅', 4, { 'beast', 'summoner' }, { 1000, 85, 0.8, 2, 30, 90 }, '짐승 부르기', '길든 짐승 둘을 부른다 (능력치 60%).', S.summon(M.BEASTPET, 2, 0.6), 'ranger')
  -- 5골드 (고유 특성)
  unit('ancientdragon', '고룡', '🐲', 5, { 'dragon', 'arcane', 'uq_ancient' }, { 1700, 120, 0.7, 3, 40, 100 }, '화염 폭풍', '대상 주변 2.2칸에 공격력 300%.', S.blast(2.2, 3, { color = '#ff7040', style = 'fire' }), 'phoenix')
  unit('worldqueen', '세계수의 여왕', '🌳', 5, { 'elf', 'healer', 'uq_worldtree' }, { 1300, 100, 0.7, 3, 30, 100 }, '생명의 노래', '아군 전원을 최대 체력 35% 회복하고 5초 동안 공격 속도 +25%.', S.both(S.healAll(0.35), S.buff('all', 0, 0.25, 5)), 'frostwitch')
  unit('mountainking', '산의 대왕', '⛰️', 5, { 'dwarf', 'guard', 'uq_mountain' }, { 1900, 110, 0.7, 1, 70, 100 }, '대지 강타', '주변 2칸 적에게 공격력 250%, 1.5초 기절.', S.nova(2, 2.5, { stun = 1.5, style = 'earth' }), 'golem')
  unit('lightavatar', '빛의 화신', '🌟', 5, { 'celestial', 'brawler', 'uq_descent' }, { 1800, 120, 0.8, 1, 50, 100 }, '빛의 검', '대상 쪽 5칸 직선에 공격력 300%.', S.line(5, 3, { w = 0.8, color = '#ffe9a8' }), 'general')
  unit('deathknight', '죽음의 기사', '⚔️', 5, { 'undead', 'shadow', 'uq_deathmarch' }, { 1500, 135, 0.85, 1, 40, 80, nil, 0.25 }, '영혼 베기', '적 후열로 뛰어들어 공격력 320% (치명 가능).', S.dive(3.2), 'shadowlord')
  unit('beastking', '야수왕', '🦁', 5, { 'beast', 'brawler', 'uq_wildroar' }, { 1900, 125, 0.85, 1, 45, 90 }, '왕의 돌격', '대상에게 돌진해 공격력 300%, 1.5초 기절.', S.charge(3, { stun = 1.5 }), 'bear')
  unit('chronomancer', '시간술사', '⏳', 5, { 'arcane', 'uq_timewarp' }, { 1200, 115, 0.7, 3, 30, 90 }, '시간 정지', '대상 주변 1.6칸에 공격력 250%, 2초 기절.', S.blast(1.6, 2.5, { stun = 2, color = '#b07cff', style = 'dark' }), 'taoist')
  unit('legendarcher', '전설의 궁수', '🎯', 5, { 'hunter', 'uq_bullseye' }, { 1150, 125, 0.9, 5, 25, 80 }, '천공의 화살', '대상 쪽 7칸 직선에 공격력 350% (치명 가능).', S.line(7, 3.5, { crit = true }), 'archer')
  unit('chaosblade', '혼돈의 마검사', '🌀', 5, { 'shadow', 'uq_chaos' }, { 1400, 140, 0.9, 1, 35, 70, nil, 0.25 }, '혼돈 베기', '주변 1.6칸 적에게 공격력 300% (치명 가능).', S.nova(1.6, 3, { crit = true, color = '#ff6fae' }), 'bladedancer')
  -- 테마: 북유럽 (발할라)
  unit('shieldmaiden', '방패 처녀', '🛡️', 1, { 'valhalla', 'guard' }, { 700, 44, 0.75, 1, 35, 80, 20 }, '방패벽', '자신에게 최대 체력 40%, 주변 아군에게 20% 보호막.', S.shield(0.4, 0.2, 1.5), 'shieldbearer', 'valhalla')
  unit('runepriest', '룬 사제', '🔣', 2, { 'valhalla', 'arcane' }, { 560, 52, 0.7, 3, 15, 75 }, '룬 폭발', '대상 주변 1.2칸에 공격력 220%.', S.blast(1.2, 2.2, { color = '#8fb8de', style = 'holy' }), 'necromancer', 'valhalla')
  unit('berserker', '광전사', '🪓', 3, { 'valhalla', 'brawler' }, { 1000, 80, 0.9, 1, 25, 70 }, '광폭화', '5초 동안 주는 피해 +50%, 공격 속도 +50%.', S.buff('self', 0.5, 0.5, 5), 'bear', 'valhalla')
  unit('valkyrie', '발키리', '🪽', 4, { 'valhalla', 'hunter' }, { 1000, 100, 0.85, 4, 30, 80 }, '창 투척', '대상 쪽 6칸 직선에 공격력 300%.', S.line(6, 3), 'dragonknight', 'valhalla')
  unit('frostgiant', '서리 거인 왕', '❄️', 5, { 'valhalla', 'guard', 'uq_ragnarok' }, { 2200, 120, 0.7, 1, 60, 100 }, '얼음 강타', '주변 2칸 적에게 공격력 250%, 3초 둔화.', S.nova(2, 2.5, { slow = 3, color = '#8fd8ff', style = 'ice' }), 'troll', 'valhalla')
  -- 테마: 사막 왕국 (장례)
  unit('mummy', '미라 병사', '🧟', 1, { 'tomb', 'guard' }, { 720, 42, 0.7, 1, 35, 80 }, '붕대 묶기', '대상에게 공격력 160%, 1.5초 기절.', S.hits(1, 1.6, { stun = 1.5 }), 'skeleton_w', 'tomb')
  unit('scorpionarcher', '전갈 궁수', '🦂', 2, { 'tomb', 'hunter' }, { 540, 56, 0.8, 4, 10, 75 }, '독화살', '대상에게 화살 둘, 공격력 130%씩·2초 둔화.', S.hits(2, 1.3, { slow = 2 }), 'skelarcher', 'tomb')
  unit('jackal', '자칼 수호자', '🐕', 3, { 'tomb', 'shadow' }, { 800, 85, 0.9, 1, 25, 70, nil, 0.2 }, '사냥개의 습격', '적 후열로 뛰어들어 공격력 260%.', S.dive(2.6), 'wolf', 'tomb')
  unit('sandshaman', '모래 주술사', '🌪️', 4, { 'tomb', 'arcane' }, { 900, 90, 0.7, 3, 20, 90 }, '모래폭풍', '대상 주변 2칸에 공격력 220%, 3초 둔화.', S.blast(2, 2.2, { slow = 3, color = '#d8b060' }), 'shaman', 'tomb')
  unit('pharaoh', '파라오', '👑', 5, { 'tomb', 'summoner', 'uq_sunking' }, { 1500, 110, 0.7, 3, 35, 100 }, '미라 군단', '미라 셋을 부른다 (능력치 50%).', S.summon(M.MUMMY, 3, 0.5), 'lich', 'tomb')
  -- 테마: 해적·대양 (약탈)
  unit('deckhand', '갑판원', '🔫', 1, { 'plunder', 'gunner' }, { 520, 46, 0.8, 3, 15, 70 }, '쌍권총', '대상에게 두 발, 공격력 120%씩.', S.hits(2, 1.2), 'thrower', 'plunder')
  unit('mermaid', '인어 가수', '🧜', 2, { 'plunder', 'healer' }, { 560, 44, 0.7, 3, 15, 75 }, '파도의 노래', '주변 2칸 아군을 최대 체력 20% 회복.', S.healArea(2, 0.2), 'frostwitch', 'plunder')
  unit('piratecaptain', '해적 선장', '🏴‍☠️', 3, { 'plunder', 'brawler' }, { 1050, 80, 0.8, 1, 30, 80 }, '갈고리 휘두르기', '주변 1.4칸 적에게 공격력 220%.', S.nova(1.4, 2.2), 'cutthroat', 'plunder')
  unit('cannoneer', '대포 포수', '💥', 4, { 'plunder', 'gunner' }, { 950, 100, 0.65, 4, 30, 85 }, '대포', '대상 주변 1.6칸에 공격력 300% 폭발.', S.blast(1.6, 3, { style = 'fire' }), 'bomber', 'plunder')
  unit('krakenlord', '크라켄 군주', '🐙', 5, { 'plunder', 'summoner', 'uq_kraken' }, { 1800, 115, 0.7, 2, 45, 100 }, '촉수 소환', '촉수 셋을 부른다 (능력치 50%).', S.summon(M.TENTACLE, 3, 0.5), 'spider', 'plunder')
  -- 테마: 그리스 신화 (영웅시)
  unit('gladiator', '검투사', '⚔️', 1, { 'epic', 'brawler' }, { 720, 48, 0.8, 1, 25, 70 }, '그물 던지기', '대상에게 공격력 180%, 1초 기절.', S.hits(1, 1.8, { stun = 1 }), 'swordsman', 'epic')
  unit('amazon', '아마존 궁수', '🏹', 2, { 'epic', 'hunter' }, { 560, 58, 0.85, 4, 10, 75 }, '연사', '대상에게 화살 셋, 공격력 90%씩.', S.hits(3, 0.9), 'ranger', 'epic')
  unit('medusa', '메두사', '🐍', 3, { 'epic', 'arcane' }, { 780, 75, 0.7, 3, 20, 85 }, '석화의 눈', '대상 주변 1.3칸에 공격력 180%, 2초 기절.', S.blast(1.3, 1.8, { stun = 2, color = '#7bd36b', style = 'dark' }), 'gumiho', 'epic')
  unit('minotaur', '미노타우로스', '🐂', 4, { 'epic', 'guard' }, { 1500, 90, 0.75, 1, 55, 90 }, '미궁의 돌진', '대상에게 돌진해 공격력 250%, 1.5초 기절.', S.charge(2.5, { stun = 1.5 }), 'troll', 'epic')
  unit('thunderpriest', '번개의 신관', '⚡', 5, { 'epic', 'arcane', 'uq_olympus' }, { 1400, 120, 0.7, 3, 30, 100 }, '연쇄 번개', '적 다섯을 잇는 번개, 공격력 220% (튈 때마다 15% 줄어듦).', S.chain(5, 2.2), 'stormcaller', 'epic')
  -- 기존 테마의 5골드
  unit('dragonking', '동해 용왕', '🌊', 5, { 'east', 'arcane', 'uq_pearl' }, { 1500, 115, 0.7, 3, 35, 100 }, '해일', '대상 쪽 넓은 7칸 직선에 공격력 280%.', S.line(7, 2.8, { w = 1.2, color = '#4ec0ff' }), 'taoist', 'east')
  unit('wulinlord', '무림맹주', '🥇', 5, { 'wulin', 'brawler', 'uq_peerless' }, { 1700, 125, 0.85, 1, 40, 90 }, '천하제일검', '주변 2칸 적에게 공격력 300% (치명 가능).', S.nova(2, 3, { crit = true, color = '#e8a35a' }), 'swordsaint', 'wulin')
  unit('redhare', '적토마 맹장', '🐎', 5, { 'sanguo', 'brawler', 'uq_matchless' }, { 1800, 130, 0.85, 1, 45, 90 }, '방천화극', '대상 쪽 4칸 직선에 공격력 320%.', S.line(4, 3.2, { w = 0.9, color = '#d04648' }), 'cavalry', 'sanguo')

  return list
end
