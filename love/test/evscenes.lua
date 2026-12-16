-- 사건 결과 컷씬: 사건 28종의 선택지마다, 사령관 9명마다 실제로 run.eventPick을 돌리고 장면을 만들어
-- 모든 줄이 글이고 말한 사람이 아는 사람(사령관·사건 인물·서술)이며 배경 그림이 있는지 본다. 무작위 결과(c.out)는 시드를 바꿔 양쪽 다.
-- 저장소 맨 위에서: luajit love/test/evscenes.lua
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local EV = require 'core.data.events'
local ES = require 'core.data.evscenes'
local SC = require 'core.data.scenes'
local U = require 'core.data.units'

local function deep(t) if type(t) ~= 'table' then return t end local o = {}; for k, v in pairs(t) do o[k] = deep(v) end return o end
local function exists(p) local f = io.open('love/' .. p, 'rb'); if f then f:close() return true end return false end

-- 모든 선택지가 고를 수 있는 상태: 골드·생명 넉넉, 배치·대기석·★3·보물·기본 아이템·증강체·테마
local function base(seed, cmd)
  local s = R.newRun({ unlocked = {} }, seed)
  s.queue, s.cmd = {}, cmd
  s.gold, s.lives, s.maxLives, s.round = 99, 3, 3, 9
  local ids = {}
  for _, t in ipairs(U.UNITS) do if t.cost == 2 and not t.theme then ids[#ids + 1] = t.id end end
  for i = 1, 3 do R.addUnit(s, ids[i], 1) end
  R.addUnit(s, ids[4], 3)
  s.units[#s.units + 1] = { id = s.nextId, tpl = ids[5], star = 2, items = {}, pos = nil, bonus = 0 }; s.nextId = s.nextId + 1
  s.items = { 'sword', 'crystal', 'crown' }
  s.augments = { 'gate_east', 'chain' }
  return s
end

local CMDS = { 'rian', 'smith', 'merchant', 'seer', 'drill', 'twin', 'lord', 'recruiter', 'resonator' }
local bad, scenes, lines = {}, 0, 0
local outs = {}
for _, ev in ipairs(EV.EVENTS) do
  for ci, c in ipairs(ev.choices) do
    for k, cmd in ipairs(CMDS) do
      for seed = 1, 6 do
        local s = base(seed * 7 + k, cmd)
        s.queue = { 'room' }; s.room = { kind = 'event', event = ev.id }
        local no = R.eventCan(s, ci)
        if no then bad[#bad + 1] = ev.id .. ' / ' .. c.label .. ': 고를 수 없음 (' .. no .. ')'; break end
        local e, info = R.eventPick(s, ci)
        assert(not e and info, ev.id .. ' eventPick')
        if info.out then outs[ev.id .. '/' .. c.label .. '/' .. info.out] = true end
        local sc = ES.build(s, info, ev)
        if not sc then bad[#bad + 1] = ev.id .. ' / ' .. c.label .. ' / ' .. tostring(info.out) .. ': 장면 없음'; break end
        if not exists('assets/art/' .. sc.bg .. '.png') then bad[#bad + 1] = ev.id .. ': 배경 없음 ' .. sc.bg end
        if #sc.lines < 2 then bad[#bad + 1] = ev.id .. ' / ' .. c.label .. ': 줄이 ' .. #sc.lines end
        scenes = scenes + 1
        for _, l in ipairs(sc.lines) do
          lines = lines + 1
          if type(l[2]) ~= 'string' or l[2] == '' or l[2]:find('%$') then bad[#bad + 1] = ev.id .. ': 빈 줄·치환 안 됨' end
          if l[1] ~= nil and not SC.WHO[l[1]] then bad[#bad + 1] = ev.id .. ': 모르는 사람 ' .. tostring(l[1]) end
        end
        if not info.out then break end -- 무작위 결과가 없으면 시드 하나로 충분
      end
    end
  end
end
-- 무작위 결과는 양쪽 다 나왔어야 한다
for _, k in ipairs({ 'well/10골드를 던진다/hit', 'well/10골드를 던진다/miss', 'tavern/팔씨름에 5골드를 건다/win', 'tavern/팔씨름에 5골드를 건다/lose' }) do
  if not outs[k] then bad[#bad + 1] = '결과가 한쪽만 나옴: ' .. k end
end
-- 사건 인물마다 이름·임시 그림
for id, n in pairs(ES.NPC) do if not exists('assets/cards/' .. n.temp .. '.png') then bad[#bad + 1] = 'NPC 임시 그림 없음 ' .. id end end
local nev = #EV.EVENTS
print(('사건 %d종 · 장면 %d개(사령관·결과별) · 줄 %d'):format(nev, scenes, lines))
if #bad > 0 then for _, b in ipairs(bad) do print('  ' .. b) end; os.exit(1) end
print('사건 컷씬 검사 통과')
