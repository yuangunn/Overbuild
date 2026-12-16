-- 지역 지도 규칙 검사 (core/map.lua): 봇 원정 N판의 지도마다 엇갈린 선·갈라지는 지점 종류 겹침·상인/휴식 연속·
-- 싸울 곳 없는 갈래·지역당 정예 0·보물 3 이상을 세고, 갈림길마다 고를 수 있는 지점 수 분포를 낸다.
-- 저장소 맨 위에서: luajit love/test/map.lua [판 수(기본 200)]
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local Bot = require 'test.bot'

local N = tonumber(arg[1]) or 200
local bad = { cross = 0, sib = 0, peace = 0, nocombat = 0, noelite = 0, treasure = 0 }
local choices, maps = {}, 0
local pickPath = R.pickPath
R.pickPath = function(s, i) if s.paths and s.paths[1] and s.paths[1].mz then choices[#s.paths] = (choices[#s.paths] or 0) + 1 end; return pickPath(s, i) end
local COMBAT = { fight = true, elite = true, treasure = true }
local function check(zm)
  maps = maps + 1
  local cols = zm.cols
  local el, tr = 0, 0
  for c, col in ipairs(cols) do
    for _, nd in ipairs(col) do
      if nd.k == 'elite' then el = el + 1 elseif nd.k == 'treasure' then tr = tr + 1 end
      if c < #cols then
        local seen, combat = {}, false
        for _, j in ipairs(nd.nx) do
          local k = cols[c + 1][j].k
          if seen[k] then bad.sib = bad.sib + 1 end
          seen[k] = true
          if COMBAT[k] then combat = true end
          if (nd.k == 'shop' or nd.k == 'rest') and (k == 'shop' or k == 'rest') then bad.peace = bad.peace + 1 end
        end
        if not combat then bad.nocombat = bad.nocombat + 1 end
        for _, j in ipairs(nd.nx) do for _, o in ipairs(col) do if o ~= nd then for _, j2 in ipairs(o.nx) do
          if (o.row - nd.row) * (cols[c + 1][j2].row - cols[c + 1][j].row) < 0 then bad.cross = bad.cross + 1 end
        end end end end
      end
    end
  end
  if el == 0 then bad.noelite = bad.noelite + 1 end
  if tr > 2 then bad.treasure = bad.treasure + 1 end
end
for seed = 1, N do
  local s = R.newRun({ unlocked = {} }, seed)
  if s.queue[1] == 'commander' then R.pickCmd(s, s.cmdChoices[1]) end
  for _ = 1, 60 do
    if s.over then break end
    Bot.pick(s, true)
    if s.over then break end
    Bot.turn(s, true)
    Bot.round(s)
  end
  for z = 1, 3 do if s.map and s.map[z] then check(s.map[z]) end end
end
local cs = {}
for n = 1, 4 do if choices[n] then cs[#cs + 1] = n .. '개:' .. choices[n] end end
print(('지도 %d장 · 엇갈림 %d · 갈래 종류 겹침 %d · 상인/휴식 연속 %d · 싸울 곳 없는 갈래 %d · 정예 없는 지역 %d · 보물 3개 이상 %d'):format(
  maps, bad.cross, bad.sib, bad.peace, bad.nocombat, bad.noelite, bad.treasure))
print('갈림길 고를 수 있는 지점 수: ' .. table.concat(cs, ' · '))
assert(bad.cross == 0 and bad.nocombat == 0, '지도 규칙 위반')
