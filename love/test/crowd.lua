-- 전투 움직임 재기: 데모 편성 N판을 돌려 근접·소환물이 대상에 얼마나 닿아 있었는지, 소환물이 몇이고 피해를 얼마나 냈는지 센다
-- 저장소 맨 위에서: luajit love/test/crowd.lua [판 수(기본 200)] [라운드(기본 무작위, - 이면 무작위)] [유닛,… | summon] [old]
--   셋째 인자: 앞자리 유닛을 이것으로 (근접만 모은 붐비는 전투), summon = 소환사 6명·강령술사·성기사 + 마나 폭주·끝없는 샘 (소환 난사)
--   old: 확장 칸 전투를 끄고 웹판 이동(반씩 밀기)으로
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local N, ROUND, TEAM, OLD = tonumber(arg[1]) or 200, tonumber(arg[2]), arg[3] ~= '-' and arg[3] or nil, arg[4] == 'old'
if OLD then -- battle.lua만 확장 스위치를 끈 채로 읽는다 (다른 확장 내용은 그대로)
  local src = io.open('love/core/battle.lua'):read('*a')
  src = src:gsub("local EXTRA = require%('core.extra'%).on", 'local EXTRA = false', 1)
  package.loaded['core.battle'] = assert(load(src, '@battle.lua'))()
end
local R = require 'core.run'
local B = require 'core.battle'
local Demo = require 'test.demo'
local hypot = require('core.rng').hypot

local team
if TEAM then team = {}; for v in TEAM:gmatch('[^,]+') do team[#team + 1] = v end end

local function inReach(f)
  local t = f.target
  if not (t and t.alive) then return false end
  if B.HEX and f.cell and t.cell then return B.hexDist(f, t) <= math.max(1, math.floor(f.range + 0.5)) end
  return hypot(t.x - f.x, t.y - f.y) <= f.range + (t.size - 0.72) * 0.5 + 0.02
end

local acc = { win = 0, t = 0, long = 0, mT = 0, mR = 0, sT = 0, sR = 0, sN = 0, sMax = 0, frames = 0, dS = 0, dU = 0 }
for seed = 1, N do
  local s = Demo.build(seed, ROUND, { team = team })
  local b = R.buildBattle(s)
  b:start()
  while not b.done do
    b:step()
    local n = 0
    for _, f in ipairs(b.fighters) do
      if f.alive and f.side == 0 then
        if f.summoned then
          n = n + 1
          acc.sT = acc.sT + B.STEP
          if inReach(f) then acc.sR = acc.sR + B.STEP end
        elseif f.range < 2 then
          acc.mT = acc.mT + B.STEP
          if inReach(f) then acc.mR = acc.mR + B.STEP end
        end
      end
    end
    acc.sN, acc.sMax, acc.frames = acc.sN + n, math.max(acc.sMax, n), acc.frames + 1
  end
  for _, f in ipairs(b.fighters) do
    if f.side == 0 then if f.summoned then acc.dS = acc.dS + f.dealt else acc.dU = acc.dU + f.dealt end end
  end
  if b.win then acc.win = acc.win + 1 end
  if b.t >= 59.9 then acc.long = acc.long + 1 end
  acc.t = acc.t + b.t
end

local pct = function(a, b) return b > 0 and a / b * 100 or 0 end
print(('[%s] %d판  승 %.1f%%  평균 %.1f초  60초 끝 %d판'):format(B.HEX and '육각 칸' or '웹판 이동', N, acc.win / N * 100, acc.t / N, acc.long))
print(('  근접 유닛이 대상에 닿아 있던 시간 %.0f%%'):format(pct(acc.mR, acc.mT)))
if acc.sT > 0 then
  print(('  소환물: 평균 %.1f · 최대 %d마리 · 대상에 닿아 있던 시간 %.0f%% · 피해 몫 %.0f%%')
    :format(acc.sN / acc.frames, acc.sMax, pct(acc.sR, acc.sT), pct(acc.dS, acc.dS + acc.dU)))
end
