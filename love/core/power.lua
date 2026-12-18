-- 전투력: 두 편을 한 숫자씩으로 견주게 한다 (LÖVE판 확장).
-- 진짜 전투와 같은 길(run.buildBattle)로 시너지·증강체·아이템·군령·적 접두사·적 배율이 다 붙은 시작 상태를 만들고,
-- 유닛마다 √(초당 피해 × 버틸 체력)을 더한다. 란체스터 제곱 법칙에서 무리의 힘은 (Σ√(피해·체력))²에 비례하므로
-- 이 합을 견주면 어느 쪽이 이길지가 보인다. 소환·회복·광역처럼 스킬의 모양은 SKILL 한 숫자로만 친다(love/test/power.lua로 맞춤).
-- 런 상태는 깊은 복사본으로 만들어 원래 상태(난수 포함)는 건드리지 않는다.
local R = require 'core.run'
local B = require 'core.battle'
local T = require 'core.data.traits'
local max, sqrt, floor = math.max, math.sqrt, math.floor

local M = {}
M.SKILL = 3 -- 스킬 한 번 = 공격 몇 번어치
M.SCALE = 10 -- 보이는 숫자 크기

local function deep(t, seen)
  if type(t) ~= 'table' then return t end
  seen = seen or {}
  if seen[t] then return seen[t] end
  local o = {}
  seen[t] = o
  for k, v in pairs(t) do o[deep(k, seen)] = deep(v, seen) end
  return setmetatable(o, getmetatable(t))
end
M.copy = deep

-- 발동형 아이템(흡혈·폭발·스킬 반복…)은 시작 능력치에 안 보이므로, 아이템 훅마다 붙인 어림값 pw를 더한다 (core/data/items.lua).
-- pw: dps·as·atk·spell·skill(스킬 빈도)·ehp = 비율, armor = 더하기, castDmg = 스킬마다 공격 몇 번어치,
--     regen·castHeal·atkHeal = 최대 체력 비율(초마다·스킬마다·공격마다), hpDps = 최대 체력 비율의 초당 피해,
--     ls = 흡혈 더하기, drain = 흡혈 100%로 버티는 초, overcrit = 100% 넘친 치명타를 치명타 피해로 바꾸는 배율
M.FIGHT = 15 -- 회복·흡혈처럼 시간에 비례하는 효과를 체력으로 바꿀 때 쓰는 전투 길이(초). 살아 있는 시간은 그 절반으로 본다
local function hints(f)
  local x = {}
  for _, h in ipairs(f.own or {}) do
    if h.pw then for k, v in pairs(h.pw) do x[k] = (x[k] or 0) + v end end
  end
  return x
end
function M.unit(b, f)
  local x = hints(f)
  local function v(k) return x[k] or 0 end
  local crit = math.min(1, f.crit) -- 100%를 넘는 치명타는 전투에서 버려진다 (운명의 패만 피해로 바꾼다)
  local cf = 1 + crit * (f.critDmg + max(0, f.crit - 1) * v('overcrit') - 1)
  local base = f.atk * (1 + v('atk')) * b:dmgMul(f)
  local hit = base * cf
  local as = b:atkSpeed(f) * (1 + v('as'))
  local dps = hit * as * (1 + v('dps')) + f.maxHp * v('hpDps')
  local casts = 0
  if f.maxMana and f.maxMana > 0 and f.tpl.skill then
    casts = as * 10 * f.manaGain / f.maxMana * (1 + v('skill')) -- 초당 스킬
    local sh = f.skillCrit and hit or base -- 스킬은 행운의 반지가 있어야 치명타가 터진다
    dps = dps + casts * (sh * f.spell * (1 + v('spell')) * M.SKILL + hit * v('castDmg'))
  end
  local live = M.FIGHT * 0.5
  local heal = live * (f.maxHp * (v('regen') + v('castHeal') * casts + v('atkHeal') * as) + hit * as * ((f.lifesteal or 0) + v('ls'))) + hit * as * v('drain')
  local hp = (f.maxHp + (f.shield or 0)) * (1 + v('ehp')) + max(-0.5 * f.maxHp, heal)
  local ehp = hp * (100 + max(-50, (f.armor or 0) + v('armor'))) / 100 / max(0.2, 1 - (f.dodge or 0))
  return sqrt(max(0, dps * ehp))
