-- 나만의 영웅: src/core/heroes.ts. 외형·특성·능력치를 정하고, 스킬과 패시브는 게임에 있는 것을 골라 조합한다.
-- 샌드박스 전용: UNIT 사전에만 등록하고 상점·보상이 쓰는 UNITS 배열에는 넣지 않는다.
-- 공유 코드(OBH1.)는 JSON이 필요해 저장(5단계)과 함께 옮긴다.
local U = require 'core.data.units'
local EN = require 'core.data.enemies'
local T = require 'core.data.traits'
local min, max, floor = math.min, math.max, math.floor

local M = {}

-- { 최소, 최대, 간격 } — 편집 화면 슬라이더와 저장분 검사가 같이 쓴다
M.LIMITS = {
  hp = { 100, 9000, 50 }, atk = { 5, 600, 5 }, as = { 0.2, 3, 0.05 }, range = { 1, 6, 1 },
  armor = { 0, 150, 5 }, crit = { 0, 1, 0.05 }, mana = { 20, 200, 10 }, size = { 0.55, 1.1, 0.05 },
}
M.STATS = { 'hp', 'atk', 'as', 'range', 'armor', 'crit', 'mana', 'size' }

local function foe(f) return 1 - f.side end
local function includes(a, x) for _, v in ipairs(a) do if v == x then return true end end return false end

-- 스킬 출처: 스킬이 있는 아군·적 유닛 전부
M.SKILL_SRC = {}
for _, list in ipairs({ U.UNITS, EN.ENEMY_LIST }) do
  for _, t in ipairs(list) do if t.skill and not t.custom then M.SKILL_SRC[#M.SKILL_SRC + 1] = t end end
end
local function skillSrc(id) for _, t in ipairs(M.SKILL_SRC) do if t.id == id then return t end end end
local DESC = { boss = '모든 적에게 최대 체력 18% + 공격력 50% 피해.' } -- 보스 설명의 격노 부분은 패시브로 따로
function M.skillDesc(t) return DESC[t.id] or t.skillDesc end

M.PASSIVE_IDS = { 'none', 'rebirth', 'undying', 'phase', 'split', 'bomb', 'thorns', 'frenzy', 'vamp', 'execute' }
M.PASSIVES = {
  none = { name = '없음', desc = '' },
  rebirth = { name = '불사조의 부활', desc = '처음 쓰러지면 체력을 모두 회복하며 되살아나 주변에 폭발.', mods = U.UNIT.phoenix.own },
  undying = { name = '불사', desc = '처음 쓰러지면 체력 50%로 되살아난다.', mods = EN.ENEMIES.wraith.own },
  phase = { name = '격노', desc = '체력 66%·33%에서 공격 속도 +35%, 악마 병사 2기를 부른다.', mods = EN.ENEMIES.boss.own },
  split = {
    name = '분열', desc = '쓰러지면 체력·공격력 50%인 분신 둘로 나뉜다 (분신은 다시 나뉘지 않음).',
    mods = function() return { {
      id = 'split',
      onDeath = function(b, f)
        if f.summoned then return end
        for _, dy in ipairs({ -0.5, 0.5 }) do
          b:summon(f.side, f.tpl, f.x, f.y + dy, { maxHp = f.maxHp * 0.5, atk = f.atk * 0.5, as = f.as, range = f.range, crit = f.crit, critDmg = f.critDmg })
        end
        b:label(f, '분열!', '#6daa2c')
      end,
    } } end,
  },
  bomb = {
    name = '최후의 폭발', desc = '쓰러지면 폭발해 주변 적에게 공격력 400% 피해.',
    mods = function() return { {
      id = 'bomb',
      onDeath = function(b, f)
        b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.8, color = '#ff7a2e', style = 'fire' })
        b:emit({ k = 'shake', v = 5 })
        for _, e in ipairs(b:inRadius(f.x, f.y, 1.8, foe(f))) do b:damage(f, e, f.atk * 4, { kind = 'proc' }) end
      end,
    } } end,
  },
  thorns = {
    name = '가시 갑옷', desc = '받은 피해 30%를 때린 적에게 돌려준다.',
    mods = function() return { { id = 'thorns', onDamaged = function(b, f, src, dealt)
      if src and src.alive and src.side ~= f.side then b:damage(f, src, dealt * 0.3, { kind = 'proc', noMult = true }) end
    end } } end,
  },
  frenzy = { name = '광폭', desc = '기본 공격마다 공격 속도 +6% (한도 없음).', mods = function() return { { id = 'frenzy', onAttack = function(_, f) f.asBonus = f.asBonus + 0.06 end } } end },
  vamp = { name = '흡혈', desc = '준 피해 30%만큼 회복.', mods = function() return { { id = 'vamp', onHit = function(b, f, _, dealt) b:heal(f, dealt * 0.3) end } } end },
  execute = {
    name = '처형', desc = '체력 15% 이하인 적을 때리면 즉시 처형.',
    mods = function() return { { id = 'execute', onHit = function(b, f, t)
      if t.alive and t.hp > 0 and t.hp < t.maxHp * 0.15 then b:label(t, '처형!', '#ff4d4d'); b:kill(t, f) end
    end } } end,
  },
}

