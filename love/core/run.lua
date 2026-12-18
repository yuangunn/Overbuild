-- 한 판(런)의 진행 상태: src/core/run.ts를 그대로 옮긴 것. 같은 시드·같은 선택이면 TS판과 상태가 비트 단위로 같다 (love/test/parity.lua).
-- 상태 s는 표 하나라 저장(JSON)에 그대로 들어간다. 비어 있는 상점 칸은 false, 대기석 유닛의 pos는 nil.
-- 바깥에 내놓는 순번(상점 칸·문·선택지·가방 칸)은 1부터 센다. 칸 번호(pos·cell)는 TS와 같은 0부터.
local B = require 'core.battle'
local Rn = require 'core.rng'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local I = require 'core.data.items'
local EV = require 'core.data.events'
local T = require 'core.data.traits'
local EN = require 'core.data.enemies'
local C = require 'core.data.commanders'
local H = require 'core.data.heat'
local EVOS = require 'core.data.evolutions'
local GA = require 'core.data.gacha'
local EXTRA = require('core.extra').on -- LÖVE판 확장 (docs/EXPANSION.md). 웹판 비교 검사는 끈다
local BD = EXTRA and require 'core.data.bonds' or nil
local Hall = EXTRA and require 'core.hall' or nil
local Meta = EXTRA and require 'core.meta' or nil
local Map = EXTRA and require 'core.map' or nil
local bit = require 'bit'
local mkRng, rand, pick, pickW, shuffle = Rn.mkRng, Rn.rand, Rn.pick, Rn.pickW, Rn.shuffle
local min, max, floor, ceil = math.min, math.max, math.floor, math.ceil
local UNIT, UNITS, AUG, ITEM = U.UNIT, U.UNITS, A.AUG, I.ITEM

