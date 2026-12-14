-- 증강체와 공명: src/core/data/augments.ts. 증강체 = 전투 훅(mod) 또는 획득 즉시 효과(onPick).
-- 공명 = 증강체 두 개를 함께 가질 때 켜지는 숨은 효과. 각 증강체 훅이 has('res_*')로 분기한다.
-- onPick의 c: { gold(n), addUnit(tpl, star), addItem(), bestUnitTpl(), rand(), refreshShop() } (run.lua가 만든다)
local U = require 'core.data.units'
local T = require 'core.data.traits'
local min, max, floor = math.min, math.max, math.floor

local M = {}

local function foeOf(side) return 1 - side end
local function with(t, k, v)
  local o = {}
  for a, x in pairs(t) do o[a] = x end
  o[k] = v
  return o
end

local function boom(b, x, y, victims, dmg, src, color, style)
  b:emit({ k = 'ring', x = x, y = y, r = 1.7, color = color, style = style })
  b:emit({ k = 'shake', v = 3 })
  for _, e in ipairs(b:inRadius(x, y, 1.7, victims)) do b:damage(src, e, dmg, { kind = 'proc', noMult = true }) end
end

M.AUGMENTS = {
  {
    id = 'echo', name = '메아리', emoji = '🔁', rarity = 3, fit = { 'arcane' },
    desc = '모든 스킬이 잠시 뒤 한 번 더 발동한다.',
    mod = function() return {
      id = 'echo',
      onCast = function(b, f, info)
        if info.echo then return end
        b:later(0.35, function() if not f.alive then return end; b:count('echo', f); b:recast(f, with(info, 'echo', true)) end)
      end,
    } end,
  },
  {
    id = 'chain', name = '연쇄 치명', emoji = '⛓️', rarity = 2, fit = { 'shadow', 'hunter' },
    desc = '치명타가 근처 적 2명에게 60% 피해로 튕긴다 (주변에 적이 없으면 같은 대상에게). 튕긴 피해도 치명타가 될 수 있다 (3단계까지).',
    mod = function(has)
      local deep = has('res_storm')
      local maxD = deep and 5 or 3
      local ratio = deep and 0.8 or 0.6
      return {
        id = 'chain',
        onCrit = function(b, src, t, _, info)
          local d = info.depth or 0
          if d >= maxD then return end
          b:count('chain', t)
          -- 주변에 적이 없으면 같은 대상에게 두 번 꽂힌다 → 보스 단일 대상에도 통한다
          local nx = b:nearestN(t.x, t.y, t.side, 2, 2.6, t)
          if #nx == 0 and t.alive then nx[1], nx[2] = t, t end
          for _, e in ipairs(nx) do
            b:emit({ k = 'line', x1 = t.x, y1 = t.y, x2 = e.x, y2 = e.y, color = '#ffe066' })
            b:damage(src, e, (info.raw or src.atk) * ratio, { kind = 'proc', canCrit = true, noMult = true, depth = d + 1 })
          end
        end,
      }
    end,
  },
  {
    id = 'soulpact', name = '영혼 계약', emoji = '👻', rarity = 3, fit = { 'undead' },
    desc = '아군이 쓰러지면 그 자리에 능력치 60%의 원혼(망령 특성)이 나타난다.',
    mod = function(has) return {
      id = 'soulpact',
      onAllyDeath = function(b, dead)
        if dead.gen >= (has('res_march') and 3 or 1) then return end
        local s = b:summon(dead.side, U.SPIRIT, dead.x, dead.y, {
          maxHp = dead.maxHp * 0.6, atk = dead.atk * 0.6, as = dead.as, range = dead.range, crit = dead.crit, critDmg = dead.critDmg,
        })
        if not s then return end
        s.gen = dead.gen + 1
        b:count('soulpact', s)
      end,
    } end,
  },
  {
    id = 'frenzy', name = '광란', emoji = '😤', rarity = 2, fit = { 'beast', 'hunter' },
    desc = '기본 공격마다 공격 속도 +7%. 한도 없음.',
    mod = function(has) return {
      id = 'frenzy',
      onAttack = function(b, f)
        f.asBonus = f.asBonus + 0.07
        if has('res_bloodfrenzy') then f.lifesteal = f.lifesteal + 0.01 end
        b:count('frenzy')
      end,
    } end,
  },
  {
    id = 'laststand', name = '최후의 저항', emoji = '💢', rarity = 2, fit = { 'guard', 'beast' },
    desc = '유닛이 처음으로 체력 30% 아래로 떨어지면 4초간 무적이 되고 피해가 3배가 된다.',
    mod = function(has)
      local titan = has('res_titan')
      local th = titan and 0.5 or 0.3
      local dur = titan and 6 or 4
      local function fire(b, f)
        f.st.ls = 1
        f.invulnT = dur
        f.buffs[#f.buffs + 1] = { t = dur, dmg = 2 }
        b:count('laststand', f)
        b:label(f, '최후의 저항!', '#ff6b6b')
        if titan then b:later(dur, function() b:heal(f, f.maxHp * 0.5) end) end
      end
      return {
        id = 'laststand',
        onDamaged = function(b, f) if not f.st.ls and f.alive and f.hp > 0 and f.hp < f.maxHp * th then fire(b, f) end end,
        onLethal = function(b, f)
          if f.st.ls then return false end
          f.hp = 1
          fire(b, f)
          return true
        end,
      }
    end,
  },
  {
    id = 'manasurge', name = '마나 폭주', emoji = '💧', rarity = 2, fit = { 'arcane' },
    desc = '전투 시작 시 모든 아군의 마나가 가득 찬다. 스킬을 쓴 뒤 마나 30%가 남는다.',
    mod = function(has) return {
      id = 'manasurge',
      onStart = function(b, side)
        for _, f in ipairs(b:alive(side)) do
          f.mana = max(f.mana, f.maxMana)
          if has('res_infinite') then f.spell = f.spell + 0.3 end
        end
      end,
      onCast = function(b, f, info)
        if info.echo or info.ring then return end
        f.mana = max(f.mana, f.maxMana * (has('res_infinite') and 0.6 or 0.3))
        b:count('manasurge', f)
      end,
    } end,
  },
  {
    id = 'vamp', name = '피의 계약', emoji = '🩸', rarity = 1, fit = { 'beast' },
    desc = '모든 아군 흡혈 25%. 체력이 가득 차면 넘친 회복량이 보호막이 된다.',
    mod = function() return { id = 'vamp', onStart = function(b, side) for _, f in ipairs(b:alive(side)) do f.lifesteal = f.lifesteal + 0.25; f.overheal = true end end } end,
  },
  {
    id = 'giant', name = '거인화', emoji = '🗻', rarity = 1, fit = { 'guard' },
    desc = '모든 아군 최대 체력 +100%, 공격 속도 -15%.',
    mod = function() return {
      id = 'giant',
      onStart = function(b, side) for _, f in ipairs(b:alive(side)) do f.maxHp = f.maxHp * 2; f.as = f.as * 0.85; f.size = max(f.size, 0.86) end end,
    } end,
  },
  {
    id = 'executioner', name = '처형인', emoji = '🪓', rarity = 2, fit = { 'shadow', 'hunter' },
    desc = '체력이 15% 이하인 적을 때리면 즉시 처형한다. 처형하면 마나 +25.',
    mod = function(has)
      local th = has('res_execution') and 0.25 or 0.15
      return {
        id = 'executioner',
        onHit = function(b, src, t)
          if not t.alive or t.hp <= 0 or t.hp >= t.maxHp * th then return end
          t.st.executed = 1
          b:count('executioner', t)
          b:label(t, '처형!', '#ff4d4d')
          b:kill(t, src)
          src.mana = src.mana + 25
        end,
      }
    end,
  },
  {
    id = 'corpse', name = '시체 폭발', emoji = '💥', rarity = 2,
    desc = '적이 쓰러지면 폭발해 주변 적에게 그 적 최대 체력 30% 피해를 준다.',
    mod = function(has) return {
      id = 'corpse',
      onEnemyDeath = function(b, dead, killer)
        local pct = (dead.st.executed and has('res_execution')) and 0.6 or 0.3
        b:count('corpse', dead)
        boom(b, dead.x, dead.y, dead.side, dead.maxHp * pct, killer, '#ff8a3d', 'fire')
      end,
      onAllyDeath = function(b, dead)
        if not has('res_bomb') or dead.tpl.id ~= 'spirit' then return end
        b:count('res_bomb', dead)
        boom(b, dead.x, dead.y, foeOf(dead.side), dead.maxHp * 0.8, dead, '#9fffe0', 'spirit')
      end,
    } end,
  },
  {
    id = 'lonehero', name = '고독한 영웅', emoji = '🦸', rarity = 2,
    desc = '비어 있는 배치 칸 1개당 모든 아군의 피해·체력 +40%.',
    mod = function(has) return {
      id = 'lonehero',
      onStart = function(b, side)
        local units = {}
        for _, f in ipairs(b:alive(side)) do if not f.summoned then units[#units + 1] = f end end
        local empty = max(0, b.slots - #units)
        if empty == 0 then return end
        local m = 1 + empty * (has('res_legend') and 0.6 or 0.4)
        for _, f in ipairs(units) do
          f.maxHp = f.maxHp * m
          f.dmgMult = f.dmgMult * m
          f.size = min(1.05, f.size * (1 + empty * 0.06))
        end
        b:count('lonehero')
      end,
    } end,
  },
  {
    id = 'growth', name = '성장의 씨앗', emoji = '🌱', rarity = 1,
    desc = '전투에서 이길 때마다 배치된 모든 유닛의 공격력·체력이 영구히 +8%.',
  },
  {
    id = 'midas', name = '황금 손', emoji = '💰', rarity = 1,
    desc = '즉시 15골드. 매 라운드 수입 +2, 상점 새로고침 1번 무료.',
    onPick = function(c) c.gold(15) end,
  },
  {
    id = 'multishot', name = '다중 사격', emoji = '🎆', rarity = 2, fit = { 'hunter' },
    desc = '원거리 유닛의 기본 공격이 주변 적 2명을 추가로 맞힌다 (60% 피해).',
    mod = function(has)
      local shotgun = has('res_shotgun')
      return {
        id = 'multishot',
        onAttack = function(b, f, t)
          if f.range < 2 then return end
          b:count('multishot')
          for _, e in ipairs(b:nearestN(t.x, t.y, t.side, shotgun and 4 or 2, 2.5, t)) do
            b:emit({ k = 'shot', x1 = f.x, y1 = f.y, x2 = e.x, y2 = e.y, color = '#ffd166' })
            b:damage(f, e, f.atk * 0.6, { kind = 'proc', canCrit = shotgun })
          end
        end,
      }
    end,
  },
  {
    id = 'overload', name = '과부하', emoji = '💠', rarity = 2, fit = { 'arcane', 'shadow' },
    desc = '스킬에도 치명타가 터진다. 모든 아군 치명타 확률 +15%.',
    mod = function() return { id = 'overload', onStart = function(b, side) for _, f in ipairs(b:alive(side)) do f.skillCrit = true; f.crit = f.crit + 0.15 end end } end,
  },
  {
    id = 'martyr', name = '순교자의 맹세', emoji = '🕯️', rarity = 1, fit = { 'undead' },
    desc = '아군이 쓰러질 때마다 남은 아군이 최대 체력 15%를 회복하고 피해 +15% (누적).',
    mod = function() return {
      id = 'martyr',
      onAllyDeath = function(b, dead)
        b:count('martyr', dead)
        for _, f in ipairs(b:alive(dead.side)) do b:heal(f, f.maxHp * 0.15); f.dmgMult = f.dmgMult + 0.15 end
      end,
    } end,
  },
  {
    id = 'duplicate', name = '거울 복제', emoji = '👯', rarity = 2,
    desc = '보유한 가장 비싼 유닛의 ★1 복제본 2개를 즉시 얻는다 (승급에 바로 쓰인다).',
    onPick = function(c)
      local t = c.bestUnitTpl()
      if t then c.addUnit(t, 1); c.addUnit(t, 1) end
    end,
  },
  {
    id = 'armory', name = '무기고', emoji = '🧰', rarity = 1,
    desc = '무작위 아이템 3개를 즉시 얻는다.',
    onPick = function(c) c.addItem(); c.addItem(); c.addItem() end,
  },
  -- ── 해금 증강체
  {
    id = 'smite', name = '천벌', emoji = '🌩️', rarity = 2, locked = true, fit = { 'beast', 'hunter' },
    desc = '아군의 기본 공격 10번째마다 대상에게 낙뢰: 공격력 600% 피해 + 주변 300% (치명 가능).',
    mod = function(has)
      local every = has('res_thunder') and 5 or 10
      return {
        id = 'smite',
        onAttack = function(b, f, t)
          f.st.smite = (f.st.smite or 0) + 1
          if f.st.smite % every ~= 0 then return end
          b:count('smite', t)
          b:emit({ k = 'line', x1 = t.x, y1 = 0, x2 = t.x, y2 = t.y, color = '#fff59d' })
          b:emit({ k = 'ring', x = t.x, y = t.y, r = 1.2, color = '#fff59d', style = 'shock' })
          for _, e in ipairs(b:inRadius(t.x, t.y, 1.2, t.side)) do b:damage(f, e, f.atk * (e == t and 6 or 3), { kind = 'proc', canCrit = true }) end
        end,
      }
    end,
  },
  {
    id = 'timewarp', name = '시간 정지', emoji = '⏳', rarity = 3, locked = true,
    desc = '전투 시작 후 3.5초간 모든 적이 멈춘다 (보스 2초). 아군 공격 속도 +25%.',
    mod = function() return {
      id = 'timewarp',
      onStart = function(b, side)
        for _, e in ipairs(b:alive(foeOf(side))) do e.stunT = e.boss and 2 or 3.5 end
        for _, f in ipairs(b:alive(side)) do f.asBonus = f.asBonus + 0.25 end
        b:count('timewarp')
        b:banner('시간 정지!', '#9ad0ff')
      end,
    } end,
  },
  {
    id = 'splitsoul', name = '영혼 분열', emoji = '🌗', rarity = 3, locked = true,
    desc = '전투 시작 시 가장 강한 아군의 분신(능력치 70%, 스킬 포함)이 나타난다.',
    mod = function() return {
      id = 'splitsoul',
      onStart = function(b, side)
        local list = {}
        for _, f in ipairs(b:alive(side)) do if not f.summoned then list[#list + 1] = f end end
        if #list == 0 then return end
        local best = list[1]
        for i = 2, #list do local f = list[i]; if f.atk * f.maxHp > best.atk * best.maxHp then best = f end end
        local c = b:summon(side, best.tpl, best.x, best.y + 0.7, {
          maxHp = best.maxHp * 0.7, atk = best.atk * 0.7, as = best.as, range = best.range, crit = best.crit, critDmg = best.critDmg,
        })
        if not c then return end
        c.star = best.star
        c.spell = best.spell
        c.manaGain = best.manaGain
        c.asBonus = best.asBonus
        local add = {}
        for i, m in ipairs(best.own) do add[i] = m end
        for _, m in ipairs(add) do c.own[#c.own + 1] = m end
        b:count('splitsoul', c)
        b:banner(best.name .. ' 분열!', '#d1b3ff')
      end,
    } end,
  },
  -- ── 테마의 문: 고른 원정부터 그 테마 유닛이 상점·보상에 나온다
  {
    id = 'gate_east', name = '동방의 부름', emoji = '☯️', rarity = 3, fit = { 'east' },
    desc = '동방 유닛이 상점에 나오기 시작하고, 상점 첫 칸은 늘 동방 유닛이다. 동방 특성 개수 +1, 동방 유닛 체력·공격력 +50%. 지금 동방 유닛 ★2 하나가 합류하고 상점을 새로 채운다.',
    mod = function() return {
      id = 'gate_east',
      onStart = function(b, side) for _, f in ipairs(b:alive(side)) do if T.is(f, 'east') then f.maxHp = f.maxHp * 1.5; f.atk = f.atk * 1.5 end end end,
    } end,
    onPick = function(c)
      local pool = {}
      for _, u in ipairs(U.UNITS) do if u.theme == 'east' and not u.locked and u.cost <= 2 then pool[#pool + 1] = u end end
      c.addUnit(pool[floor(c.rand() * #pool) + 1].id, 2)
      c.refreshShop()
    end,
  },
}
-- ── LÖVE판에만 있는 테마의 문 (core/extra.lua): 동방의 부름과 같은 틀
if require('core.extra').on then
  local function gate(theme, name, emoji, tname)
    M.AUGMENTS[#M.AUGMENTS + 1] = {
      id = 'gate_' .. theme, name = name, emoji = emoji, rarity = 3, fit = { theme },
      desc = '원정 내내 ' .. tname .. ' 유닛이 상점에 나온다. ' .. tname .. ' 특성 +1, ' .. tname .. ' 유닛 체력·공격력 +50%. ' .. tname .. ' ★2 하나와 시작.',
      mod = function() return {
        id = 'gate_' .. theme,
        onStart = function(b, side) for _, f in ipairs(b:alive(side)) do if T.is(f, theme) then f.maxHp = f.maxHp * 1.5; f.atk = f.atk * 1.5 end end end,
      } end,
      onPick = function(c)
        local pool = {}
        for _, u in ipairs(U.UNITS) do if u.theme == theme and not u.locked and u.cost <= 2 then pool[#pool + 1] = u end end
        if #pool > 0 then c.addUnit(pool[floor(c.rand() * #pool) + 1].id, 2) end
        c.refreshShop()
      end,
    }
  end
  gate('wulin', '무림의 부름', '🥋', '무림')
  gate('sanguo', '삼국의 부름', '🚩', '군략')
  gate('valhalla', '북유럽의 부름', '🪓', '발할라')
  gate('tomb', '사막의 부름', '⚱️', '장례')
  gate('plunder', '대양의 부름', '🏴‍☠️', '약탈')
  gate('epic', '올림포스의 부름', '🏛️', '영웅시')
  -- 문은 원정 처음 테마 고르기에서만 나온다 (run.rollAugs). 상점 첫 칸은 run.THEME_SLOT 확률로 테마 유닛
  for _, a in ipairs(M.AUGMENTS) do
    local tname = a.id:sub(1, 5) == 'gate_' and ({ gate_east = '동방' })[a.id]
    if tname then a.desc = '원정 내내 ' .. tname .. ' 유닛이 상점에 나온다. ' .. tname .. ' 특성 +1, ' .. tname .. ' 유닛 체력·공격력 +50%. ' .. tname .. ' ★2 하나와 시작.' end
  end
  require('core.data.xaugs')(M, U, T) -- 새 증강체 18 (docs/EXPANSION.md)
end
-- ── 특성 문장: 해당 특성 +1, 효과 2배 (run.synergies가 처리)
for _, t in ipairs(T.TRAIT_IDS) do
  local d = T.TRAITS[t]
  if not d.unique then M.AUGMENTS[#M.AUGMENTS + 1] = {
    id = 'crest_' .. t, name = d.name .. '의 문장', emoji = d.emoji, rarity = 2, crest = t, fit = { t },
    desc = d.name .. ' 특성 개수 +1, ' .. d.name .. ' 시너지 효과 2배.',
  } end -- 5골드 고유 특성은 문장이 없다
end

M.AUG = {}
for _, a in ipairs(M.AUGMENTS) do M.AUG[a.id] = a end

M.RESONANCES = {
  { id = 'res_infinite', name = '무한 회로', emoji = '♾️', pair = { 'echo', 'manasurge' }, desc = '스킬을 쓴 뒤 마나 60%가 남고, 스킬 피해 +30%.' },
  { id = 'res_storm', name = '연쇄 폭풍', emoji = '🌪️', pair = { 'chain', 'overload' }, desc = '치명타 튕김이 5단계까지 이어지고 튕김 피해가 80%로 오른다.' },
  { id = 'res_bomb', name = '망자의 폭탄', emoji = '💣', pair = { 'soulpact', 'corpse' }, desc = '원혼이 소멸할 때 폭발해 주변 적에게 원혼 최대 체력 80% 피해.' },
  { id = 'res_bloodfrenzy', name = '피의 광란', emoji = '🧛', pair = { 'frenzy', 'vamp' }, desc = '기본 공격마다 흡혈 +1% 누적.' },
  { id = 'res_titan', name = '불굴의 거인', emoji = '🏔️', pair = { 'laststand', 'giant' }, desc = '최후의 저항이 체력 50%에서 발동, 6초 지속, 끝나면 체력 50% 회복.' },
  { id = 'res_execution', name = '공개 처형', emoji = '⚰️', pair = { 'executioner', 'corpse' }, desc = '처형 기준 25%. 처형된 적의 시체 폭발 피해 2배.' },
  { id = 'res_shotgun', name = '산탄 연쇄', emoji = '🎇', pair = { 'multishot', 'chain' }, desc = '추가 화살 4발, 추가 화살도 치명타가 터진다 (연쇄 치명과 이어짐).' },
  { id = 'res_legend', name = '전설의 영웅', emoji = '👑', pair = { 'lonehero', 'growth' }, desc = '성장 효과 2배 (+16%), 빈 칸당 보너스 +60%.' },
  { id = 'res_march', name = '끝없는 행진', emoji = '👣', pair = { 'soulpact', 'martyr' }, desc = '원혼도 쓰러지면 원혼을 남긴다 (최대 3세대).' },
  { id = 'res_thunder', name = '뇌신 강림', emoji = '⛈️', pair = { 'smite', 'frenzy' }, desc = '낙뢰가 5번째 공격마다 떨어진다.' },
}

return M