local function base36(n)
  local d, s = '0123456789abcdefghijklmnopqrstuvwxyz', ''
  n = floor(n)
  repeat
    local k = n % 36
    s = d:sub(k + 1, k + 1) .. s
    n = floor(n / 36)
  until n == 0
  return s
end

function M.newHero()
  local r = love and love.math and love.math.random or math.random
  local now = love and love.timer and floor(love.timer.getTime() * 1000) or os.time() * 1000
  return {
    id = 'h_' .. base36(os.time() * 1000 + now % 1000) .. base36(floor(r() * 1296)), name = '새 영웅', spr = { 'Humanoid', 6, 4 }, traits = { 'shadow' },
    hp = 800, atk = 70, as = 0.8, range = 1, armor = 25, crit = 0.15, mana = 70, size = 0.72, skill = 'bladedancer', passive = 'none',
  }
end

-- 앞에서 n글자 (JS slice처럼 UTF-16 단위로 센다: 한글 1, 이모지 2)
local function sliceU16(s, n)
  local out, units = {}, 0
  for ch in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
    local w = #ch >= 4 and 2 or 1
    if units + w > n then break end
    units = units + w
    out[#out + 1] = ch
  end
  return table.concat(out)
end

-- 정수로 자르기 (JS `x | 0`: 0 쪽으로 버림, 숫자가 아니면 0)
local function int(v)
  v = tonumber(v)
  if not v or v ~= v or v == math.huge or v == -math.huge then return 0 end
  return v >= 0 and floor(v) or -floor(-v)
end

-- 저장분은 손댈 수 있으니 범위·목록을 다시 맞춘다
function M.cleanHero(h)
  if type(h) ~= 'table' or type(h.id) ~= 'string' or h.id:sub(1, 2) ~= 'h_' then return nil end
  local d = M.newHero()
  local function num(k)
    local lo, hi = M.LIMITS[k][1], M.LIMITS[k][2]
    local v = tonumber(h[k])
    if v and v == v and v ~= math.huge and v ~= -math.huge then return min(hi, max(lo, v)) end
    return d[k]
  end
  local function cell(v, hi) return min(hi, max(0, int(v))) end
  local spr = d.spr
  if type(h.spr) == 'table' and type(h.spr[1]) == 'string' then spr = { h.spr[1]:sub(1, 16), cell(h.spr[2], 7), cell(h.spr[3], 40) } end
  local traits = {}
  for _, t in ipairs(type(h.traits) == 'table' and h.traits or {}) do
    if includes(T.TRAIT_IDS, t) and not T.TRAITS[t].unique and #traits < 2 then traits[#traits + 1] = t end -- 고유 특성(확장)은 그 유닛 것
  end
  local name = sliceU16((tostring(h.name or ''):gsub('[<>&"\'`]', '')), 12)
  return {
    id = h.id, name = name ~= '' and name or d.name, spr = spr, traits = traits,
    hp = num('hp'), atk = num('atk'), as = num('as'), range = num('range'), armor = num('armor'), crit = num('crit'), mana = num('mana'), size = num('size'),
    skill = skillSrc(h.skill) and h.skill or '',
    passive = (h.passive and M.PASSIVES[h.passive]) and h.passive or 'none',
  }
end

-- 공유 코드: 'OBH1.' + base64url(필드를 | 로 이은 글). b64·unb64는 base64 바꾸기 함수(LÖVE는 love.data)
-- 불러올 때는 새 id를 주고 저장분과 같은 검사(cleanHero)를 거친다
local CODE_NUM = { 'hp', 'atk', 'as', 'range', 'armor', 'crit', 'mana', 'size' }
function M.shareCode(h, b64)
  local name = tostring(h.name):gsub('%%', '%%25'):gsub('|', '%%7C')
  local parts = { name, h.spr[1] .. ',' .. h.spr[2] .. ',' .. h.spr[3], table.concat(h.traits, ',') }
  for _, k in ipairs(CODE_NUM) do parts[#parts + 1] = tostring(h[k]) end
  parts[#parts + 1] = h.skill
  parts[#parts + 1] = h.passive
  local body = b64(table.concat(parts, '|')):gsub('%+', '-'):gsub('/', '_'):gsub('=+$', '')
  return 'OBH1.' .. body
end
function M.fromCode(code, unb64)
  code = tostring(code or ''):gsub('%s', '')
  if code:sub(1, 5) ~= 'OBH1.' then return nil end
  local body = code:sub(6):gsub('%-', '+'):gsub('_', '/')
  body = body .. string.rep('=', (4 - #body % 4) % 4)
  local ok, raw = pcall(unb64, body)
  if not ok or type(raw) ~= 'string' then return nil end
  local p = {}
  for x in (raw .. '|'):gmatch('([^|]*)|') do p[#p + 1] = x end
  if #p ~= 5 + #CODE_NUM then return nil end
  local spr, traits = {}, {}
  for x in p[2]:gmatch('[^,]+') do spr[#spr + 1] = x end
  for x in p[3]:gmatch('[^,]+') do traits[#traits + 1] = x end
  local h = { id = M.newHero().id, name = p[1]:gsub('%%7C', '|'):gsub('%%25', '%%'), spr = { spr[1], tonumber(spr[2]), tonumber(spr[3]) },
    traits = traits, skill = p[4 + #CODE_NUM], passive = p[5 + #CODE_NUM] }
  for i, k in ipairs(CODE_NUM) do h[k] = tonumber(p[3 + i]) end
  return M.cleanHero(h)
end

function M.heroTpl(h)
  local src = skillSrc(h.skill)
  local traits = {}
  for i, t in ipairs(h.traits) do traits[i] = t end
  return {
    id = h.id, name = h.name, emoji = '⭐', cost = 3, custom = true, traits = traits,
    hp = h.hp, atk = h.atk, as = h.as, range = h.range, armor = h.armor, crit = h.crit, size = h.size,
    mana = src and h.mana or 0, skillName = src and src.skillName or '', skillDesc = src and M.skillDesc(src) or '', skill = src and src.skill or nil,
    own = function()
      local p = M.PASSIVES[h.passive]
      return p and p.mods and p.mods() or {}
    end,
  }
end

-- UNIT 사전에 등록 (지운 영웅은 빠진다). 상점은 UNITS 배열을 쓰므로 원정에는 나오지 않는다.
function M.registerHeroes(list)
  for id, t in pairs(U.UNIT) do
    if t.custom then
      local keep = false
      for _, h in ipairs(list) do if h.id == id then keep = true end end
      if not keep then U.UNIT[id] = nil end
    end
  end
  for _, h in ipairs(list) do U.UNIT[h.id] = M.heroTpl(h) end
end

-- 전투력 근사: 유효 체력 × 초당 기본 공격 피해. 스킬·패시브는 빠진다.
function M.powerOf(t) return t.hp * (1 + t.armor / 100) * t.atk * t.as * (1 + (t.crit or 0.1) * 0.5) end
local function avgPower(cost)
  local s, n = 0, 0
  for _, t in ipairs(U.UNITS) do if t.cost == cost and not t.locked then s = s + M.powerOf(t); n = n + 1 end end
  return s / n
end
function M.powerGrade(t)
  local a1, a2, a3 = avgPower(1), avgPower(2), avgPower(3)
  local x = M.powerOf(t) / a3
  local grade = x < a1 / a3 * 1.2 and '1골드급' or x < a2 / a3 * 1.2 and '2골드급' or x < 1.4 and '3골드급' or x < 4 and '★2급' or x < 15 and '★3급' or x < 60 and '사기' or '보스급'
  return x, grade
end

return M