local M = {}
M.MAX_ROUND = 15
M.AUG_ROUNDS = { 1, 4, 7, 10, 13 }
if EXTRA then M.AUG_ROUNDS = { 4, 7, 10, 13 } end -- 확장: 1라운드 증강체 자리는 원정 처음 테마 고르기
M.BENCH = 8
M.ROWS = 4
-- 지휘 레벨 (TFT의 경험치 구매): 라운드마다 경험치 2, 4골드로 4를 더 산다. 레벨 + 2 = 배치 칸.
M.XP_STEP = { 2, 4, 4, 6, 6, 20, 32 } -- Lv1→2 … Lv7→8 에 필요한 경험치
if EXTRA then M.XP_STEP[#M.XP_STEP + 1] = 44 end -- 확장: Lv8→9
M.MAX_LV = #M.XP_STEP + 1
M.BUY_XP = 4
M.XP_PER_ROUND = 2
local MAX_ROUND, BENCH, ROWS = M.MAX_ROUND, M.BENCH, M.ROWS

-- ── 작은 도우미 (JS 배열 메서드)
local function copyMap(t) local o = {}; for k, v in pairs(t) do o[k] = v end return o end
local function includes(a, x)
  if not a then return false end
  for _, v in ipairs(a) do if v == x then return true end end
  return false
end
local function filter(a, f)
  local o = {}
  for _, v in ipairs(a) do if f(v) then o[#o + 1] = v end end
  return o
end
local function find(a, f) for _, v in ipairs(a) do if f(v) then return v end end end
local function some(a, f) for _, v in ipairs(a) do if f(v) then return true end end return false end
local function every(a, f) for _, v in ipairs(a) do if not f(v) then return false end end return true end
local function map(a, f)
  local o = {}
  for i, v in ipairs(a) do o[i] = f(v) end
  return o
end
local function copy(a)
  local o = {}
  for i, v in ipairs(a) do o[i] = v end
  return o
end
local function slice(a, n)
  local o = {}
  for i = 1, min(n, #a) do o[i] = a[i] end
  return o
end
local function indexOf(a, x) for i, v in ipairs(a) do if v == x then return i end end end
local function push(a, x) a[#a + 1] = x end
local function shift(a) return table.remove(a, 1) end
-- splice(1, 0, x): 맨 앞 다음 자리에 끼운다
local function insert2(a, x) table.insert(a, min(2, #a + 1), x) end
local function ids(a) return map(a, function(x) return x.id end) end
M.includes = includes

function M.levelOf(xp)
  local lv = 1
  for _, n in ipairs(M.XP_STEP) do
    if xp < n then return { lv = lv, cur = xp, need = n } end
    xp = xp - n
    lv = lv + 1
  end
  return { lv = lv, cur = 0, need = 0 }
end
local levelOf = M.levelOf
local function natXp(round) return M.XP_PER_ROUND * (round - 1) end

-- 갈림길 (다음 방을 고른다). 고정 라운드(1·정예·보스)는 고르지 않는다.
M.PEACE = { 'shop', 'rest', 'event' } -- 전투 없는 방

local function has(s, id) return includes(s.augments, id) end
-- 사령관 스킬·유물 효과 값 (docs/PROGRESSION.md, core/meta.lua perks). 없으면 0
local function pk(s, id) return EXTRA and s.perks and s.perks[id] or 0 end
M.pk = pk
local function W(s) return s.wrng or s.rng end
local function Ar(s) return s.arng or s.rng end
M.has = has

-- ── 시드: 32비트 수 ↔ 7글자 코드 (Crockford base32, 헷갈리는 I·L·O·U 없음)
local B32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ'
function M.randomSeed()
  local r = love and love.math and love.math.random or math.random
  return floor(r() * 4294967296)
end
function M.seedCode(n)
  local c = ''
  for _ = 1, 7 do
    local d = n % 32
    c = B32:sub(d + 1, d + 1) .. c
    n = floor(n / 32)
  end
  return c:sub(1, 4) .. '-' .. c:sub(5)
end
function M.parseSeed(code)
  local c = code:upper():gsub('[^0-9A-Z]', ''):gsub('O', '0'):gsub('[IL]', '1')
  if c == '' or #c > 7 then return nil end
  local n = 0
  for i = 1, #c do
    local v = B32:find(c:sub(i, i), 1, true)
    if not v then return nil end
    n = n * 32 + (v - 1)
  end
  return n < 4294967296 and n or nil
end

-- ── 일일 도전: 날짜로 시드·사령관·위험도 규칙 둘이 정해지고, 영구 해금 없이 시작한다
function M.dailySeed(date)
  local h = 2166136261
  for i = 1, #date do h = Rn.imul(bit.bxor(h, date:byte(i)), 16777619) end
  return h < 0 and h + 4294967296 or h
end
function M.dailyRules(date)
  local w = mkRng(bit.bxor(M.dailySeed(date), 0x51ed27))
  local cand = {}
  for _, h in ipairs(H.HEAT) do if h.id ~= 'timer' then cand[#cand + 1] = h.id end end
  local heat = {}
  for _, id in ipairs(slice(shuffle(w, cand), 2)) do heat[id] = 1 end
  return heat, pick(w, C.COMMANDERS).id
end
function M.newDaily(date)
  local heat, cmd = M.dailyRules(date)
  local s = M.newRun({ unlocked = {}, heat = heat }, M.dailySeed(date))
  s.daily = date
  s.cmdChoices = { cmd }
  return s
end
local function isCmd(s, id) return s.cmd == id end
function M.heatRank(s, id)
  local r = H.HEAT_RULE[id]
  return min(r and r.max or 0, s.heat and s.heat[id] or 0)
end
local heatRank = M.heatRank
-- 위험도 '단단한 적': 전투를 만들 때 적 전체에 곱한다
function M.heatMult(s) return 1 + 0.1 * heatRank(s, 'tough') end
function M.rerollCost(s) return heatRank(s, 'shop') ~= 0 and 2 or 1 end

local function plainSpawns(w) return filter(w.spawns, function(sp) return not sp.aff and sp.tpl ~= 'treasure' end) end
-- 위험도를 편성에 입힌다: 일반 편성 접두사 추가, 정예·보스 강화
local function decorate(s, w)
  if s.sandbox then return w end
  if heatRank(s, 'affix') ~= 0 and w.kind == 'normal' and s.round >= 6 then
    local plain = shuffle(W(s), plainSpawns(w))
    for i = 1, min(#plain, s.round >= 11 and 2 or 1) do plain[i].aff = pick(W(s), EN.AFFIXES).id end
  end
  if heatRank(s, 'boss') ~= 0 and w.kind ~= 'normal' then w.spawns[1].mult = w.spawns[1].mult * 1.4 end
  if s.curse and #w.spawns > 0 then
    for _, sp in ipairs(w.spawns) do sp.aff = s.curse end
    s.curse = nil
  end
  return w
end
local function nextWave(s) return decorate(s, EN.makeWave(s.round, W(s), s.elites)) end

-- 방 → 이번 라운드 편성
M.ELITE_ROOM = 2.4
M.ECHO_ROUND, M.ECHO_ROOM = 10, 0.5
M.ROOM_NAME = { fight = '전투', elite = '정예 조우', treasure = '보물 창고', shop = '떠돌이 상인', rest = '휴식처', event = '사건' }
local function roomWave(s, d)
  if d.kind == 'treasure' then return decorate(s, EN.treasureWave(s.round, W(s))) end
  if includes(M.PEACE, d.kind) then
    local ev = d.event and EV.EVENT[d.event]
    return { label = d.kind == 'event' and '사건 · ' .. (ev and ev.name or '?') or M.ROOM_NAME[d.kind], kind = 'normal', spawns = {} }
  end
  local w = nextWave(s)
  if d.kind == 'elite' and w.kind == 'normal' then
    -- 정예 조우: 적 전원 ×2.4, 둘에 접두사. 이기면 골드 증강체 하나를 더 고른다 (전리품은 일반 등급)
    for _, sp in ipairs(w.spawns) do sp.mult = sp.mult * M.ELITE_ROOM end
    local plain = shuffle(W(s), plainSpawns(w))
    for i = 1, min(#plain, 2) do plain[i].aff = pick(W(s), EN.AFFIXES).id end
    w.kind = 'elite'
    w.label = '정예 조우 · ' .. (w.label:match('^.* · (.-)$') or w.label)
    w.hint = '정예 조우: 이기면 증강체를 하나 더 고른다' .. (w.hint and ' · ' .. w.hint or '')
  end
  -- 심연에 물든 기록 (확장, core/hall.lua): ECHO_ROUND 정예는 늘, 정예 조우는 ECHO_ROOM 확률로 전당 기록이 대신 나온다 (원정마다 한 기록 한 번)
  if EXTRA and s.echoes and #s.echoes > 0 and w.kind == 'elite' and (s.round == M.ECHO_ROUND or (d.kind == 'elite' and rand(W(s)) < M.ECHO_ROOM)) then
    w = Hall.echoWave(shift(s.echoes), w, M.tplOf)
  end
  return w
end

function M.boardOf(s) return filter(s.units, function(u) return u.pos ~= nil end) end
function M.benchOf(s) return filter(s.units, function(u) return u.pos == nil end) end
function M.slotsOf(s) return min(12, levelOf(s.xp).lv + 2 + s.bonusSlots) end
-- 대기석 정렬 (LÖVE판): 성급 높은 순 → 비싼 순 → 같은 유닛끼리. 판 위 유닛의 순서는 그대로 둔다
function M.sortBench(s)
  local bench, at = {}, {}
  for i, u in ipairs(s.units) do if u.pos == nil then bench[#bench + 1] = u; at[#at + 1] = i end end
  table.sort(bench, function(a, b)
    if a.star ~= b.star then return a.star > b.star end
    local ca, cb = UNIT[a.tpl] and UNIT[a.tpl].cost or 0, UNIT[b.tpl] and UNIT[b.tpl].cost or 0
    if ca ~= cb then return ca > cb end
    if a.tpl ~= b.tpl then return a.tpl < b.tpl end
    return a.id < b.id
  end)
  for k, i in ipairs(at) do s.units[i] = bench[k] end
end
local boardOf, benchOf, slotsOf = M.boardOf, M.benchOf, M.slotsOf
-- 유닛·적·나만의 영웅을 한 이름으로 찾는다 (영웅은 heroes.lua가 UNIT에 등록)
function M.tplOf(id) return UNIT[id] or EN.ENEMIES[id] end
-- ★3 진화: ★3 + 짝 아이템 (그 아이템이 재료인 조합 아이템도 된다)
function M.hasItem(items, id)
  return some(items, function(i) return i == id or (ITEM[i] and ITEM[i].from and includes(ITEM[i].from, id)) end)
end
function M.evoOf(u)
  local e = EVOS[u.tpl]
  if e and u.star >= 3 and M.hasItem(u.items, e.item) then return e end
end
local evoOf = M.evoOf
-- 유닛(또는 아이템을 든 적 칸: tpl·star·items)의 전투 틀: ★3 진화면 스킬을 바꾼다
local function evoTpl(u)
  local base, e = M.tplOf(u.tpl), evoOf(u)
  if not e then return base end
  local t = {}
  for k, v in pairs(base) do t[k] = v end
  t.skillName, t.skillDesc, t.skill = e.name, e.desc, e.skill
  if e.own then
    t.own = function()
      local a = base.own and base.own() or {}
      for _, m in ipairs(e.own()) do push(a, m) end
      return a
    end
  end
  return t
end
local function evoNote(s, u, was)
  local e = evoOf(u)
  if e and not was then push(s.notes, '진화! ' .. UNIT[u.tpl].name .. ' — ' .. e.name) end
end
-- ── 오버빌드 (확장, docs/CAMPAIGN.md 4절): 상한을 넘겨 쌓을수록 강해지지만 전투 중 폭주할 수 있다.
-- 단계가 오르는 길 셋: 주입(골드를 내고 +1, 체력·공격력 +35%, 값 2·4·6·8…), ★3에 같은 유닛 ★2 흡수(최대 2, +35%씩), 아이템 4·5번째 칸.
-- 오버빌드 n인 유닛은 전투마다 n×12%(최대 90%, 리안은 절반) 확률로 2~7초 사이에 폭주해 터진다:
-- 반경 1.6칸 적에게 공격력 ×(3+n), 반경 1.2칸 아군에게 그 25%, 자신은 그 전투에서 빠진다. 한 유닛 최대 MAX단계
M.OVER = { ITEM_CAP = 5, STAR_MAX = 2, STAR_BONUS = 0.35, INJECT_BONUS = 0.35, RISK = 0.12, RISK_MAX = 0.9, MAX = 5 }
function M.itemCap(s, u) return EXTRA and M.OVER.ITEM_CAP + pk(s, 'itemCap') or 3 end
function M.overOf(u) return max(0, #u.items - 3) + (u.over or 0) + (u.inject or 0) end
function M.injectCost(u, s) return max(1, 2 * (1 + M.overOf(u)) - (s and pk(s, 'overCost') or 0)) end
-- 주입: 골드를 내고 오버빌드 +1
function M.inject(s, unitId)
  local u = M.unitById(s, unitId) -- unitById 지역 함수는 아래에 있다
  if not EXTRA or not u then return '유닛이 없습니다' end
  if M.overOf(u) >= M.OVER.MAX then return '오버빌드는 ' .. M.OVER.MAX .. '단계까지입니다' end
  local cost = M.injectCost(u, s)
  if s.gold < cost then return '골드가 ' .. cost .. ' 필요합니다' end
  s.gold = s.gold - cost
  u.inject = (u.inject or 0) + 1
  push(s.notes, ('오버빌드! %s %d단계 · 폭주 확률 %d%%'):format(UNIT[u.tpl].name, M.overOf(u), floor(M.overRisk(s, M.overOf(u)) * 100 + 0.5)))
  return nil
end
function M.overRisk(s, n)
  if n <= 0 then return 0 end
  return min(M.OVER.RISK_MAX, n * M.OVER.RISK) * (s.cmd == 'rian' and 0.5 or 1)
end
function M.sellValue(u, s)
  local v = UNIT[u.tpl].cost * 3 ^ (u.star - 1)
  if s and EXTRA and s.perks then
    v = v + pk(s, 'sell') + (UNIT[u.tpl].cost == 1 and pk(s, 'twinSell') or 0)
    if pk(s, 'growSell') > 0 and u.bonus > 0 then v = v * 2 end
  end
  return v
end
-- 테마 유닛은 그 테마의 문(프리즘 증강체)을 고른 원정에서만 나온다
-- 뽑기 원정(s.gacha)은 뽑기 캐릭터(core/data/gacha.lua)도 해금해야 나온다
-- 확장: 원정 처음 테마 고르기에서 출신 6개 가운데 4개(s.origins)를 정하고 끝까지 그 출신만 나온다.
-- 테마 유닛·출신 없는 유닛·샌드박스는 늘, s.origins가 없는 원정(확장 전 저장)은 출신 6개 모두
M.ORIGINS = { 'elf', 'beast', 'dwarf', 'celestial', 'undead', 'dragon' }
local ORIGIN = {}
for _, o in ipairs(M.ORIGINS) do ORIGIN[o] = true end
local function inOrigins(s, t)
  if not EXTRA or t.theme or s.sandbox or not s.origins then return true end
  local any = false
  for _, x in ipairs(t.traits) do if ORIGIN[x] then any = true; if includes(s.origins, x) then return true end end end
  return not any
end
-- 덱 원정의 이번 판 출신 넷: 사령관 고정 출신(commanders.lua origins) + 나머지에서 무작위.
-- 다시 뽑기는 고정이 아닌 몫만 바꾸고 지금과 같은 묶음은 피한다
function M.rollOrigins(s, cmd, prev)
  local fixed = (C.CMD[cmd] and C.CMD[cmd].origins) or {}
  local rest = filter(M.ORIGINS, function(o) return not includes(fixed, o) end)
  local function key(l) local c = copy(l); table.sort(c); return table.concat(c, ',') end
  for _ = 1, 20 do
    local out = copy(fixed)
    for _, o in ipairs(shuffle(s.rng, copy(rest))) do if #out < 4 then push(out, o) end end
    if not prev or key(out) ~= key(prev) then return out end
  end
end
-- 1라운드에 한 번: 출신 다시 뽑기 (상점도 새로)
function M.rerollOrigins(s)
  if not s.origins or (s.originRolls or 0) <= 0 or s.round ~= 1 or #s.queue > 0 then return end
  s.originRolls = s.originRolls - 1
  s.origins = M.rollOrigins(s, s.cmd, s.origins)
  M.rollShop(s)
  return true
end
function M.shopPool(s)
  if EXTRA and s.deck then return filter(UNITS, function(t) return s.deck[t.id] == true and inOrigins(s, t) end) end -- 덱 원정: 덱(+고른 테마) 가운데 이번 판 출신
  return filter(UNITS, function(t)
    return (not t.locked or includes(s.unlocked, 'u_' .. t.id)) and (not t.theme or has(s, 'gate_' .. t.theme)) and inOrigins(s, t)
      and (not s.gacha or not GA.SET[t.id] or includes(s.unlocked, 'u_' .. t.id))
  end)
end
-- 뽑기 원정에서 쓸 수 있는 그 테마 유닛 수 (문은 GA.THEME_GATE종 이상일 때만 나온다)
local function themeOwned(s, theme)
  local n = 0
  for _, t in ipairs(UNITS) do if t.theme == theme and (not GA.SET[t.id] or includes(s.unlocked, 'u_' .. t.id)) then n = n + 1 end end
  return n
end
-- 확장: 판에 켜진 숨은 인연
function M.activeBonds(s)
  if not EXTRA then return {} end
  local tpls = {}
  for _, u in ipairs(boardOf(s)) do push(tpls, u.tpl) end
  return BD.active(tpls)
end
function M.activeRes(s)
  return filter(A.RESONANCES, function(r) return every(r.pair, function(p) return has(s, p) end) end)
end
local shopPool, activeRes = M.shopPool, M.activeRes

M.cellXY = B.cellXY

-- opts(확장): { cmd = 사령관, deck = { 유닛 id… }, theme = 다 모은 테마 } — 원정 전에 고른 사령관·덱으로 시작한다.
-- 사령관 고르기와 처음 테마 고르기를 건너뛰고, 상점·전리품에는 덱(+테마)만 나온다. opts가 없으면 예전 흐름(웹판 비교·일일 도전)
function M.newRun(meta, seed, opts)
  local u = meta.unlocked
  local heat = {}
  for k, v in pairs(meta.heat or {}) do heat[k] = v end
  -- 확장: 상시 강화는 사령관 스킬 트리로 옮겼다 → 사령관을 고를 때(pickCmd) 효과 표로 더한다
  local function on(id) return not EXTRA and includes(u, id) end
  local lives = max(1, 3 + (on('life') and 1 or 0) - ((heat.lives or 0) ~= 0 and 1 or 0))
  seed = (seed or M.randomSeed()) % 4294967296
  -- 난수 흐름 셋: 상점·전리품 / 세계(편성·문·사건·사령관) / 증강체. 상점을 몇 번 돌리든 같은 시드면 같은 적·같은 문이 나온다.
  local rng, wrng, arng = mkRng(seed), mkRng(bit.bxor(seed, 0x9e3779b9)), mkRng(bit.bxor(seed, 0x85ebca6b))
  local elites = EN.pickElites(wrng)
  local s = {
    rng = rng, wrng = wrng, arng = arng, seed = seed, round = 1, lives = lives, maxLives = lives,
    gold = 6 + (on('gold') and 3 or 0), elites = elites, heat = heat,
    units = {}, nextId = 1, xp = 0, shop = {}, shopSize = (on('shop6') and 6 or 5) - ((heat.shop or 0) ~= 0 and 1 or 0),
    wave = EN.makeWave(1, wrng, elites),
    augments = {}, items = {}, queue = {}, augChoices = {}, rewardChoices = {},
    augRerolls = 1 + (on('augroll') and 1 or 0), freeRerolls = 0, bonusSlots = 0, pity = 0, after = false,
    unlocked = copy(u), gacha = meta.gacha, stats = { won = 0, elite = 0, bestHit = 0, fresh = 0 }, newRes = {}, notes = {},
  }
  if s.gacha then push(s.items, I.REMOVER) end -- 뽑기 원정은 회수기 하나로 시작
  s.cmdChoices = slice(shuffle(wrng, ids(C.COMMANDERS)), 3)
  push(s.queue, 'commander')
  local deck = EXTRA and opts and opts.deck
  if deck then
    s.deck, s.theme = {}, opts.theme
    s.easy, s.noAug, s.noShopRoom = opts.easy, opts.noAug, opts.noShopRoom -- 이야기 초반(core/story.lua): 적 강도 배율·증강체 없음·상인 방 없음
    for _, id in ipairs(deck) do s.deck[id] = true end
    if s.theme then for _, t in ipairs(UNITS) do if t.theme == s.theme then s.deck[t.id] = true end end end
    if not opts.allOrigins then s.origins, s.originRolls = M.rollOrigins(s, opts.cmd), 1 end -- 첫 상점보다 먼저
  elseif EXTRA then push(s.queue, 'theme') end -- 사령관 다음에 테마(문 + 출신 4개)를 고른다
  if EXTRA and opts and opts.echoes and #opts.echoes > 0 then s.echoes = opts.echoes end -- 전당 기록 후보 (core/hall.lua echoes)
  M.rollShop(s)
  if on('startaug') then push(s.queue, 'augment') end -- 사령관을 고른 뒤 굴린다 (예언자·공명술사)
  if EXTRA and meta.cmds then -- 사령관마다 효과 표 (일일 도전은 meta에 cmds가 없어 효과 없음)
    s.perkTable = {}
    for id in pairs(require('core.data.ranks').TITLES) do s.perkTable[id] = Meta.perks(meta, id) end
  end
  if deck then
    if s.theme then M.grantStart(s, 'gate_' .. s.theme) end -- 테마 문 효과(특성 +1·+50%·★2 하나)
    s.cmdChoices = { opts.cmd }
    M.pickCmd(s, opts.cmd)
  end
  return s
end

function M.pickCmd(s, id)
  if s.queue[1] ~= 'commander' or not includes(s.cmdChoices, id) then return end
  s.cmd = id
  s.cmdChoices = {}
  if id == 'seer' then s.augRerolls = s.augRerolls + 1 end
  if id == 'smith' then for _ = 1, 2 do push(s.items, pick(s.rng, I.ITEMS).id) end end
  if EXTRA and s.perkTable then s.perks = s.perkTable[id] or {}; s.perkTable = nil; M.applyPerks(s) end
  if id == 'lord' then s.bonusSlots = s.bonusSlots + 1; if pk(s, 'lordLife') == 0 then s.lives = s.lives - 1; s.maxLives = s.maxLives - 1 end end
  if id == 'resonator' then
    local function open(a) return not AUG[a].locked or includes(s.unlocked, 'a_' .. a) end
    s.promise = pick(W(s), filter(A.RESONANCES, function(x) return every(x.pair, open) end)).id
  end
  shift(s.queue)
  if M.isAugQ(s.queue[1]) then
    M.rollAugs(s)
    if #s.augChoices == 0 then shift(s.queue) end
  end
end

local topTraits

-- 사령관을 고를 때 시작 값에 효과를 더한다 (스킬·유물)
function M.applyPerks(s)
  local function v(id) return pk(s, id) end
  s.gold = s.gold + v('gold')
  s.lives, s.maxLives = s.lives + v('life'), s.maxLives + v('life')
  s.shopSize = s.shopSize + v('shop')
  s.augRerolls = s.augRerolls + v('augroll')
  s.bonusSlots = s.bonusSlots + v('slot')
  if v('scout') > 0 then s.freeRerolls = max(s.freeRerolls, 1) end
  for _ = 1, v('items') do push(s.items, pick(s.rng, I.ITEMS).id) end
  for _ = 1, v('remover') do push(s.items, I.REMOVER) end
  s.undying = v('undying')
  if v('early') > 0 then for _ = 1, min(2, v('early')) do push(s.queue, 'augment') end; s.early = v('early') end -- 4라운드(·7라운드) 증강체를 앞당긴다
  if v('twinStar') > 0 then
    local ones = filter(M.shopPool(s), function(t) return t.cost == 1 end)
    if #ones > 0 then M.addUnit(s, pick(s.rng, ones).id, 2) end
  end
  if #s.shop < s.shopSize then M.rollShop(s) end
end

-- 확장 대장장이: 라운드마다 한 번(스킬로 두 번) 가방의 아이템 하나를 같은 등급의 다른 아이템으로 다시 벼린다.
-- 기본 아이템 → 기본, 조합 → 조합, 찬란한 → 찬란한. 보물·도구는 안 된다
function M.forgeLeft(s) return (EXTRA and s.cmd == 'smith') and 1 + pk(s, 'reforge2') - (s.forgeUses or 0) or 0 end
function M.forgeKind(id)
  local it = ITEM[id]
  if not it or it.tool or it.tier == 'relic' then return nil end
  if it.tier == 'radiant' then return I.RADIANTS end
  return it.from and I.COMBOS or I.ITEMS
end
function M.reforge(s, i)
  local id = s.items[i]
  local list = id and M.forgeKind(id)
  if not list or M.forgeLeft(s) <= 0 or #s.queue > 0 then return nil end
  local new = pick(s.rng, filter(list, function(x) return x.id ~= id end)).id
  s.items[i] = new
  s.forgeUses = (s.forgeUses or 0) + 1
  return new
end

-- 능력형 사령관 (라운드마다 한 번, 골드를 내고 쓴다)
function M.useCmd(s)
  local c = s.cmd and C.CMD[s.cmd]
  local a = c and c.active
  if not a or #s.queue > 0 then return nil end
  local uses = 1 + pk(s, 'conscript2')
  if (s.cmdUses or (s.cmdUsed and 1 or 0)) >= uses then return '이번 라운드에 이미 썼습니다' end
  local cost = pk(s, 'conscriptFree') > 0 and 0 or a.cost
  if s.gold < cost then return '골드가 부족합니다' end
  local top = topTraits(s)[1]
  if not top then return '먼저 유닛을 모으세요' end
  s.gold = s.gold - cost
  s.cmdUses = (s.cmdUses or 0) + 1
  s.cmdUsed = s.cmdUses >= uses
  M.rollShop(s, function(t) return includes(t.traits, top) end)
  if pk(s, 'conscriptStar') > 0 and rand(s.rng) * 100 < pk(s, 'conscriptStar') then s.shopStar = 1 + floor(rand(s.rng) * #s.shop) end -- 이 칸을 사면 ★2
  return nil
end

-- 예전 저장분에 없는 값 채우기
function M.fixRun(s)
  if s.xp == nil then s.xp = natXp(s.round) end
  return s
end

-- ── 상점 (비용 1·2·3 확률, 지휘 레벨별)
M.ODDS = { { 75, 25, 0 }, { 75, 25, 0 }, { 50, 40, 10 }, { 40, 40, 20 }, { 30, 40, 30 }, { 22, 40, 38 }, { 15, 35, 50 }, { 10, 30, 60 } }

function M.buyXp(s)
  if levelOf(s.xp).lv >= M.MAX_LV then return '지휘 레벨이 최대입니다' end
  if s.gold < M.BUY_XP then return '골드가 부족합니다' end
  local before = levelOf(s.xp).lv
  s.gold = s.gold - M.BUY_XP
  s.xp = s.xp + M.BUY_XP
  local lv = levelOf(s.xp).lv
  if lv > before then push(s.notes, '지휘 레벨 ' .. lv .. ' — 배치 칸 ' .. slotsOf(s)) end
  return nil
end

local TIERS = { 1, 2, 3 }
M.OWNED_BIAS = 0.3
M.ENEMY_SCALE = 0.78 -- 확장: 0.82에서. 육각 칸 전투로 클리어율이 약 4%p 내려간 만큼 (docs/EXPANSION.md)
M.NOTHEME_SCALE = 0.8 -- 덱 원정에 테마가 없으면 적을 더 낮춘다 (봇: 처음 덱 46.5% → 64.5%, 테마가 있으면 약 80%. love/test/decks.lua)
M.THEME_SLOT = 0.5
if EXTRA then -- 확장: 1~5골드, 레벨 9까지 (docs/EXPANSION.md 2절)
  M.ODDS = { { 75, 25, 0, 0, 0 }, { 75, 25, 0, 0, 0 }, { 55, 35, 10, 0, 0 }, { 40, 40, 18, 2, 0 }, { 30, 38, 25, 7, 0 },
    { 22, 32, 32, 13, 1 }, { 15, 25, 35, 22, 3 }, { 10, 20, 30, 30, 10 }, { 5, 15, 25, 35, 20 } }
  TIERS = { 1, 2, 3, 4, 5 }
end
function M.rollShop(s, only)
  local odds = M.ODDS[levelOf(s.xp).lv]
  local pool = filter(shopPool(s), function(t) return not only or only(t) end)
  if #pool == 0 then pool = shopPool(s) end -- 조건에 맞는 유닛이 이번 막에 없으면 보통 상점
  -- 테마의 문(동방·무림·삼국): 첫 칸은 그 테마 유닛 (가격 확률은 같게). 문이 없으면 pool에 테마 유닛이 없다
  local east = filter(pool, function(t) return t.theme ~= nil end)
  s.shop = {}
  for i = 0, s.shopSize - 1 do
    local tier = pickW(s.rng, TIERS, function(t)
      if EXTRA and has(s, 'goldenegg') and t == 5 and levelOf(s.xp).lv >= 4 then return odds[t] + 5 end -- 황금 알
      return odds[t]
    end)
    local from = (i < 1 and #east > 0 and (not EXTRA or rand(s.rng) < M.THEME_SLOT)) and east or pool -- 확장: 테마 풀이 작아 ★이 쉬우니 첫 칸은 확률로
    local at = filter(from, function(x) return x.cost == tier end)
    -- 확장: 유닛이 많아 같은 유닛이 겹치기 어려우므로 칸마다 OWNED_BIAS 확률로 가진 유닛 중에서 (★ 올리기)
    if EXTRA and #at > 0 and rand(s.rng) < M.OWNED_BIAS then
      local own = filter(at, function(x) return some(s.units, function(u) return u.tpl == x.id and u.star < 3 end) end)
      if #own > 0 then at = own end
    end
    s.shop[i + 1] = pick(s.rng, #at > 0 and at or from).id
  end
end

function M.reroll(s)
  local shoe = pk(s, 'horseshoe')
  local n = (s.rerolls or 0) + 1
  if shoe > 0 and n % shoe == 0 then -- 행운의 편자: n번째마다 무료
  elseif s.freeRerolls > 0 then s.freeRerolls = s.freeRerolls - 1
  elseif s.gold >= M.rerollCost(s) then s.gold = s.gold - M.rerollCost(s)
  else return '골드가 부족합니다' end
  if shoe > 0 then s.rerolls = n end
  s.shopStar = nil
  M.rollShop(s)
  return nil
end

local function wouldMerge(s, tpl) return #filter(s.units, function(u) return u.tpl == tpl and u.star == 1 end) >= 2 end
function M.canAdd(s, tpl) return #boardOf(s) < slotsOf(s) or #benchOf(s) < BENCH or wouldMerge(s, tpl) end

function M.buy(s, i)
  local id = s.shop[i]
  if not id then return nil end
  local t = UNIT[id]
  if s.gold < t.cost then return '골드가 부족합니다' end
  if not M.canAdd(s, id) then return '자리가 없습니다 — 유닛을 상점으로 끌어 판매하세요' end
  s.gold = s.gold - t.cost
  s.shop[i] = false
  M.addUnit(s, id, (EXTRA and s.shopStar == i) and 2 or 1)
  if EXTRA and s.shopStar == i then s.shopStar = nil end
  if isCmd(s, 'twin') and (t.cost == 1 or (t.cost == 2 and rand(s.rng) < 0.5 + pk(s, 'dup2') / 100) or (t.cost == 3 and pk(s, 'dup3') > 0 and rand(s.rng) * 100 < pk(s, 'dup3'))) then
    if M.canAdd(s, id) then M.addUnit(s, id, 1)
    else push(s.notes, '자리가 없어 쌍둥이를 받지 못했습니다') end
  end
  return nil
end

function M.autoCell(s, tpl)
  local taken = {}
  for _, u in ipairs(s.units) do if u.pos ~= nil then taken[u.pos] = true end end
  local order = tpl.range >= 3 and { 0, 1, 2 } or tpl.range >= 2 and { 1, 2, 0 } or { 2, 1, 0 }
  for _, c in ipairs(order) do
    for _, r in ipairs({ 1, 2, 0, 3 }) do
      if not taken[c * ROWS + r] then return c * ROWS + r end
    end
  end
  return nil
end

-- 같은 유닛·같은 별 3개 → 한 단계 승급 (보드에 있는 쪽을 남긴다)
local function mergeAll(s)
  local again = true
  while again do
    again = false
    for _, u in ipairs(s.units) do
      if u.star < 3 then
        local same = filter(s.units, function(o) return o.tpl == u.tpl and o.star == u.star end)
        if #same >= 3 then
          B.sort(same, function(a, b) return (b.pos ~= nil and 1 or 0) - (a.pos ~= nil and 1 or 0) end)
          local keep, rest = same[1], { same[2], same[3] }
          local was = evoOf(keep) ~= nil
          keep.star = keep.star + 1
          if keep.star == 2 then s.xp = s.xp + pk(s, 'mergeXp') end
          keep.bonus = max(keep.bonus, rest[1].bonus, rest[2].bonus)
          if EXTRA then keep.inject = max(keep.inject or 0, rest[1].inject or 0, rest[2].inject or 0) end -- 주입은 가장 많이 한 것만 남는다
          for _, r in ipairs(rest) do -- 물약은 산 만큼 더한다
            if r.up then
              keep.up = keep.up or {}
              for k, v in pairs(r.up) do keep.up[k] = (keep.up[k] or 0) + v end
            end
          end
          for _, r in ipairs(rest) do
            for _, it in ipairs(r.items) do
              local items = copy(keep.items)
              push(items, it)
              local nx = I.combine(items)
              if #nx <= 3 then keep.items = nx else push(s.items, it) end
            end
            table.remove(s.units, indexOf(s.units, r))
          end
          push(s.notes, '★ ' .. UNIT[keep.tpl].name .. ' ★' .. keep.star .. ' 승급!')
          evoNote(s, keep, was)
          again = true
          break
        end
      end
    end
    -- 확장: ★3이 있으면 같은 유닛 ★2를 흡수해 오버빌드 +1 (최대 STAR_MAX). ★2의 아이템은 가방으로
    if EXTRA and not again then
      for _, u in ipairs(s.units) do
        local top = u.star == 3 and (u.over or 0) < M.OVER.STAR_MAX and find(s.units, function(o) return o ~= u and o.tpl == u.tpl and o.star == 2 end)
        if top then
          for _, it in ipairs(top.items) do push(s.items, it) end
          table.remove(s.units, indexOf(s.units, top))
          u.over = (u.over or 0) + 1
          push(s.notes, ('오버빌드! %s ★3+%d · 폭주 확률 %d%%'):format(UNIT[u.tpl].name, u.over, floor(M.overRisk(s, M.overOf(u)) * 100 + 0.5)))
          again = true
          break
        end
      end
    end
  end
end

function M.addUnit(s, tpl, star)
  local u = { id = s.nextId, tpl = tpl, star = star, items = {}, pos = nil, bonus = 0 }
  s.nextId = s.nextId + 1
  if #boardOf(s) < slotsOf(s) then u.pos = M.autoCell(s, UNIT[tpl]) end
  push(s.units, u)
  mergeAll(s)
  if #benchOf(s) > BENCH and includes(s.units, u) then
    M.sell(s, u.id)
    push(s.notes, '대기석이 가득 차 ' .. UNIT[tpl].name .. '을(를) 골드로 바꿨습니다')
  end
end

function M.sell(s, id)
  local i
  for k, u in ipairs(s.units) do if u.id == id then i = k; break end end
  if not i then return 0 end
  local u = table.remove(s.units, i)
  for _, it in ipairs(u.items) do push(s.items, it) end
  local v = M.sellValue(u, s)
  s.gold = s.gold + v
  return v
end

local function unitById(s, id) return find(s.units, function(x) return x.id == id end) end
M.unitById = unitById

-- dest: 칸 번호 또는 nil(대기석). 다른 유닛이 있으면 자리를 바꾼다.
function M.move(s, id, dest)
  local u = unitById(s, id)
  if not u or u.pos == dest then return nil end
  if dest == nil then
    if #benchOf(s) >= BENCH then return '대기석이 가득 찼습니다' end
    u.pos = nil
    return nil
  end
  local other = find(s.units, function(x) return x.pos == dest end)
  if other then other.pos = u.pos; u.pos = dest; return nil end
  if u.pos == nil and #boardOf(s) >= slotsOf(s) then return '이번 라운드는 ' .. slotsOf(s) .. '명까지 배치할 수 있습니다' end
  u.pos = dest
  return nil
end

-- idx: 가방 칸 (1부터)
function M.equip(s, idx, unitId)
  local u = unitById(s, unitId)
  if not u or idx < 1 or idx > #s.items then return nil end
  local pot = ITEM[s.items[idx]]
  if pot.bonus then -- 훈련 교본: 그 유닛 전체 능력치를 영구히
    table.remove(s.items, idx)
    u.bonus = u.bonus + pot.bonus
    push(s.notes, ('%s 영구 +%d%%'):format(UNIT[u.tpl].name, floor(pot.bonus * 100 + 0.5)))
    return nil
  end
  if pot.up then -- 물약: 그 유닛의 능력치를 영구히
    table.remove(s.items, idx)
    u.up = u.up or {}
    u.up[pot.up] = (u.up[pot.up] or 0) + pot.n
    push(s.notes, ('%s %s +%d%%'):format(UNIT[u.tpl].name, pot.stat, floor(pot.n * 100 + 0.5)))
    return nil
  end
  if s.items[idx] == I.REMOVER then -- 회수기: 그 유닛의 아이템을 모두 아이템 칸으로
    if #u.items == 0 then return '이 유닛은 아이템이 없습니다' end
    local was = evoOf(u) ~= nil
    table.remove(s.items, idx)
    for _, it in ipairs(u.items) do push(s.items, it) end
    u.items = {}
    push(s.notes, '회수! ' .. UNIT[u.tpl].name .. '의 아이템')
    evoNote(s, u, was)
    return nil
  end
  local items = copy(u.items)
  push(items, s.items[idx])
  local nx = I.combine(items)
  local cap = M.itemCap(s, u)
  if #nx > cap then return '아이템은 유닛당 ' .. cap .. '개까지' end
  if #nx > 3 and #nx > #u.items then push(s.notes, ('오버빌드! %s · 폭주 확률 %d%%'):format(UNIT[u.tpl].name, floor(M.overRisk(s, max(0, #nx - 3) + (u.over or 0) + (u.inject or 0)) * 100 + 0.5))) end
  local made = find(nx, function(i) return not includes(u.items, i) and ITEM[i].from and not ITEM[i].tier end)
  local was = evoOf(u) ~= nil
  table.remove(s.items, idx)
  u.items = nx
  if made then push(s.notes, '조합! ' .. ITEM[made].name) end
  evoNote(s, u, was)
  return nil
end

-- 가방에서 기본 아이템 둘을 바로 합친다 (i, j: 가방 칸). 합친 아이템은 가방 끝에
function M.combineBag(s, i, j)
  local a, b = s.items[i], s.items[j]
  if not a or not b or i == j then return nil end
  if not (I.isBase(a) and I.isBase(b)) then return '기본 아이템 둘만 합칠 수 있습니다' end
  local made = I.recipeOf(a, b)
  if not made then return nil end
  table.remove(s.items, max(i, j)); table.remove(s.items, min(i, j))
  push(s.items, made.id)
  push(s.notes, '조합! ' .. made.name)
  return nil
end

-- ── 시너지: { id, count, tier, x, crest }
function M.synergies(s)
  local got, cnt = {}, {}
  for _, u in ipairs(boardOf(s)) do
    local g = got[u.tpl] or {}
    got[u.tpl] = g
    local ts = UNIT[u.tpl].traits
    if includes(u.items, 'seal') then ts = copy(ts); push(ts, 'east') end
    for _, t in ipairs(ts) do
      if not g[t] then g[t] = true; cnt[t] = (cnt[t] or 0) + 1 end
    end
  end
  if EXTRA then
    for id, n in pairs(copyMap(cnt)) do
      local bonus = n > 0 and T.TRAITS[id] and T.TRAITS[id].count
      if bonus then for k, v in pairs(bonus) do cnt[k] = (cnt[k] or 0) + v end end
    end
    for _, g in ipairs({ { 'classpeak', T.CLASSES }, { 'originblood', T.ORIGINS } }) do
      if has(s, g[1]) then
        local best
        for _, k in ipairs(g[2]) do if (cnt[k] or 0) > 0 and (not best or cnt[k] > cnt[best]) then best = k end end
        if best then cnt[best] = cnt[best] + 1 end
      end
    end
  end
  local out = {}
  for _, id in ipairs(T.TRAIT_IDS) do
    local crest = has(s, 'crest_' .. id)
    local count = (cnt[id] or 0) + (crest and 1 or 0) + (has(s, 'gate_' .. id) and 1 or 0) -- 테마의 문: 그 특성 +1
    local tier = 0
    for _, n in ipairs(T.TRAITS[id].tiers) do if count >= n then tier = tier + 1 end end
    local x = (crest or (EXTRA and T.TRAITS[id].unique and has(s, 'uniquex2'))) and 2 or 1 -- 고유의 힘: 고유 특성 2배
    if count > 0 then push(out, { id = id, count = count, tier = tier, x = x, crest = crest }) end
  end
  return B.sort(out, function(a, b)
    local d = b.tier - a.tier
    if d ~= 0 then return d end
    return b.count - a.count
  end)
end

-- 보유 유닛 전체(대기석 포함)에서 많이 모은 특성 순 → 증강체·보상 제안 편향
topTraits = function(s)
  local cnt, order, seen = {}, {}, {}
  for _, u in ipairs(s.units) do
    if not seen[u.tpl] then
      seen[u.tpl] = true
      for _, t in ipairs(UNIT[u.tpl].traits) do
        if not cnt[t] then cnt[t] = 0; push(order, t) end
        cnt[t] = cnt[t] + 1
      end
    end
  end
  return B.sort(order, function(a, b) return cnt[b] - cnt[a] end)
end
M.topTraits = topTraits

-- ── 전투
-- 폭주: 오버빌드 유닛이 터진다 (위 M.OVER 설명)
function M.meltdown(b, f)
  if not f.alive or b.done then return end
  local n = f.over or 1
  b:label(f, '폭주!', '#ff4040')
  b:emit({ k = 'ring', x = f.x, y = f.y, r = 1.6, color = '#ff4040', style = 'fire' })
  b:emit({ k = 'shake', v = 6 })
  local dmg = f.atk * (3 + n) * (1 + (f.st.hotMelt or 0) / 100)
  for _, e in ipairs(b:inRadius(f.x, f.y, 1.6, 1 - f.side)) do b:damage(f, e, dmg, { kind = 'proc', noMult = true }) end
  if not f.st.safeMelt then for _, a in ipairs(b:inRadius(f.x, f.y, 1.2, f.side)) do if a ~= f then b:damage(f, a, dmg * 0.25, { kind = 'proc', noMult = true }) end end end
  f.melted = true
  b:kill(f, nil)
end

-- 스킬·유물의 전투 효과 (아군 훅 하나)
-- 확장 금화 상인: 이자 대신 전투 시작 때 가진 골드 step마다 아군 공격력·체력 +pct% (cap단계까지)
M.DRILL_LOSS = 0.05
M.HOARD = { step = 10, pct = 3, cap = 5 }
function M.hoardPct(s)
  if not (EXTRA and s.cmd == 'merchant') then return 0 end
  local step = pk(s, 'istep') > 0 and 8 or M.HOARD.step
  return min(M.HOARD.cap + pk(s, 'icap'), floor(s.gold / step)) * M.HOARD.pct
end

function M.perkMod(s, res)
  local p = s.perks or {}
  local hoard = M.hoardPct(s)
  local syn = #filter(M.synergies(s), function(sy) return sy.tier > 0 end)
  local top = topTraits(s)[1]
  local count = {}
  for _, u in ipairs(boardOf(s)) do count[u.tpl] = (count[u.tpl] or 0) + 1 end
  local bonds = #M.activeBonds(s)
  local function n(id) return p[id] or 0 end
  return { id = 'perks', onStart = function(b, side)
    for _, f in ipairs(b:alive(side)) do
      local hp, atk = n('hp') + hoard, n('atk') + hoard
      local t = f.tpl
      if (n('lone') > 0) and (p.relicN or 0) == 1 then hp, atk = hp + n('lone'), atk + n('lone') end
      if n('banner') > 0 and syn >= 4 then atk = atk + n('banner') end
      if n('res') > 0 and #res > 0 then atk = atk + n('res') end
      if n('bond') > 0 and bonds > 0 then hp = hp + n('bond') end
      if t.cost == 1 then atk, hp = atk + n('cheap'), hp + n('cheapHp') end
      if n('main') > 0 and top and includes(t.traits or {}, top) then hp = hp + n('main') end
      if n('trio') > 0 and (count[t.id] or 0) >= 3 then atk = atk + n('trio') end
      local u = f.owner and M.unitById(s, f.owner)
      local front = u and u.pos and floor(u.pos / ROWS) == 2 -- 아군 2열 = 전열 (battle.cellXY)
      if u then
        local combo = some(u.items, function(it) return ITEM[it] and ITEM[it].from ~= nil end)
        if combo then atk = atk + n('combo') end
        if #u.items >= 3 then hp = hp + n('full3') end
        if (f.over or 0) > 0 then hp = hp + n('overHp') end
      end
      if front then hp = hp + n('front') end
      f.maxHp = f.maxHp * (1 + hp / 100)
      f.atk = f.atk * (1 + atk / 100)
      f.crit = f.crit + n('crit') / 100
      f.mana = f.mana + n('mana')
      if n('guard') > 0 and front then f.takenMult = (f.takenMult or 1) * (1 - n('guard') / 100) end
      if n('safeMelt') > 0 then f.st.safeMelt = true end
      if n('hotMelt') > 0 then f.st.hotMelt = n('hotMelt') end
    end
    if n('res2') > 0 and #res >= 2 then for _, f in ipairs(b:alive(side)) do f.asBonus = f.asBonus + n('res2') / 100 end end
    if n('fast') > 0 then
      local fs = b:alive(side)
      for _, f in ipairs(fs) do f.asBonus = f.asBonus + n('fast') / 100 end
      b:later(5, function() for _, f in ipairs(fs) do f.asBonus = f.asBonus - n('fast') / 100 end end)
    end
    if n('bossHp') > 0 then for _, e in ipairs(b:alive(1 - side)) do if e.boss or (s.wave and s.wave.kind ~= 'normal') then e.maxHp = e.maxHp * (1 - n('bossHp') / 100) end end end
  end,
  onDamaged = n('ditch') > 0 and function(b, f)
    if not f.st.ditch and f.alive and f.hp > 0 and f.hp < f.maxHp * 0.5 then f.st.ditch = 1; f.atk = f.atk * (1 + n('ditch') / 100) end
  end or nil }
end

function M.buildBattle(s)
  local res = ids(activeRes(s))
  local function hasX(id) return has(s, id) or includes(res, id) end
  local mods = {}
  for _, id in ipairs(s.augments) do
    local a = AUG[id]
    local m = a and a.mod and a.mod(hasX)
    if m then push(mods, m) end
  end
  if EXTRA then T.ctx = s end -- 영웅시(연승)가 읽는다
  for _, sy in ipairs(M.synergies(s)) do if sy.tier > 0 then push(mods, T.TRAITS[sy.id].mod(sy.tier, sy.x)) end end
  for _, bd in ipairs(M.activeBonds(s)) do push(mods, bd.mod(bd.units)) end
  if EXTRA and (s.perks or s.cmd == 'merchant') then push(mods, M.perkMod(s, res)) end
  -- 샌드박스는 칸 제한 없이 놓되, 고독한 영웅의 빈 칸 계산은 그 라운드의 칸 수 기준
  local slots = s.sandbox and max(#boardOf(s), levelOf(natXp(s.round)).lv + 2) or slotsOf(s)
  -- 심연에 물든 기록: 적 편성도 특성 시너지를 받는다
  local emods = {}
  if EXTRA and s.wave.echo then
    local fake = { augments = {}, units = map(s.wave.spawns, function(sp) return { tpl = sp.tpl, pos = sp.cell, items = sp.items or {} } end) }
    for _, sy in ipairs(M.synergies(fake)) do if sy.tier > 0 then push(emods, T.TRAITS[sy.id].mod(sy.tier, sy.x)) end end
  end
  local b = B.new({ [0] = mods, [1] = emods }, floor(rand(s.rng) * 2147483648), slots)
  for _, u in ipairs(boardOf(s)) do
    local x, y = B.cellXY(u.pos, 0)
    local f = b:add(evoTpl(u), u.star, 0, x, y, 1 + u.bonus)
    f.owner = u.id
    if u.up then -- 물약으로 오른 능력치
      f.maxHp = f.maxHp * (1 + (u.up.hp or 0)); f.hp = f.maxHp
      f.atk = f.atk * (1 + (u.up.atk or 0))
      f.asBonus = f.asBonus + (u.up.as or 0)
    end
    for _, it in ipairs(u.items) do ITEM[it].apply(f) end
    local ov = EXTRA and M.overOf(u) or 0
    if ov > 0 then
      f.over = ov
      local sb = 1 + M.OVER.STAR_BONUS * (u.over or 0) + M.OVER.INJECT_BONUS * (u.inject or 0)
      f.maxHp, f.hp, f.atk = f.maxHp * sb, f.maxHp * sb, f.atk * sb
      if b:r() < M.overRisk(s, ov) then b:later(2 + b:r() * 5, function() M.meltdown(b, f) end) end -- 2~7초: 짧은 전투에서도 보이는 확률대로 터지게
    end
  end
  for _, sp in ipairs(s.wave.spawns) do
    local x, y = B.cellXY(sp.cell, 1)
    local t = M.tplOf(sp.tpl)
    if t then
      local em = sp.mult * M.heatMult(s)
      if EXTRA then em = em * M.ENEMY_SCALE * (s.easy or 1) * ((s.deck and not s.theme) and M.NOTHEME_SCALE or 1) end -- 확장: 특성이 흩어져 단계를 높이기 어려운 만큼 적을 낮춘다
      local f = b:add(sp.items and evoTpl(sp) or t, sp.star or 1, 1, x, y, em)
      if sp.aff then EN.applyAffix(f, sp.aff) end
      if sp.armor then f.armor = f.armor + sp.armor end
      for _, it in ipairs(sp.items or {}) do ITEM[it].apply(f) end -- 기록 편성의 아이템
      if s.wave.echo then f.echo = true end -- 그리기만 (심연의 보라 기운)
    end
  end
  if heatRank(s, 'timer') ~= 0 then b.limit = 35 + pk(s, 'timer') end
  if s.endless then b.limit = min(b.limit ~= 0 and b.limit or 60, 60) end -- 무한 원정은 다 쓰러뜨려야 이긴다
  b:start()
  return b
end

-- 전투 결과 집계만 (런 상태는 안 바꾼다 → 샌드박스도 쓴다)
function M.summarize(s, b)
  local g = 0
  while not b.done and g < 60 * 80 do b:step(B.STEP); g = g + 1 end
  local agg, dmg = {}, {}
  for _, f in ipairs(b.fighters) do
    if f.side == 0 then
      local key = f.owner ~= nil and 'u' .. f.owner or f.tpl.id
      local e = agg[key]
      if not e then
        e = { id = f.tpl.id, name = f.name, emoji = f.emoji, star = f.owner ~= nil and f.star or 0, v = 0, taken = 0, n = 0 }
        agg[key] = e
        push(dmg, e)
      end
      e.v = e.v + f.dealt
      e.taken = e.taken + f.taken
      e.n = e.n + 1
    end
  end
  local counts = {}
  for k, v in pairs(b.counts) do counts[k] = v end
  return {
    win = b.win, label = s.wave.label, kind = s.wave.kind, time = b.t, dmg = B.sort(dmg, function(a, c) return c.v - a.v end),
    counts = counts, maxHit = b.maxHit, growth = 0, loot = floor((b.counts.treasure or 0) * (4 + s.round) * (1 + pk(s, 'treasure') / 100)),
  }
end

local queueAug, giveBonus, rollRewards, forge, queuePath, advance, finishPick
function M.isAugRound(r) return includes(M.AUG_ROUNDS, r) or (r > MAX_ROUND and (r - MAX_ROUND) % 3 == 1) end

function M.endBattle(s, b)
  local sum = M.summarize(s, b)
  local win, kind = sum.win, sum.kind
  s.gold = s.gold + sum.loot
  s.stats.bestHit = max(s.stats.bestHit, b.maxHit)
  if win then
    s.stats.won = s.stats.won + 1
    if kind ~= 'normal' then s.stats.elite = s.stats.elite + 1 end
    if has(s, 'growth') then sum.growth = some(activeRes(s), function(r) return r.id == 'res_legend' end) and 0.16 or 0.08 end
    if isCmd(s, 'drill') then sum.growth = sum.growth + (EXTRA and pk(s, 'winGrow') / 100 or 0.02 + pk(s, 'grow') / 100) end
    if sum.growth ~= 0 then for _, u in ipairs(boardOf(s)) do u.bonus = u.bonus + sum.growth end end
    local crowns = #filter(boardOf(s), function(u) return includes(u.items, 'crown') end)
    if crowns > 0 then s.gold = s.gold + 3 * crowns; push(s.notes, '황금 왕관: 골드 +' .. 3 * crowns) end
    if pk(s, 'win') > 0 then s.gold = s.gold + pk(s, 'win') end
    if kind ~= 'normal' then
      if pk(s, 'eliteGrow') > 0 then for _, u in ipairs(boardOf(s)) do u.bonus = u.bonus + pk(s, 'eliteGrow') / 100 end end
      if pk(s, 'smithElite') > 0 then push(s.items, pick(s.rng, I.ITEMS).id) end
      if pk(s, 'bandage') > 0 and s.lives < s.maxLives and rand(s.rng) * 100 < pk(s, 'bandage') then s.lives = s.lives + 1; push(s.notes, '붕대 묶음: 생명 +1') end
    end
  else
    if (s.undying or 0) > 0 then s.undying = s.undying - 1; s.gold = s.gold + pk(s, 'oathGold'); push(s.notes, '생명을 잃지 않았다')
    else s.lives = s.lives - 1 end
    if pk(s, 'loseGrow') > 0 then for _, u in ipairs(boardOf(s)) do u.bonus = u.bonus + pk(s, 'loseGrow') / 100 end end
    if EXTRA and isCmd(s, 'drill') then -- 확장 교관: 질 때마다 배치 유닛이 영구히 강해진다 (생명과 맞바꾸는 역전 수단)
      sum.growth = M.DRILL_LOSS + pk(s, 'grow') / 100
      for _, u in ipairs(boardOf(s)) do u.bonus = u.bonus + sum.growth end
    end
    s.pity = s.pity + 1
  end
  s.last = sum
  if EXTRA and win and s.wave.echo then -- 기록을 되찾았다: 원정이 끝날 때 전당에 표시하고 별조각 (core/hall.lua settle)
    s.restored = s.restored or {}
    push(s.restored, s.wave.echo)
    push(s.notes, '기록을 되찾았다: ' .. (s.wave.label:match('^.- · (.*)$') or ''))
  end
  if EXTRA then
    s.winStreak = win and (s.winStreak or 0) + 1 or 0
    if win then
      local gain = 0
      for _, sy in ipairs(M.synergies(s)) do if sy.id == 'plunder' and sy.tier > 0 then gain = gain + (sy.tier >= 2 and 3 or 1) * sy.x end end
      for _, bd in ipairs(M.activeBonds(s)) do if bd.id == 'b_sea' then gain = gain * 2 end end
      if has(s, 'dragonhoard') then
        local n = 0
        for _, u in ipairs(boardOf(s)) do if includes(UNIT[u.tpl].traits, 'dragon') then n = n + 1 end end
        gain = gain + min(3, n)
      end
      if gain > 0 then s.gold = s.gold + gain; push(s.notes, '약탈·보물: 골드 +' .. gain) end
    end
  end
  if win and s.round == MAX_ROUND and not s.endless then s.over = 'win'
  elseif s.lives <= 0 then s.over = 'lose' end
  if s.over then return sum end
  s.after = true
  local room = s.room
  if (s.early or 0) > 0 and EXTRA and (s.round == M.AUG_ROUNDS[1] or (s.early >= 2 and s.round == M.AUG_ROUNDS[2])) then -- 앞당겨 받은 증강체 자리
  elseif not s.noAug and (M.isAugRound(s.round) or (not win and kind == 'boss')) then queueAug(s) end
  if win and room and room.kind == 'elite' then queueAug(s, 'goldaug') end -- 정예 조우 보상
  if win and room and room.bonus then giveBonus(s, room.bonus) end
  if win then push(s.queue, 'reward'); rollRewards(s, kind ~= 'normal' and not (room and room.kind == 'elite')) end
  if win and room and room.kind == 'treasure' and not sum.counts.escaped then forge(s, 'relic') end -- 숨은 조건: 보물 고블린을 하나도 놓치지 않으면
  if win and s.endless and kind == 'boss' then forge(s, 'radiant') end
  queuePath(s)
  if #s.queue == 0 then advance(s) end
  return sum
end

function M.bonusText(b)
  return b.k == 'gold' and '골드 +' .. b.n or b.k == 'item' and '아이템 +1' or b.k == 'xp' and '경험치 +' .. b.n or '무료 새로고침 +' .. b.n
end
giveBonus = function(s, b)
  if b.k == 'gold' then s.gold = s.gold + b.n
  elseif b.k == 'item' then push(s.items, pick(s.rng, I.ITEMS).id)
  elseif b.k == 'xp' then s.xp = s.xp + b.n
  else s.freeRerolls = s.freeRerolls + b.n end
  push(s.notes, '갈림길 보너스: ' .. M.bonusText(b))
end

-- ── 갈림길
local DEF_ELITES = { [5] = 'troll', [10] = 'scorpion', [15] = 'boss' }
local function eliteAt(s, r) return (s.elites or DEF_ELITES)[r] end
local function nextRound(s) return (s.last and s.last.win == false and s.round == MAX_ROUND) and s.round or s.round + 1 end
function M.isFixed(s, r) return r <= 1 or r == MAX_ROUND or eliteAt(s, r) ~= nil end

-- 확장 사건 고르기: 조건(cond)이 맞고 이번 원정에서 아직 고르지 않은 것 중에서. 다 봤으면 본 것도 다시.
-- 나올 때가 된 연쇄 후속(follow)이 있으면 사건 문 가중치 1.6 → 4, 그 문은 후속 중에서 (가중치로 섞으면 후속이 4판 중 1판쯤만 나왔다)
local function followReady(s, r)
  return EXTRA and some(EV.EVENTS, function(e) return e.follow and e.cond(s, r) end)
end
local function pickEvent(s, r)
  local seen = s.evSeen or {}
  local function ok(e) return not e.cond or e.cond(s, r) end
  local cand = filter(EV.EVENTS, function(e) return ok(e) and not includes(seen, e.id) end)
  if #cand == 0 then cand = filter(EV.EVENTS, ok) end
  local follow = filter(cand, function(e) return e.follow end)
  return pick(W(s), #follow > 0 and follow or cand).id
end

local function doorWeights(s, r, ev)
  local w = { { 'fight', 3 }, { 'treasure', 1 }, { 'event', ev } }
  if r >= 3 then push(w, { 'elite', 1 }); if not s.noShopRoom then push(w, { 'shop', 1 }) end end
  if r >= 4 then push(w, { 'rest', s.lives < s.maxLives and 1.6 or 0.8 }) end
  return w
end
local function doorBonus(s, r) return pick(W(s), { { k = 'gold', n = 3 + ceil(r * 0.5) }, { k = 'item' }, { k = 'xp', n = 4 }, { k = 'reroll', n = 3 } }) end

-- 확장: 지역 지도 (core/map.lua). 그 지역 지도를 처음 쓸 때 만들고, 지금 지점에서 이어진 지점을 문으로 내놓는다
local function mapPaths(s, r)
  local z = Map.zoneOf(r)
  local c = z and Map.colOf(z, r)
  if not c then return false end
  s.map = s.map or {}
  if not s.map[z] then
    local ex = (s.perks and (s.perks.eventx2 or 0) > 0) and 2 or 1
    local function w(rr) -- 지도는 갈림길마다 고를 지점이 평균 2개라(문은 3개) 휴식처가 덜 보인다 → 휴식 가중치 ×REST
      local t = doorWeights(s, rr, 1.6 * ex)
      for _, x in ipairs(t) do if x[1] == 'rest' then x[2] = x[2] * Map.REST end end
      return t
    end
    s.map[z] = Map.make(s, z, W(s), w, function(rr) return doorBonus(s, rr) end)
    s.map.cut = z -- 화면: 지역 이동 장면 (ui/map.lua)
  end
  local zm = s.map[z]
  local idx = Map.reach(zm, c)
  -- 나올 때가 된 연쇄 후속이 있는데 고를 수 있는 사건 지점이 없으면, 하나를 사건으로 바꾼다 (싸울 곳이 둘 이상이면 전투에서, 아니면 상인·휴식에서)
  if followReady(s, r) and not some(idx, function(i) return zm.cols[c][i].k == 'event' end) then
    local nc = #filter(idx, function(i) local k = zm.cols[c][i].k; return k == 'fight' or k == 'elite' or k == 'treasure' end)
    local to
    for _, i in ipairs(idx) do
      local k = zm.cols[c][i].k
      if (nc > 1 and k == 'fight') or k == 'shop' or k == 'rest' then to = i end
    end
    to = to or idx[#idx]
    zm.cols[c][to].k, zm.cols[c][to].bonus = 'event', nil
  end
  s.paths = {}
  for _, i in ipairs(idx) do
    local nd = zm.cols[c][i]
    if nd.k == 'event' and not nd.event then nd.event = pickEvent(s, r) end
    push(s.paths, { kind = nd.k, bonus = nd.bonus, event = nd.event, mz = z, mc = c, mi = i })
  end
  push(s.queue, 'path')
  return true
end

queuePath = function(s)
  s.room = nil
  local r = nextRound(s)
  if s.sandbox or M.isFixed(s, r) then return end
  if EXTRA and mapPaths(s, r) then return end
  local w = doorWeights(s, r, followReady(s, r) and 4 or 1.6)
  local kinds = {}
  while #kinds < 3 do
    local cand = filter(w, function(x) return not includes(kinds, x[1]) end)
    push(kinds, pickW(W(s), cand, function(x) return x[2] end)[1])
  end
  if not some(kinds, function(k) return k == 'fight' or k == 'elite' or k == 'treasure' end) then kinds[3] = 'fight' end -- 싸울 문은 늘 하나 이상
  s.paths = {}
  for i, k in ipairs(kinds) do
    if k == 'fight' then
      s.paths[i] = { kind = k, bonus = doorBonus(s, r) }
    elseif k == 'event' then
      s.paths[i] = { kind = k, event = EXTRA and pickEvent(s, r) or pick(W(s), EV.EVENTS).id }
    else
      s.paths[i] = { kind = k }
    end
  end
  push(s.queue, 'path')
end

function M.pickPath(s, i)
  local d = s.paths and s.paths[i]
  if s.queue[1] ~= 'path' or not d then return end
  s.room = d
  s.paths = {}
  if d.mz and s.map and s.map[d.mz] then -- 지도: 지금 지점을 옮기고 지나온 지점에 표시
    local zm = s.map[d.mz]
    zm.at = { c = d.mc, i = d.mi }
    if zm.cols[d.mc][d.mi] then zm.cols[d.mc][d.mi].v = true end
  end
  finishPick(s)
end

-- 전투 없는 방에서 '다음으로'
function M.leaveRoom(s)
  if #s.queue > 0 or #s.wave.spawns > 0 or s.over or s.sandbox then return end
  s.after = true
  s.last = nil
  queuePath(s)
  if #s.queue == 0 then advance(s) end
end

-- ── 떠돌이 상인: 기본 아이템 둘, 조합 아이템 하나, 증강체 하나
local function rollOffers(s)
  local aug = filter(A.AUGMENTS, function(a)
    return a.rarity < 3 and not has(s, a.id) and not a.crest and (not a.locked or includes(s.unlocked, 'a_' .. a.id))
  end)
  local its = shuffle(W(s), copy(I.ITEMS))
  local function pr(n) return max(1, n - floor(n * pk(s, 'discount') / 100)) end
  s.offers = { { kind = 'item', id = its[1].id, price = pr(4) }, { kind = 'item', id = its[2].id, price = pr(4) } }
  push(s.offers, { kind = 'item', id = pick(W(s), I.COMBOS).id, price = pr(10) })
  if #aug > 0 then push(s.offers, { kind = 'aug', id = pick(W(s), aug).id, price = pr(12) }) end
  if s.gacha then -- 뽑기 원정: 도구 선반 (물약 둘 + 회수기)
    local ps = shuffle(W(s), copy(I.POTIONS))
    push(s.offers, { kind = 'tool', id = ps[1].id, price = 3 })
    push(s.offers, { kind = 'tool', id = ps[2].id, price = 3 })
    push(s.offers, { kind = 'tool', id = I.REMOVER, price = 3 })
  end
end

local ctx

function M.buyOffer(s, i)
  local o = s.offers and s.offers[i]
  if not o or o.sold or s.queue[1] ~= 'room' then return nil end
  if s.gold < o.price then return '골드가 부족합니다' end
  s.gold = s.gold - o.price
  o.sold = true
  if o.kind == 'item' or o.kind == 'tool' then push(s.items, o.id)
  else
    local before = ids(activeRes(s))
    push(s.augments, o.id)
    if AUG[o.id].onPick then AUG[o.id].onPick(ctx(s)) end
    for _, r in ipairs(ids(activeRes(s))) do if not includes(before, r) then push(s.newRes, r) end end
  end
  return nil
end

-- ── 휴식처: 셋 중 하나
M.REST = {
  { id = 'life', name = '쉬어 간다', desc = '생명 +1' },
  { id = 'train', name = '단련한다', desc = '배치된 유닛 전원 체력·공격력 영구 +15%' },
  { id = 'study', name = '전략을 짠다', desc = '지휘 경험치 +8' },
}

function M.rest(s, id)
  if s.queue[1] ~= 'room' or not s.room or s.room.kind ~= 'rest' then return nil end
  if id == 'life' then
    if s.lives >= s.maxLives then return '생명이 가득합니다' end
    s.lives = s.lives + 1
  elseif id == 'train' then for _, u in ipairs(boardOf(s)) do u.bonus = u.bonus + 0.15 + pk(s, 'train') / 100 end
  else s.xp = s.xp + 8 end
  shift(s.queue)
  return nil
end

-- ── 사건
local function evCtx(s)
  return {
    s = s,
    addUnit = function(t, star) M.addUnit(s, t, star) end,
    addItem = function(id)
      local it
      if id == 'combo' then it = pick(s.rng, I.COMBOS)
      elseif id then it = ITEM[id]
      else it = pick(s.rng, I.ITEMS) end
      push(s.items, it.id)
      return it.name
    end,
    augment = function(rarity)
      s.augOnly = rarity
      M.rollAugs(s)
      if #s.augChoices > 0 then insert2(s.queue, 'augment') else s.augOnly = nil end
    end,
    forge = function(kind) if forge(s, kind) then insert2(s.queue, 'reward') end end,
    grantAug = function(id)
      push(s.augments, id)
      if AUG[id].onPick then AUG[id].onPick(ctx(s)) end
    end,
    pool = function() return shopPool(s) end,
    topTpl = function(cost)
      local top = topTraits(s)
      local pool = filter(shopPool(s), function(t) return not cost or t.cost == cost end)
      local hit = find(pool, function(t) return includes(t.traits, top[1]) end)
      return (hit or pick(s.rng, pool)).id
    end,
    best = function()
      local a = boardOf(s)
      return B.sort(a, function(x, y) return UNIT[y.tpl].cost * 3 ^ y.star - UNIT[x.tpl].cost * 3 ^ x.star end)[1]
    end,
    rand = function() return rand(s.rng) end,
  }
end

local function eventChoice(s, i)
  local ev = EV.EVENT[s.room and s.room.event or '']
  return ev and ev.choices[i]
end
function M.eventCan(s, i)
  local c = eventChoice(s, i)
  if c and c.can then return c.can(evCtx(s)) end
  return nil
end

function M.eventPick(s, i)
  local c = eventChoice(s, i)
  if s.queue[1] ~= 'room' or not c then return nil end
  local no = M.eventCan(s, i)
  if no then return no end
  local id = s.room.event
  if EXTRA then s.evSeen = s.evSeen or {}; push(s.evSeen, id) end
  local cx = evCtx(s)
  local msg = c.apply(cx)
  push(s.notes, msg)
  shift(s.queue)
  return nil, { id = id, label = c.label, out = cx.out, msg = msg } -- 화면이 결과 컷씬을 고른다 (core/data/evscenes.lua)
end

function M.leaveShop(s) if s.queue[1] == 'room' and s.room and s.room.kind == 'shop' then shift(s.queue) end end

-- 고를 증강체가 남아 있을 때만 (무한 원정에서 다 모으면 건너뜀)
function M.isAugQ(q) return q == 'augment' or q == 'goldaug' or q == 'theme' end
local isAugQ = M.isAugQ
queueAug = function(s, kind)
  push(s.queue, kind or 'augment')
  if #s.queue > 1 then return end -- 앞 선택을 마치면 finishPick이 굴린다
  M.rollAugs(s)
  if #s.augChoices == 0 then table.remove(s.queue) end
end

-- 15R 클리어 뒤 계속 (엔드리스): 보스 전리품을 받고 16R로
function M.goEndless(s)
  if s.over ~= 'win' or s.endless or s.sandbox then return end
  s.endless = { won = s.stats.won, elite = s.stats.elite, fresh = s.stats.fresh }
  local e = {}
  for k, v in pairs(s.elites or {}) do e[k] = v end
  for k, v in pairs(EN.endlessElites(W(s))) do e[k] = v end
  s.elites = e
  s.over = nil
  s.after = true
  push(s.queue, 'reward')
  if not forge(s, 'radiant') then rollRewards(s, true) end
end

function M.income(s, won)
  return 5 + floor(s.round / 3) + (won and 1 or 2) + (has(s, 'midas') and 2 or 0) + ((EXTRA and has(s, 'goldmine')) and 2 or 0) + pk(s, 'income') - heatRank(s, 'income')
end

advance = function(s)
  s.after = false
  local won = true
  if s.last then won = s.last.win end
  if won or s.round ~= MAX_ROUND then s.round = s.round + 1 end -- 15R 보스에게 지면 재도전
  s.xp = s.xp + M.XP_PER_ROUND
  local interest = (not EXTRA and isCmd(s, 'merchant')) and min(3 + pk(s, 'icap'), floor(s.gold / (pk(s, 'istep') > 0 and 8 or 10))) or 0 -- TFT 이자처럼 수입 전 골드 기준
  s.gold = s.gold + (M.income(s, won) + interest)
  if interest ~= 0 then push(s.notes, '금화 상인: 이자 +' .. interest .. ' 골드') end
  if not EXTRA and isCmd(s, 'smith') and s.round % 4 == 0 then
    local it = pick(s.rng, I.ITEMS)
    push(s.items, it.id)
    push(s.notes, '대장장이: ' .. it.name)
  end
  s.cmdUsed, s.cmdUses, s.forgeUses = false, nil, nil
  s.freeRerolls = max(s.freeRerolls, has(s, 'midas') and 1 or 0, (EXTRA and has(s, 'freeroll')) and 2 or 0, pk(s, 'scout') > 0 and 1 or 0, (pk(s, 'reroll2') > 0 and s.round % 2 == 0) and 1 or 0) -- 갈림길 보너스로 받은 무료 새로고침은 남긴다
  local room = s.room or { kind = 'fight' }
  s.wave = roomWave(s, room)
  if includes(M.PEACE, room.kind) then
    push(s.queue, 'room')
    if room.kind == 'shop' then rollOffers(s) end
  end
  M.rollShop(s)
end

finishPick = function(s)
  shift(s.queue)
  -- 증강체가 연달아 있으면 (증강체 라운드 + 정예 조우) 차례가 왔을 때 굴린다
  while isAugQ(s.queue[1]) and #s.augChoices == 0 do
    M.rollAugs(s)
    if #s.augChoices > 0 then break end
    shift(s.queue)
  end
  if #s.queue == 0 and s.after then advance(s) end
end

-- ── 증강체
local function formsRes(s, id)
  return some(A.RESONANCES, function(r)
    return includes(r.pair, id) and some(r.pair, function(p) return p ~= id and has(s, p) end)
  end)
end

function M.rollAugs(s)
  local theme = s.queue[1] == 'theme'
  local top = topTraits(s)
  local top2 = slice(top, 2)
  local all = filter(A.AUGMENTS, function(a)
    local gate = a.id:sub(1, 5) == 'gate_'
    return not has(s, a.id) and (not a.locked or includes(s.unlocked, 'a_' .. a.id)) and (not a.crest or includes(top, a.crest))
      and not (s.gacha and gate and themeOwned(s, a.fit[1]) < GA.THEME_GATE)
      and not (EXTRA and gate ~= theme) -- 확장: 문은 원정 처음 테마 고르기에만 나온다
  end)
  local firstAug = EXTRA and not theme and not some(s.augments, function(id) return id:sub(1, 5) ~= 'gate_' end)
  local only = s.queue[1] == 'goldaug' and 2 or s.augOnly or ((firstAug and pk(s, 'augGold1') > 0) and 2 or nil)
  local pool = all
  if only and some(all, function(a) return a.rarity == only end) then pool = filter(all, function(a) return a.rarity == only end) end
  local late = s.round >= 7
  local function w(a)
    local base = a.rarity == 1 and (late and 3 or 5) or a.rarity == 2 and 4 or (late and 2.2 or 1.2)
    if a.rarity == 3 then base = base * (1 + pk(s, 'prism') / 100) end
    return (s.pity > 0 and a.rarity == 1) and base * 0.1 or base -- 역전의 기회: 실버 거의 안 나옴
  end
  local out = {}
  local n = (isCmd(s, 'seer') and 4 or 3) - heatRank(s, 'drought')
  if firstAug and pk(s, 'aug1') > 0 then n = n + 1 end
  if s.queue[1] == 'goldaug' and pk(s, 'elite5') > 0 then n = max(n, 5) end
  local pr = s.promise and find(A.RESONANCES, function(r) return r.id == s.promise end)
  local pair = pr and pr.pair
  local promised = pair and find(pool, function(a) return includes(pair, a.id) end)
  if promised then push(out, promised) end
  -- 한 칸은 지금 빌드에 맞는 것 (공명 상대 / 주력 특성) → 운보다 계획
  local fits = filter(pool, function(a)
    return not includes(out, a) and (formsRes(s, a.id) or (a.fit ~= nil and some(a.fit, function(t) return includes(top2, t) end)))
  end)
  if #fits > 0 then push(out, pickW(Ar(s), fits, w)) end
  while #out < n do
    local rest = filter(pool, function(a) return not includes(out, a) end)
    if #rest == 0 then break end
    push(out, pickW(Ar(s), rest, w))
  end
  s.augChoices = shuffle(Ar(s), ids(out))
  if theme then -- 카드마다 출신 4개. 고를 문이 없으면(뽑기 원정 처음) 출신만 정하고 넘어간다
    s.themeOrigins = {}
    for _, id in ipairs(s.augChoices) do s.themeOrigins[id] = slice(shuffle(Ar(s), copy(M.ORIGINS)), 4) end
    if #out == 0 then s.origins = slice(shuffle(Ar(s), copy(M.ORIGINS)), 4) end
  end
end

function M.rerollAugs(s)
  if s.augRerolls <= 0 or not isAugQ(s.queue[1]) then return end
  s.augRerolls = s.augRerolls - 1
  M.rollAugs(s)
end

ctx = function(s)
  return {
    gold = function(n) s.gold = s.gold + n end,
    addUnit = function(t, star) M.addUnit(s, t, star) end,
    addItem = function() push(s.items, pick(s.rng, I.ITEMS).id) end,
    bestUnitTpl = function()
      local a = B.sort(copy(s.units), function(x, y)
        local d = UNIT[y.tpl].cost - UNIT[x.tpl].cost
        if d ~= 0 then return d end
        return y.star - x.star
      end)
      return a[1] and a[1].tpl or nil
    end,
    rand = function() return rand(s.rng) end,
    refreshShop = function() M.rollShop(s) end,
    xp = function(n) s.xp = s.xp + n end,
    bondHint = function() -- 인연 탐지: 무작위 인연 하나의 유닛 이름
      if not BD then return end
      local b = pick(s.rng, BD.BONDS)
      local names = {}
      for _, id in ipairs(b.units) do push(names, UNIT[id].name) end
      push(s.notes, '인연의 실마리: ' .. table.concat(names, ' + '))
    end,
  }
end

-- 반환: 이번에 새로 켜진 공명 id
-- 원정 시작 때 고른 테마의 문처럼 고르기 없이 주는 증강체 (newRun은 ctx보다 위에 있어 여기서 준다)
function M.grantStart(s, id)
  push(s.augments, id)
  if AUG[id].onPick then AUG[id].onPick(ctx(s)) end
end

function M.pickAug(s, id)
  if not isAugQ(s.queue[1]) or not includes(s.augChoices, id) then return {} end
  local before = ids(activeRes(s))
  push(s.augments, id)
  s.pity = 0
  s.augChoices = {}
  if pk(s, 'augPick') > 0 and id:sub(1, 5) ~= 'gate_' then s.gold = s.gold + pk(s, 'augPick') end
  s.augOnly = nil
  -- 공명술사: 약속한 짝을 고르면 다음에 나머지 짝, 다른 걸 고르거나 공명이 켜지면 끝
  local pr = s.promise and find(A.RESONANCES, function(r) return r.id == s.promise end)
  local pp = pr and pr.pair
  local themePick = s.themeOrigins ~= nil
  if s.themeOrigins then s.origins, s.themeOrigins = s.themeOrigins[id], nil end
  if not themePick and (not (pp and includes(pp, id)) or every(pp, function(p) return has(s, p) end)) then s.promise = nil end -- 테마 고르기는 약속과 상관없다
  if AUG[id].onPick then AUG[id].onPick(ctx(s)) end
  local fresh = filter(ids(activeRes(s)), function(r) return not includes(before, r) end)
  for _, r in ipairs(fresh) do push(s.newRes, r) end
  finishPick(s)
  return fresh
end

-- ── 전리품: { kind = 'unit', tpl, star } | { kind = 'gold', n } | { kind = 'item', ids } | { kind = 'train', n } | { kind = 'slot' }
rollRewards = function(s, rare)
  local kinds = { 'unit', 'gold', 'item', 'train' }
  if (rare or rand(s.rng) < 0.3) and slotsOf(s) < 12 then push(kinds, 'slot') end
  local top = slice(topTraits(s), 2)
  local tier = min(EXTRA and 5 or 3, 1 + floor(s.round / 4))
  shuffle(s.rng, kinds)
  s.rewardChoices = {}
  for i = 1, min(3, #kinds) do
    local k, r = kinds[i], nil
    if k == 'unit' then
      local pool = filter(shopPool(s), function(t) return t.cost == tier or t.cost == tier - 1 end)
      local fit = filter(pool, function(t) return some(t.traits, function(x) return includes(top, x) end) end)
      local src = pool
      if #fit > 0 and rand(s.rng) < 0.7 then src = fit end
      r = { kind = 'unit', tpl = pick(s.rng, src).id, star = rare and 2 or 1 }
    elseif k == 'gold' then r = { kind = 'gold', n = (4 + ceil(s.round * 0.7)) * (rare and 2 or 1) }
    elseif k == 'item' then
      local list = {}
      for j = 1, rare and 2 or 1 do list[j] = pick(s.rng, I.ITEMS).id end
      if s.gacha then -- 뽑기 원정: 물약 하나가 붙고, 30%로 회수기도
        push(list, pick(s.rng, I.POTIONS).id)
        if rand(s.rng) < 0.3 then push(list, I.REMOVER) end
      end
      r = { kind = 'item', ids = list }
    elseif k == 'train' then r = { kind = 'train', n = rare and 0.2 or 0.1 }
    else r = { kind = 'slot' } end
    s.rewardChoices[i] = r
  end
end

-- ── 숨은 아이템 (보물 모루·찬란한 무기고처럼 셋 중 하나를 고른다). 전리품 자리를 대신한다. kind: 'relic' | 'radiant'
function M.forgeChoices(s, kind)
  local held = {}
  for _, i in ipairs(s.items) do held[i] = true end
  for _, u in ipairs(s.units) do for _, i in ipairs(u.items) do held[i] = true end end
  if kind == 'relic' then
    local out = slice(shuffle(s.rng, ids(filter(I.RELICS, function(r) return not held[r.id] end))), 3)
    if pk(s, 'forgePlus') > 0 then push(out, pick(s.rng, I.RADIANTS).id) end -- 브론가: 찬란한 아이템 하나 더
    return out
  end
  -- 찬란한 무기고: 가진 조합 아이템이 있으면 그 강화판이 한 칸
  local mine = slice(shuffle(s.rng, ids(filter(I.COMBOS, function(c) return held[c.id] end))), 1)
  local all = shuffle(s.rng, ids(I.COMBOS))
  local out, seen = {}, {}
  for _, list in ipairs({ mine, all }) do
    for _, id in ipairs(list) do
      if not seen[id] then seen[id] = true; push(out, id) end
    end
  end
  return map(slice(out, 3), function(id) return 'rad_' .. id end)
end
forge = function(s, kind)
  local list = M.forgeChoices(s, kind)
  if #list == 0 then return false end
  s.forge = kind
  s.rewardChoices = map(list, function(id) return { kind = 'item', ids = { id } } end)
  return true
end

function M.pickReward(s, i)
  local r = s.rewardChoices[i]
  if s.queue[1] ~= 'reward' or not r then return end
  if r.kind == 'unit' then M.addUnit(s, r.tpl, r.star)
  elseif r.kind == 'gold' then s.gold = s.gold + r.n
  elseif r.kind == 'item' then for _, id in ipairs(r.ids) do push(s.items, id) end
  elseif r.kind == 'train' then for _, u in ipairs(boardOf(s)) do u.bonus = u.bonus + r.n end
  else s.bonusSlots = s.bonusSlots + 1 end
  s.rewardChoices = {}
  s.forge = nil
  finishPick(s)
end

-- ── 샌드박스: 골드·생명 없이 양쪽 진영을 마음대로 놓고 시험한다. 합체·보상·라운드 진행은 없다.
function M.newSandbox()
  local s = M.newRun({ unlocked = {} })
  s.sandbox, s.round, s.gold, s.shop, s.bonusSlots, s.augRerolls, s.queue, s.cmdChoices = true, 10, 0, {}, 12, 0, {}, {}
  s.wave = { label = '샌드박스', kind = 'normal', spawns = {} }
  return s
end

local function sandMult(s, tpl) return EN.ENEMIES[tpl] and EN.enemyMult(s.round) or 1 end

-- 적 강도 = 그 라운드의 적 배율 (아군 유닛·영웅을 적 쪽에 놓으면 배율 없이 별만)
function M.sandRound(s, r)
  s.round = max(1, min(MAX_ROUND, r))
  for _, sp in ipairs(s.wave.spawns) do sp.mult = sandMult(s, sp.tpl) end
end

function M.sandAlly(s, tpl, cell, star)
  if not UNIT[tpl] then return end
  s.units = filter(s.units, function(u) return u.pos ~= cell end)
  push(s.units, { id = s.nextId, tpl = tpl, star = star, items = {}, pos = cell, bonus = 0 })
  s.nextId = s.nextId + 1
end

function M.sandEnemy(s, tpl, cell, star, aff)
  if not M.tplOf(tpl) then return end
  s.wave.spawns = filter(s.wave.spawns, function(sp) return sp.cell ~= cell end)
  push(s.wave.spawns, { tpl = tpl, cell = cell, mult = sandMult(s, tpl), star = star, aff = (EN.ENEMIES[tpl] and aff) and aff or nil })
end

-- 지우개: 아이템이 있으면 아이템부터, 다음엔 유닛
function M.sandErase(s, side, cell)
  if side == 1 then s.wave.spawns = filter(s.wave.spawns, function(sp) return sp.cell ~= cell end); return end
  local u = find(s.units, function(x) return x.pos == cell end)
  if u and #u.items > 0 then u.items = {}
  else s.units = filter(s.units, function(x) return x.pos ~= cell end) end
end

function M.sandWave(s, r, elite)
  local elites = {}
  for k, v in pairs(s.elites or {}) do elites[k] = v end
  if elite then elites[r] = elite end
  M.sandRound(s, r)
  s.wave = EN.makeWave(r, s.rng, elites)
end

function M.sandAug(s, id)
  if has(s, id) then s.augments = filter(s.augments, function(a) return a ~= id end)
  else push(s.augments, id) end
end

return M
