-- 전당 검사 (확장): 원정 기록 남기기·최근 기록 수·빌드 코드 왕복·손댄 기록 정리, 그리고 기록이 적으로 나오는 원정을 봇으로.
-- 같은 시드를 기록 없이·기록과 함께 두어 10라운드 정예 승률과 클리어율을 견준다 (기록 편성은 원래 정예의 힘에 맞춘다)
-- 저장소 맨 위에서: luajit love/test/hall.lua [판 수(기본 100)]
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local Bot = require 'test.bot'
local Hall = require 'core.hall'
local Deck = require 'core.deck'
local Rn = require 'core.rng'

local N = tonumber(arg[1]) or 100
Hall.ECHO_POWER = tonumber(os.getenv('ECHO_POWER') or '') or Hall.ECHO_POWER

-- base64 (LÖVE의 love.data 대신)
local AB = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/'
local function b64(s)
  return ((s:gsub('.', function(x)
    local r, b = '', x:byte()
    for i = 8, 1, -1 do r = r .. (b % 2 ^ i - b % 2 ^ (i - 1) > 0 and '1' or '0') end
    return r
  end) .. '0000'):gsub('%d%d%d?%d?%d?%d?', function(x)
    if #x < 6 then return '' end
    local c = 0
    for i = 1, 6 do c = c + (x:sub(i, i) == '1' and 2 ^ (6 - i) or 0) end
    return AB:sub(c + 1, c + 1)
  end) .. ({ '', '==', '=' })[#s % 3 + 1])
end
local function unb64(s)
  s = s:gsub('[^' .. AB .. '=]', '')
  return (s:gsub('.', function(x)
    if x == '=' then return '' end
    local r, f = '', (AB:find(x, 1, true) - 1)
    for i = 6, 1, -1 do r = r .. (f % 2 ^ i - f % 2 ^ (i - 1) > 0 and '1' or '0') end
    return r
  end):gsub('%d%d%d?%d?%d?%d?%d?%d?', function(x)
    if #x ~= 8 then return '' end
    local c = 0
    for i = 1, 8 do c = c + (x:sub(i, i) == '1' and 2 ^ (8 - i) or 0) end
    return string.char(c)
  end))
end

local META = { unlocked = {}, gacha = false, shards = 0 }
local function run(seed, echoes)
  local s = R.newRun(META, seed, { cmd = 'rian', deck = Deck.default(META), echoes = echoes })
  return Bot.play(s, true)
end

-- 1. 기록 남기기: 봇 원정 30판 → 최근 기록은 RECENT개만, 점수는 판마다 쌓인다
local m = { shards = 0 }
local pts = 0
for seed = 1, 30 do
  local s = run(seed)
  local out = Hall.settle(m, s, '2026-12-15')
  assert(out.pts >= 1, '점수가 쌓이지 않음')
  pts = pts + out.pts
end
assert(#m.hall == Hall.RECENT, '최근 기록 수: ' .. #m.hall)
assert(m.hallPts == pts)
Hall.keep(m, m.hall[#m.hall].id)
local s = run(31)
Hall.settle(m, s, '2026-12-15')
assert(#m.hall == Hall.RECENT + 1 and m.hall[#m.hall].keep, '올린 기록이 최근 기록 정리에 지워짐')
print(('기록: 31판 → 최근 %d개 + 전당 1개, 전당 점수 %d · 등급 %s'):format(Hall.RECENT, m.hallPts, Hall.RANKS[Hall.rank(m)][2]))

-- 2. 빌드 코드 왕복과 정리
for _, r in ipairs(m.hall) do
  local back = assert(Hall.fromCode(Hall.code(r, b64), unb64, 'f1'), '코드를 읽지 못함: ' .. r.name)
  assert(back.name == r.name and back.round == r.round and back.win == r.win and back.hit == r.hit and back.friend and #back.units == #r.units)
  for i, u in ipairs(r.units) do
    local v = back.units[i]
    assert(v.t == u.t and v.s == u.s and v.p == u.p and table.concat(v.i, '+') == table.concat(u.i, '+'), '유닛이 달라짐')
  end
end
assert(not Hall.fromCode('OBR1.@@@', unb64) and not Hall.fromCode('OBH1.abc', unb64), '잘못된 코드')
local bad = Hall.clean({ id = 'x', name = '<b>나쁜|기록</b>', round = -5, units = {
  { t = 'nope', s = 1, p = 0, i = {} }, { t = 'archer', s = 9, p = 0, i = { 'sword', 'nope' } }, { t = 'archer', s = 2, p = 0, i = {} }, { t = 'archer', s = 1, p = 40, i = {} } } })
assert(bad and #bad.units == 2 and bad.units[1].s == 3 and #bad.units[1].i == 1 and bad.units[2].p == 11 and bad.round == 1 and not bad.name:find('<'), '손댄 기록 정리')
assert(Hall.clean({ id = 'y', units = { { t = 'nope', s = 1, p = 0, i = {} } } }) == nil, '유닛 없는 기록은 버린다')
print('빌드 코드: ' .. #m.hall .. '개 왕복 · 손댄 기록 정리 통과')

-- 3. 기록이 적으로 나오는 원정: 같은 시드를 기록 없이·기록과 함께
-- 기록 후보는 클리어한 기록만 (가장 센 경우)
local strong = { hall = {} }
for _, r in ipairs(m.hall) do if r.win then strong.hall[#strong.hall + 1] = r end end
if #strong.hall == 0 then strong.hall = m.hall end
local function stats(withEcho)
  local clear, echoN, echoWin, elite, eliteWin = 0, 0, 0, 0, 0
  for seed = 1001, 1000 + N do
    local rng = Rn.mkRng(seed)
    local s = R.newRun(META, seed, { cmd = 'rian', deck = Deck.default(META),
      echoes = withEcho and Hall.echoes(strong, 3, function() return Rn.rand(rng) end) or nil })
    Bot.play(s, true, function(st, b, sum)
      if not sum then return end
      if st.wave.echo then echoN = echoN + 1; if sum.win then echoWin = echoWin + 1 end
      elseif sum.kind == 'elite' then elite = elite + 1; if sum.win then eliteWin = eliteWin + 1 end end
    end)
    if s.over == 'win' then clear = clear + 1 end
    if withEcho then
      for _, id in ipairs(s.restored or {}) do assert(Hall.find(strong, id), '없는 기록을 되찾음') end
    end
  end
  return clear, echoN, echoWin, elite, eliteWin
end
local c0, _, _, el, elw = stats(false)
local c1, en, ew = stats(true)
print(('기록 원정 %d판 (세기 %.2f): 클리어 %d%% (기록 없이 %d%%) · 기록 편성 %d번 중 승리 %d%% (기록 없이 정예 %d번 중 승리 %d%%)'):format(
  N, Hall.ECHO_POWER, math.floor(c1 * 100 / N), math.floor(c0 * 100 / N), en, en > 0 and math.floor(ew * 100 / en) or 0, el, el > 0 and math.floor(elw * 100 / el) or 0))
assert(en >= N * 0.5, '기록 편성이 거의 나오지 않음')
assert(math.abs(c1 - c0) <= N * 0.15, '기록 편성이 원정 난도를 크게 바꿈')

-- 4. 되찾기: 정산 때 표시·별조각
local mm = { shards = 0, hall = { Hall.clean(strong.hall[1]) } }
local fake = { units = {}, over = 'lose', round = 3, stats = { bestHit = 0 }, heat = {}, augments = {}, restored = { mm.hall[1].id } }
local out = Hall.settle(mm, fake, '2026-12-15')
assert(out.restored == 1 and mm.hall[1].restored and mm.shards == Hall.RESTORE_SHARDS and out.pts == 1, '되찾기 정산')
-- 카드 뒷면: 고르지 않으면 열린 것 중 가장 높은 것, 등급보다 높게 골라 두었으면 그것도 가장 높은 것
local cb = { hallPts = 0 }
assert(Hall.back(cb) == 1, '처음 뒷면')
cb.hallPts = 20; assert(Hall.back(cb) == 3, '20점 → 셋째 칭호 뒷면')
cb.cardBack = 2; assert(Hall.back(cb) == 2, '고른 뒷면')
cb.cardBack = 7; assert(Hall.back(cb) == 3, '열리지 않은 뒷면은 못 씀')
cb.cardBack = 'x'; assert(Hall.back(cb) == 3, '이상한 값')
print('전당 검사 통과')
