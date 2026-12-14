-- 테마의 문 균형: 원정 처음 테마 고르기에서 문을 강제로 골라 공명 봇(smart)으로 N판씩 둔다. any = 나온 셋 가운데 봇이 고른 것
-- 저장소 맨 위에서: luajit love/test/themes.lua [판 수(기본 300)] [첫 시드(기본 1)]
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local Bot = require 'test.bot'
local U = require 'core.data.units'

local N, S0 = tonumber(arg[1]) or 300, tonumber(arg[2]) or 1
local ONLY = arg[3] -- 'any,gate_east' 처럼 일부 문만
local GATES = { 'any', 'gate_east', 'gate_wulin', 'gate_sanguo', 'gate_valhalla', 'gate_tomb', 'gate_plunder', 'gate_epic' }

local function play(gate, seed)
  local s = R.newRun({ unlocked = {} }, seed)
  local themed = 0 -- 판에 올린 테마 유닛 (마지막 라운드)
  if s.queue[1] == 'commander' then R.pickCmd(s, s.cmdChoices[1]) end
  if gate ~= 'any' and s.queue[1] == 'theme' then -- 출신은 첫 카드 것을 쓴다
    local first = s.augChoices[1]
    s.themeOrigins[gate] = s.themeOrigins[first]
    s.augChoices[1] = gate
    R.pickAug(s, gate)
  end
  for _ = 1, 60 do
    if s.over then break end
    Bot.pick(s, true)
    if s.over then break end
    Bot.turn(s, true)
    themed = 0
    for _, u in ipairs(R.boardOf(s)) do if U.UNIT[u.tpl].theme then themed = themed + 1 end end
    Bot.round(s)
  end
  return s, themed
end

print(('봇 %d판씩 (공명 봇, 해금 없음, 시드 %d~%d)'):format(N, S0, S0 + N - 1))
for _, g in ipairs(GATES) do if not ONLY or ONLY:find(g, 1, true) then
  local win, rounds, themed, lives = 0, 0, 0, 0
  local lost = {} -- 진 판이 끝난 라운드
  for i = 0, N - 1 do
    local s, t = play(g, S0 + i)
    if s.over == 'win' then win = win + 1; lives = lives + s.lives else lost[s.round] = (lost[s.round] or 0) + 1 end
    rounds = rounds + s.round
    themed = themed + t
  end
  print(('%-12s 15R 클리어 %5.1f%% · 평균 라운드 %4.1f · 판 위 테마 유닛 %3.1f명 · 클리어 때 남은 생명 %.2f'):format(
    g, win / N * 100, rounds / N, themed / N, win > 0 and lives / win or 0))
  local ls = {}
  for r = 1, 15 do if lost[r] then ls[#ls + 1] = r .. 'R:' .. lost[r] end end
  print('             진 라운드 ' .. table.concat(ls, ' '))
end end
