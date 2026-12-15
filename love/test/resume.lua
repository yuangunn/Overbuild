-- 이어하기 검사: 봇이 k라운드까지 둔 원정을 저장 글로 바꿨다가 되살려, 끊기지 않은 원정과 끝까지 똑같이 흘러가는지 본다
-- luajit love/test/resume.lua [판수]
package.path = 'love/?.lua;' .. package.path
love = { filesystem = {} } -- ui.save의 encode만 쓴다
local R = require 'core.run'
local Bot = require 'test.bot'
local Save = require 'ui.save'
local function decode(str) local f = assert(loadstring(str)); setfenv(f, {}); return f() end
-- 표를 값으로 견준다 (저장 글은 키 순서가 매번 달라 글로는 견줄 수 없다). 다르면 그 경로
local function diff(x, y, path)
  if type(x) ~= type(y) then return path end
  if type(x) ~= 'table' then
    if x == y or (x ~= x and y ~= y) then return nil end
    return path .. ' ' .. tostring(x) .. '≠' .. tostring(y)
  end
  for k, v in pairs(x) do local d = diff(v, y[k], path .. '.' .. tostring(k)); if d then return d end end
  for k in pairs(y) do if x[k] == nil then return path .. '.' .. tostring(k) .. ' 없음' end end
  return nil
end
local function step(s) Bot.pick(s, true); if not s.over then Bot.turn(s, true); Bot.round(s) end end
local N, bad = tonumber(arg[1]) or 40, 0
for seed = 1, N do
  local a
  if seed % 2 == 0 and require('core.extra').on then -- 짝수 시드는 덱 원정 (출정 준비에서 시작한 것)
    local meta = { unlocked = {}, gacha = false }
    local C, Deck = require 'core.data.commanders', require 'core.deck'
    local th = Deck.themes(meta)
    local dk = Deck.default(meta)
    local echo = { id = 'e' .. seed, name = '기록', units = { { t = dk[1], s = 2, p = 9, i = { 'sword', 'helm' } }, { t = dk[2], s = 3, p = 1, i = {} }, { t = dk[3], s = 1, p = 5, i = { 'rune' } } } }
    a = R.newRun(meta, seed, { cmd = C.COMMANDERS[1 + seed % #C.COMMANDERS].id, deck = dk, theme = seed % 4 == 0 and th[1 + seed % #th] or nil,
      echoes = { echo } }) -- 전당 기록이 10라운드 정예로 나온다
  else a = R.newRun({ unlocked = {} }, seed) end
  local k = 2 + seed % 9
  for _ = 1, k do if not a.over then step(a) end end
  local b = decode(Save.encode({ run = a })).run
  local d0 = diff(a, b, 's'); assert(not d0, '다시 읽은 것과 다름: ' .. tostring(d0))
  for _ = 1, 60 do
    if a.over and b.over then break end
    if not a.over then step(a) end
    if not b.over then step(b) end
  end
  local d = diff(a, b, 's')
  if d then bad = bad + 1; print('다름', seed, d) end
end
print(('이어하기 검사: %d판 중 다름 %d'):format(N, bad))
os.exit(bad == 0 and 0 or 1)
