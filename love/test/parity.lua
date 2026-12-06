-- TS판과 같은 결과가 나오는지: scripts/parity.ts가 낸 편성으로 Lua 전투를 돌려 값을 비트 단위로 견준다.
-- 저장소 맨 위에서: node scripts/parity.ts > love/test/cases.lua && luajit love/test/parity.lua
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local B = require 'core.battle'
local U = require 'core.data.units'
local T = require 'core.data.traits'
local EN = require 'core.data.enemies'
local R = require 'core.rng'

local cases = dofile(arg and arg[1] or 'love/test/cases.lua')
local ok, bad = 0, 0
for ci, c in ipairs(cases) do
  local ex, why = c.expect, nil
  local wave = EN.makeWave(c.r, R.mkRng(c.wseed), c.elites)
  if wave.label ~= ex.label or #wave.spawns ~= #ex.spawns then why = 'wave ' .. wave.label .. ' / ' .. ex.label end
  for i, sp in ipairs(ex.spawns) do
    local w = wave.spawns[i]
    if not why and (not w or w.tpl ~= sp.tpl or w.cell ~= sp.cell or w.mult ~= sp.mult or w.aff ~= sp.aff) then why = 'spawn ' .. i end
  end
  local mods = {}
  for _, x in ipairs(c.traits) do mods[#mods + 1] = T.TRAITS[x.id].mod(x.tier, x.x) end
  local b = B.new({ [0] = mods, [1] = {} }, c.seed)
  for _, u in ipairs(c.team) do local x, y = B.cellXY(u.cell, 0); b:add(U.UNIT[u.tpl], u.star, 0, x, y) end
  for _, sp in ipairs(wave.spawns) do
    local x, y = B.cellXY(sp.cell, 1)
    local f = b:add(EN.ENEMIES[sp.tpl], sp.star or 1, 1, x, y, sp.mult)
    if sp.aff then EN.applyAffix(f, sp.aff) end
    if sp.armor then f.armor = f.armor + sp.armor end
  end
  b:start()
  local trace = {}
  local k = 0
  while not b.done and k < 60 * 80 do
    b:step(B.STEP)
    if k % 60 == 59 then
      local s = 0
      for _, f in ipairs(b.fighters) do s = s + f.hp + f.x + f.y end
      trace[#trace + 1] = s
    end
    k = k + 1
  end
  if not why then
    for i, v in ipairs(ex.trace) do
      if trace[i] ~= v then why = ('%d초째부터 갈라짐 (%.17g / %.17g)'):format(i, trace[i] or -1, v); break end
    end
  end
  if not why and (b.win ~= ex.win or b.t ~= ex.t or #b.fighters ~= #ex.fighters) then why = 'result' end
  if not why then
    for i, e in ipairs(ex.fighters) do
      local f = b.fighters[i]
      if f.tpl.id ~= e.id or f.alive ~= e.alive or f.hp ~= e.hp or f.x ~= e.x or f.y ~= e.y or f.dealt ~= e.dealt or f.taken ~= e.taken then
        why = ('fighter %d %s hp %.17g / %.17g'):format(i, e.id, f.hp, e.hp)
        break
      end
    end
  end
  if why then
    bad = bad + 1
    if bad <= 8 then
      local ids = {}
      for _, u in ipairs(c.team) do ids[#ids + 1] = u.tpl .. u.star end
      print(('#%d R%d %s [%s]: %s'):format(ci, c.r, ex.label, table.concat(ids, ' '), why))
    end
  else ok = ok + 1 end
end
print(('같음 %d / %d'):format(ok, #cases))
if bad > 0 and os and os.exit then os.exit(1) end
