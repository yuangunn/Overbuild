-- 사령관 스킬·유물 균형: 효과 하나(또는 여럿)를 켜고 사령관을 정해 테마를 강제로 골라 공명 봇으로 N판씩 둔다.
-- 저장소 맨 위에서: luajit love/test/perks.lua [판 수] [사령관] [효과…]
--   효과: none · s<단계><L|R> (스킬, 예 s1L) · r_<유물 id>@<별> (예 r_purse@4). 여럿은 쉼표
-- 예: luajit love/test/perks.lua 300 merchant s1L,s2R
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local Bot = require 'test.bot'

local N, CMD = tonumber(arg[1]) or 300, arg[2] or 'rian'
local rec = { xp = 99999, picks = { 0, 0, 0, 0 }, relics = {} }
local inv = {}
for e in (arg[3] or 'none'):gmatch('[^,]+') do
  local t, side = e:match('^s(%d)([LR])$')
  if t then rec.picks[tonumber(t)] = side == 'L' and 1 or 2 end
  local id, star = e:match('^(r_[%w_]+)@(%d)$')
  if id then rec.relics[#rec.relics + 1] = id; inv[id] = { star = tonumber(star), shards = 0 } end
end
local GATES = { 'gate_plunder', 'gate_sanguo', 'gate_valhalla' }

local function play(gate, seed)
  local s = R.newRun({ unlocked = {}, cmds = { [CMD] = rec }, relics = inv }, seed)
  s.cmdChoices = { CMD }
  R.pickCmd(s, CMD)
  if s.queue[1] == 'theme' then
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
    Bot.round(s)
  end
  return s
end

local out, tot = {}, 0
for _, g in ipairs(GATES) do
  local win = 0
  for i = 1, N do if play(g, i).over == 'win' then win = win + 1 end end
  tot = tot + win / N
  out[#out + 1] = ('%s %.1f%%'):format(g:gsub('gate_', ''), win / N * 100)
end
print(('%-10s %-24s 평균 %.1f%% · %s'):format(CMD, arg[3] or 'none', tot / #GATES * 100, table.concat(out, ' · ')))
