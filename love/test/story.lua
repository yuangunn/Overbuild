-- 이야기 속도: 새 진행 데이터로 봇이 서장부터 원정을 거듭해 장마다 몇 판 걸리는지 센다 (확장)
-- 봇은 출정 준비에서 합류한 사령관 중 무작위, 처음 덱, 다 모은 테마가 있으면 그것을 고른다.
-- 상점·뽑기가 열리면 별조각으로 10연차를 뽑고 증표로 가장 가까운 테마의 빠진 유닛을 교환한다. 위험도 목표가 있는 장은 그만큼 올린다(단단한 적, 4는 인색한 수입 1을 더함).
-- 저장소 맨 위에서: luajit love/test/story.lua [사람 수(기본 20)] [첫 시드(기본 1)]
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local Bot = require 'test.bot'
local U = require 'core.data.units'
local Meta = require 'core.meta'
local Story = require 'core.story'
local Deck = require 'core.deck'
local H = require 'core.data.heat'
local GA = require 'core.data.gacha'
local Rn = require 'core.rng'

-- 장면 표정: face를 붙인 줄은 busts/<id>_<face>.png가 있어야 한다
for k, sc in pairs(require('core.data.scenes').SCENES) do
  for _, l in ipairs(sc.lines) do
    if l.face then
      local p = 'love/assets/busts/' .. (l[1] == 'bardo' and 'bardo' or 'cmd_' .. l[1]) .. '_' .. l.face .. '.png'
      assert(io.open(p), k .. ' 표정 그림 없음: ' .. p):close()
    end
  end
end

local P, S0 = tonumber(arg[1]) or 20, tonumber(arg[2]) or 1
local CAP = 120 -- 한 사람이 둘 최대 판 수
local HEAT_FOR = { [7] = { tough = 2 }, [9] = { tough = 3, income = 1 } } -- 장 순번(서장 = 1) → 그 장 목표의 위험도 2·4 (단단한 적은 3단계까지)

local function spend(m, rng)
  if not Story.feat(m, 'store') then return end
  while m.shards >= GA.COST10 do Meta.draw(m, 10, function() return Rn.rand(rng) end) end
  -- 증표: 가장 많이 모은 테마의 빠진 유닛부터
  local _, got, need = Deck.themes(m)
  local best
  for th, n in pairs(need) do if got[th] < n and (not best or got[th] / n > got[best] / need[best]) then best = th end end
  if not best then return end
  for _, t in ipairs(U.UNITS) do if t.theme == best and not Meta.owns(m, t.id) then Meta.exchange(m, t.id) end end
end

local per, finished, totalRuns = {}, 0, 0
for p = 0, P - 1 do
  local m = Meta.default()
  local rng = Rn.mkRng(9001 + p)
  local runs, at = 0, {}
  while m.chapter < Story.LAST and runs < CAP do
    runs = runs + 1
    spend(m, rng)
    local ch = Story.current(m)
    local goalHeat = HEAT_FOR[m.chapter + 1]
    m.heat = goalHeat or {}
    local cmds = Story.cmds(m)
    local cmd = cmds[1 + math.floor(Rn.rand(rng) * #cmds)]
    local themes = Story.feat(m, 'theme') and Deck.themes(m) or {}
    local s = R.newRun(m, S0 + p * 1000 + runs, { cmd = cmd, deck = Deck.of(m, cmd), theme = themes[1],
      easy = ch.easy, noAug = not Story.feat(m, 'augment'), noShopRoom = not Story.feat(m, 'shoproom') })
    for _ = 1, 60 do
      if s.over then break end
      Bot.pick(s, true)
      if s.over then break end
      Bot.turn(s, true)
      Bot.round(s)
    end
    Meta.settle(m, s)
    local done = Story.advance(m, s, H.heatOf(s.heat))
    if done then at[m.chapter] = runs end
  end
  if m.chapter >= Story.LAST then finished = finished + 1; totalRuns = totalRuns + runs end
  for i = 1, Story.LAST do if at[i] then per[i] = per[i] or {}; per[i][#per[i] + 1] = at[i] end end
end

print(('봇 %d명 (판 수 상한 %d)'):format(P, CAP))
local prev = 0
for i, c in ipairs(Story.CHAPTERS) do
  local l = per[i] or {}
  table.sort(l)
  local sum = 0
  for _, v in ipairs(l) do sum = sum + v end
  local avg = #l > 0 and sum / #l or 0
  print(('%-4s %-34s 끝낸 사람 %2d · 끝낸 판(누적) 평균 %5.1f · 중앙 %s'):format(c.name, c.goal, #l, avg, l[math.ceil(#l / 2)] or '-'))
end
print(('결말까지 %d명, 평균 %.1f판'):format(finished, finished > 0 and totalRuns / finished or 0))
