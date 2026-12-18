-- 덱 크기 균형: 같은 시드로 덱 종류만 바꿔 공명 봇(smart)으로 N판씩 둔다 (확장)
--  now   지금 방식(출신 넷 고르기, 덱 없음)
--  def   처음 짜 주는 덱 (Deck.DEFAULT)
--  min   가격별 최소, 무작위로 고름
--  focus 가격별 최소, 특성 둘(출신 하나 + 직업 하나)에 몰아서 고름 — 사람이 짤 법한 가장 센 경우
--  max   가격별 최대, 무작위로 고름
--  뒤에 T가 붙으면 다 모은 테마 하나를 더한다(시드로 고름)
-- 저장소 맨 위에서: luajit love/test/decks.lua [판 수(기본 200)] [첫 시드(기본 1)] [종류,종류…]
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local Bot = require 'test.bot'
local U = require 'core.data.units'
local C = require 'core.data.commanders'
local Deck = require 'core.deck'
local Rn = require 'core.rng'

local N, S0 = tonumber(arg[1]) or 200, tonumber(arg[2]) or 1
local ONLY = arg[3]
local KINDS = { 'now', 'def', 'min', 'focus', 'max', 'defT', 'minT', 'focusT', 'maxT' } -- T = 테마 하나를 더함
local META = { unlocked = {}, gacha = false }
Bot.greedy = os.getenv('GREEDY') == '1' -- 오버빌드 봇 (가장 비싼 유닛에 주입, 아이템도 5개까지)
Bot.greedyLv = tonumber(os.getenv('GREEDY_LV') or '') -- 주입 목표 단계 (기본 2)
R.OVER.INJECT_BONUS = tonumber(os.getenv('OVER_BONUS') or '') or R.OVER.INJECT_BONUS -- 단계당 체력·공격력
local ORIGIN = { elf = 1, beast = 1, dwarf = 1, celestial = 1, undead = 1, dragon = 1 }

local function pickDeck(kind, seed)
  kind = kind:gsub('T$', '')
  if kind == 'def' then return Deck.default(META) end
  local rng = Rn.mkRng(seed * 7919)
  local function rnd() return Rn.rand(rng) end
  local want = {}
  for c = 1, 5 do want[c] = Deck.RANGE[c][kind == 'max' and 2 or 1] end
  local byCost = { {}, {}, {}, {}, {} }
  for _, t in ipairs(Deck.owned(META)) do local l = byCost[t.cost]; l[#l + 1] = t end
  local fav = {}
  if kind == 'focus' then -- 출신 하나 + 직업 하나
    local origins, classes = {}, {}
    for _, t in ipairs(Deck.owned(META)) do for _, tr in ipairs(t.traits) do
      if ORIGIN[tr] then origins[tr] = true else classes[tr] = true end end end
    local ol, cl = {}, {}
    for k in pairs(origins) do ol[#ol + 1] = k end
    for k in pairs(classes) do cl[#cl + 1] = k end
    table.sort(ol); table.sort(cl)
    fav[ol[1 + math.floor(rnd() * #ol)]] = true
    fav[cl[1 + math.floor(rnd() * #cl)]] = true
  end
  local out = {}
  for c = 1, 5 do
    local pool = byCost[c]
    for i = #pool, 2, -1 do local j = 1 + math.floor(rnd() * i); pool[i], pool[j] = pool[j], pool[i] end
    if kind == 'focus' then
      table.sort(pool, function(a, b)
        local sa, sb = 0, 0
        for _, tr in ipairs(a.traits) do if fav[tr] then sa = sa + 1 end end
        for _, tr in ipairs(b.traits) do if fav[tr] then sb = sb + 1 end end
        return sa > sb
      end)
    end
    for i = 1, math.min(want[c], #pool) do out[#out + 1] = pool[i].id end
  end
  return out
end

local function play(kind, seed)
  local s
  if kind == 'now' then
    s = R.newRun(META, seed)
  else
    local cmd = C.COMMANDERS[1 + seed % #C.COMMANDERS].id
    local themes = Deck.themes(META)
    s = R.newRun(META, seed, { cmd = cmd, deck = pickDeck(kind, seed), theme = kind:sub(-1) == 'T' and themes[1 + seed % #themes] or nil,
      easy = tonumber(os.getenv('EASY') or ''), allOrigins = os.getenv('ALLORIG') == '1' }) -- EASY=0.85 처럼 적 강도 배율을 더 곱해 본다, ALLORIG=1 은 출신 넷 거르기 없이
  end
  local first3
  for _ = 1, 60 do
    if s.over then break end
    Bot.pick(s, true)
    if s.over then break end
    Bot.turn(s, true)
    if not first3 then for _, u in ipairs(s.units) do if u.star >= 3 then first3 = s.round end end end
    Bot.round(s)
  end
  local stars, n, three = 0, 0, 0
  for _, u in ipairs(R.boardOf(s)) do stars = stars + u.star; n = n + 1; if u.star >= 3 then three = three + 1 end end
  -- 과부하: 끝날 때 판 위 유닛의 과부하 합 (아이템 넘김·★3 흡수), 가방에 남은 아이템
  local ov, ovStar = 0, 0
  for _, u in ipairs(R.boardOf(s)) do ov = ov + R.overOf(u); ovStar = ovStar + (u.over or 0) end
  OVER = OVER or { runs = 0, sum = 0, star = 0, bag = 0 }
  if ov > 0 then OVER.runs = OVER.runs + 1 end
  OVER.sum, OVER.star, OVER.bag = OVER.sum + ov, OVER.star + ovStar, OVER.bag + #s.items
  return s, n > 0 and stars / n or 0, three, first3
end

assert(not Deck.check(META, Deck.default(META)), Deck.check(META, Deck.default(META)))
print(('봇 %d판씩 (공명 봇, 시드 %d~%d)'):format(N, S0, S0 + N - 1))
for _, k in ipairs(KINDS) do if not ONLY or ONLY:find(k, 1, true) then
  local win, rounds, star, three, f3, f3n = 0, 0, 0, 0, 0, 0
  for i = 0, N - 1 do
    local s, st, th, f = play(k, S0 + i)
    if s.over == 'win' then win = win + 1 end
    rounds = rounds + s.round
    star, three = star + st, three + th
    if f then f3, f3n = f3 + f, f3n + 1 end
  end
  if OVER then print(('       과부하 있는 판 %d · 판당 과부하 %.2f (★3 흡수 %.2f) · 끝날 때 가방 아이템 %.1f'):format(OVER.runs, OVER.sum / N, OVER.star / N, OVER.bag / N)); OVER = nil end
  print(('%-6s 클리어 %5.1f%% · 평균 라운드 %4.1f · 판 위 평균 ★ %.2f · 끝날 때 ★3 %.2f명 · 첫 ★3 %s (%d판)'):format(
    k, win / N * 100, rounds / N, star / N, three / N, f3n > 0 and ('%.1fR'):format(f3 / f3n) or '-', f3n))
end end
