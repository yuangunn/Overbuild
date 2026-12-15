-- 전투 보기용 편성: 시드 하나로 라운드·편성·아이템·증강체를 정한다 (같은 시드 = 같은 전투). 그래픽 없이도 쓴다
local R = require 'core.run'
local U = require 'core.data.units'
local A = require 'core.data.augments'
local I = require 'core.data.items'
local EN = require 'core.data.enemies'
local Rn = require 'core.rng'
local Meta = require 'core.meta'
local floor, max, min = math.floor, math.max, math.min

local M = {}
local ALL = {}
for i, u in ipairs(Meta.UNLOCKS) do ALL[i] = u.id end

M.SUMMON = { -- id, 별, 칸(열*4+줄), 아이템
  { 'paladin', 2, 9, { 'helm' } }, { 'necromancer', 2, 6, { 'wellspring', 'crystal' } }, { 'bonepriest', 2, 4, { 'wellspring' } },
  { 'spiderqueen', 2, 7, { 'wellspring' } }, { 'beastmaster', 2, 5, { 'crystal' } }, { 'pharaoh', 2, 1, { 'wellspring', 'crystal' } },
  { 'krakenlord', 2, 2, { 'wellspring' } }, { 'sprout', 2, 0, {} },
}

function M.zoneOf(s)
  local boss = s.wave.kind == 'boss'
  for _, sp in ipairs(s.wave.spawns) do if EN.ENEMIES[sp.tpl] and EN.ENEMIES[sp.tpl].boss then boss = true end end
  return boss and 3 or s.round <= 5 and 0 or s.round <= 10 and 1 or 2
end

-- 돌려주는 값: 런 상태 s, 공명 컷인 정보 res ({ id, name, ids = { 짝 A, 짝 B, 공명 } })
-- opts.team = { 유닛 id… } 앞자리부터 이 유닛으로, opts.elite = 이 라운드 정예·보스 id
function M.build(seed, round, opts)
  opts = opts or {}
  local g = Rn.mkRng(seed)
  local s = R.newRun({ unlocked = ALL }, seed)
  local r = round or 1 + floor(Rn.rand(g) * 15)
  s.round = r
  if opts.elite then s.elites[r] = opts.elite end
  s.wave = EN.makeWave(r, g, s.elites)
  -- 증강체 1~4개, 절반은 공명 짝을 하나 더
  local augs = {}
  local function addAug(id) for _, x in ipairs(augs) do if x == id then return end end augs[#augs + 1] = id end
  for _ = 1, 1 + floor(Rn.rand(g) * 4) do addAug(Rn.pick(g, A.AUGMENTS).id) end
  if Rn.rand(g) < 0.5 then for _, p in ipairs(Rn.pick(g, A.RESONANCES).pair) do addAug(p) end end
  s.augments = augs
  -- 유닛: 라운드가 높을수록 많고 별이 높다. 근접은 앞줄(col 2)부터
  local n = min(8, 3 + floor(r / 3) + floor(Rn.rand(g) * 2))
  local team = {}
  for i = 1, n do
    local st = 1
    if Rn.rand(g) < r / 18 then st = 2 end
    if Rn.rand(g) < r / 70 then st = 3 end
    local items = {}
    for _ = 1, floor(Rn.rand(g) * 3) do items[#items + 1] = Rn.rand(g) < 0.5 and Rn.pick(g, I.ITEMS).id or Rn.pick(g, I.COMBOS).id end
    team[i] = { tpl = Rn.pick(g, U.UNITS), star = st, items = items }
  end
  for i, id in ipairs(opts.team or {}) do if team[i] and U.UNIT[id] then team[i].tpl = U.UNIT[id] end end
  table.sort(team, function(a, b) return a.tpl.range < b.tpl.range end)
  local cells = {}
  for col = 2, 0, -1 do for _, row in ipairs(Rn.shuffle(g, { 0, 1, 2, 3 })) do cells[#cells + 1] = col * 4 + row end end
  s.units = {}
  for i, u in ipairs(team) do s.units[i] = { id = i, tpl = u.tpl.id, star = u.star, items = u.items, pos = cells[i], bonus = 0 } end
  s.nextId = n + 1
  s.bonusSlots = max(0, n - (R.levelOf(s.xp).lv + 2))
  if opts.team and opts.team[1] == 'summon' then -- 소환 난사: 소환사 6명·강령술사·성기사 + 마나 폭주·끝없는 샘·마나 수정 (love/test/crowd.lua)
    s.units = {}
    for i, u in ipairs(M.SUMMON) do s.units[i] = { id = i, tpl = u[1], star = u[2], pos = u[3], items = u[4], bonus = 0 } end
    s.nextId, s.augments, s.bonusSlots = #M.SUMMON + 1, { 'manasurge' }, 8
  end
  local res = {}
  for _, x in ipairs(R.activeRes(s)) do res[#res + 1] = { id = x.id, name = x.name, ids = { x.pair[1], x.pair[2], x.id } } end
  return s, res
end

return M