end

function M.side(b, side)
  local p = 0
  for _, f in ipairs(b:alive(side)) do p = p + M.unit(b, f) end
  return floor(p * M.SCALE + 0.5)
end

-- 지금 상태로 싸우면: 아군, 적 전투력. 적이 없으면 nil
function M.of(s)
  if not s.wave or #s.wave.spawns == 0 then return nil end
  local ctx = T.ctx -- buildBattle이 영웅시용으로 바꾸는 전역을 되돌린다
  local b = R.buildBattle(deep(s))
  T.ctx = ctx
  return M.side(b, 0), M.side(b, 1)
end

-- ── 예상 승률: 전투력 숫자는 시너지·스킬의 발동 효과를 다 담지 못한다(봇 전투에서 아군 숫자가 적의 0.6배여도 70%를 이겼다).
-- 그래서 승패 가늠은 같은 시작 상태를 다른 난수로 SIMS번 끝까지 돌려 이긴 비율로 보인다. 진짜 전투의 난수는 쓰지 않으므로 결과를 미리 알려 주지는 않는다.
-- 한 판 약 5ms(맥북 M4)라 화면에서는 프레임마다 한 판씩 돌린다 (M.step).
M.SIMS = 12
local function runOnce(base, k)
  local c = deep(base)
  c.rng.s = (c.rng.s + k * 7919) % 2147483647
  local ctx = T.ctx
  local b = R.buildBattle(c)
  local g = 0
  while not b.done and g < 60 * 80 do b:step(B.STEP); g = g + 1 end
  T.ctx = ctx
  return b.win
end

-- door가 있으면 그 문을 골랐을 때의 전투. 적이 없으면 nil
function M.job(s, door)
  local base = deep(s)
  if door then
    R.pickPath(base, door)
    if base.round == s.round then return nil end
  end
  if not base.wave or #base.wave.spawns == 0 then return nil end
  local ctx = T.ctx
  local b = R.buildBattle(deep(base))
  T.ctx = ctx
  return { base = base, a = M.side(b, 0), e = M.side(b, 1), n = 0, w = 0 }
end
function M.step(j)
  if not j or j.n >= M.SIMS then return false end
  j.n = j.n + 1
  if runOnce(j.base, j.n) then j.w = j.w + 1 end
  return true
end
function M.winRate(j) return j and j.n >= M.SIMS and j.w / j.n or nil end

-- 화면에 쓸 상태 서명: 판·적·증강체·군령이 같으면 다시 재지 않는다
function M.sig(s)
  local t = { s.round, s.wave and s.wave.label or '', s.wave and #s.wave.spawns or 0, #s.augments, s.queue[1] or '' }
  for _, u in ipairs(R.boardOf(s)) do t[#t + 1] = u.id .. ':' .. u.tpl .. u.star .. '@' .. u.pos .. table.concat(u.items, ',') .. (u.over or 0) .. (u.inject or 0) end
  return table.concat(t, '|')
end

function M.fmt(n) -- 12345 → 12,345
  local t = tostring(n)
  while true do local k; t, k = t:gsub('^(-?%d+)(%d%d%d)', '%1,%2'); if k == 0 then return t end end
end

-- 승률 → 색 구분: 'up' 우세(70% 이상) · 'even' 접전 · 'down' 열세(40% 미만)
function M.grade(p) if not p then return nil end return p >= 0.7 and 'up' or p < 0.4 and 'down' or 'even' end
M.WORD = { up = '우세', even = '접전', down = '열세' }
-- 화면 글: 세 단계 말. 승률을 숫자로 보는 유물(perks.odds)을 끼웠으면 '승률 73%'. 다 재기 전이면 '…'
function M.say(s, p)
  if not p then return '…' end
  if s and s.perks and (s.perks.odds or 0) > 0 then return ('승률 %d%%'):format(floor(p * 100 + 0.5)) end
  return M.WORD[M.grade(p)]
end

return M
