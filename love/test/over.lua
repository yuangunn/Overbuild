-- 오버빌드 검사 (확장): 주입 값·상한, 폭주 확률대로 터지는지, 터지면 그 유닛이 빠지고 주변 적이 다치는지
-- 저장소 맨 위에서: luajit love/test/over.lua
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local B = require 'core.battle'

local function setup(seed, cmd)
  local s = R.newRun({ unlocked = {}, gacha = false }, seed)
  s.queue, s.cmd = {}, cmd
  s.round = 12 -- 금방 끝나지 않는 적 (1라운드 고블린 둘은 폭주 전에 끝난다)
  s.wave = require('core.data.enemies').makeWave(12, s.wrng, s.elites)
  R.addUnit(s, 'archer', 3)
  local u = s.units[#s.units]
  R.move(s, u.id, 4)
  s.gold = 100
  return s, u
end

-- 주입: 값 2·4·6·8·10, 5단계에서 멈춤
local s, u = setup(1)
local paid = {}
for i = 1, 5 do local g = s.gold; assert(not R.inject(s, u.id), '주입 실패 ' .. i); paid[i] = g - s.gold end
assert(table.concat(paid, ',') == '2,4,6,8,10', table.concat(paid, ','))
assert(R.inject(s, u.id), '5단계를 넘어 주입됨')
assert(R.overOf(u) == 5 and math.abs(R.overRisk(s, 5) - 0.6) < 1e-9)

-- 폭주: 100번 전투에서 폭주가 예약된 횟수(5단계 = 60%, 리안은 30%). 예약은 전투 예약 목록(b.q)이 오버빌드 없을 때보다 늘었는지로 센다.
-- 궁수 혼자 12라운드 적과 싸우므로 폭주 시각 전에 쓰러지기도 한다. 터진 판은 그 유닛이 빠지고 주변 적이 다쳐야 한다
local function battleOf(seed, cmd, n)
  local s2, u2 = setup(seed, cmd)
  for _ = 1, n do R.inject(s2, u2.id) end
  local b = R.buildBattle(s2)
  local f
  for _, x in ipairs(b.fighters) do if x.owner == u2.id then f = x end end
  return b, f
end
local function melts(cmd)
  local sched, n, hurt = 0, 0, 0
  for seed = 1, 100 do
    local b0 = battleOf(seed, cmd, 0)
    local b, f = battleOf(seed, cmd, 5)
    assert(f and f.over == 5)
    if #b.q > #b0.q then sched = sched + 1 end
    b:start()
    for _ = 1, 60 * 15 do if b.done then break end b:step(1 / 60) end
    if f.melted then
      n = n + 1
      assert(not f.alive, '터진 유닛이 살아 있음')
      for _, e in ipairs(b.fighters) do if e.side == 1 and e.taken > 0 then hurt = hurt + 1; break end end
    end
  end
  return sched, n, hurt
end
local sched, n, hurt = melts(nil)
local schedR = melts('rian')
print(('폭주 예약: 5단계 100번 중 %d번 (기대 60) · 실제로 터짐 %d · 그중 적이 다친 판 %d · 리안 예약 %d번 (기대 30)'):format(sched, n, hurt, schedR))
assert(sched >= 45 and sched <= 75, '폭주 확률이 어긋남')
assert(schedR >= 18 and schedR <= 42, '리안 폭주 확률이 어긋남')
assert(n > 0 and hurt == n, '터진 판에서 적이 다치지 않음')
print('오버빌드 검사 통과')
