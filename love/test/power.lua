-- 전투력·예상 승률이 실제 승패를 얼마나 맞히는지: 공명 봇 원정에서 전투마다 모의전 승률(core/power.lua job)과
-- 전투력 비율을 재고 실제 결과와 견준다. 구간별 실제 승률이 예상과 비슷해야 한다.
-- 저장소 맨 위에서: luajit love/test/power.lua [판 수(기본 60)] [첫 시드(기본 1)]
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local Bot = require 'test.bot'
local P = require 'core.power'

local N, S0 = tonumber(arg[1]) or 60, tonumber(arg[2]) or 1
local rec = {}
for seed = S0, S0 + N - 1 do
  local s = R.newRun({ unlocked = {} }, seed)
  if s.queue[1] == 'commander' then R.pickCmd(s, s.cmdChoices[1]) end
  for _ = 1, 60 do
    if s.over then break end
    Bot.pick(s, true)
    if s.over then break end
    Bot.turn(s, true)
    local j = #s.wave.spawns > 0 and P.job(s) or nil
    while P.step(j) do end
    Bot.round(s)
    if j and s.last then rec[#rec + 1] = { p = P.winRate(j), r = j.a / j.e, win = s.last.win } end
  end
end
local wins, brier, base = 0, 0, 0
for _, x in ipairs(rec) do if x.win then wins = wins + 1 end end
local avg = wins / #rec
for _, x in ipairs(rec) do
  local o = x.win and 1 or 0
  brier = brier + (x.p - o) ^ 2; base = base + (avg - o) ^ 2
end
print(('전투 %d번 · 실제 승률 %.1f%% · 브라이어 점수 모의전 %.3f / 늘 평균으로 %.3f (낮을수록 잘 맞힘)'):format(#rec, avg * 100, brier / #rec, base / #rec))
local B = { 0, 0.4, 0.7, 0.9, 1.01 }
for j = 1, #B - 1 do
  local n, w, ps = 0, 0, 0
  for _, x in ipairs(rec) do if x.p >= B[j] and x.p < B[j + 1] then n = n + 1; ps = ps + x.p; if x.win then w = w + 1 end end end
  if n > 0 then print(('예상 %3d~%3d%%: %4d번 · 예상 평균 %3d%% · 실제 %3d%%'):format(B[j] * 100, math.min(100, B[j + 1] * 100), n, math.floor(ps / n * 100 + 0.5), math.floor(w / n * 100 + 0.5))) end
end
-- 전투력 숫자(아군/적 비율)가 승패를 얼마나 가르는지: 이긴 전투와 진 전투를 하나씩 짝지을 때 이긴 쪽 비율이 더 높은 짝의 몫 (AUC, 0.5 = 동전 던지기)
local good, pairs_ = 0, 0
for _, w in ipairs(rec) do
  if w.win then
    for _, l in ipairs(rec) do
      if not l.win then pairs_ = pairs_ + 1; good = good + (w.r > l.r and 1 or w.r == l.r and 0.5 or 0) end
    end
  end
end
if pairs_ > 0 then print(('전투력 비율 AUC %.3f (이긴 %d · 진 %d)'):format(good / pairs_, wins, #rec - wins)) end
