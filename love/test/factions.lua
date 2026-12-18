-- 사령관 진영 규칙 검사 (확장): 출신 넷·다시 뽑기·대장장이 다시 벼리기·금화 상인 골드 보너스·교관 패배 성장
-- 저장소 맨 위에서: luajit love/test/factions.lua
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local R = require 'core.run'
local C = require 'core.data.commanders'
local I = require 'core.data.items'
local U = require 'core.data.units'
local Deck = require 'core.deck'

local META = { unlocked = {}, gacha = false }
local deck = Deck.default(META)
local function run(cmd, seed) return R.newRun(META, seed or 7, { cmd = cmd, deck = deck }) end
local function set(l) local c = {}; for _, x in ipairs(l) do c[#c + 1] = x end; table.sort(c); return table.concat(c, ',') end

-- 출신 넷: 고정 둘 포함, 겹치지 않음, 상점은 이번 판 출신(또는 출신 없음)만
for _, c in ipairs(C.COMMANDERS) do
  for seed = 1, 20 do
    local s = run(c.id, seed)
    assert(#s.origins == 4, c.id)
    local seen = {}
    for _, o in ipairs(s.origins) do assert(not seen[o], 'dup ' .. o); seen[o] = true end
    for _, o in ipairs(c.origins) do assert(seen[o], c.id .. ' missing fixed ' .. o) end
    for _, t in ipairs(R.shopPool(s)) do
      local ok, any = false, false
      for _, tr in ipairs(t.traits) do if R.includes(R.ORIGINS, tr) then any = true; ok = ok or seen[tr] end end
      assert(ok or not any, c.id .. ' pool has ' .. t.id)
    end
  end
end
assert(R.newRun(META, 7, { cmd = 'smith', deck = deck, allOrigins = true }).origins == nil)

-- 다시 뽑기: 1라운드 한 번, 고정은 그대로, 묶음은 바뀜
local s = run('lord')
local before = set(s.origins)
assert(R.rerollOrigins(s))
assert(set(s.origins) ~= before)
for _, o in ipairs(C.CMD.lord.origins) do assert(R.includes(s.origins, o)) end
assert(not R.rerollOrigins(s), 'second reroll')

-- 대장장이: 같은 등급으로, 라운드에 한 번, 보물·도구는 안 됨
s = run('smith')
s.items = { I.ITEMS[1].id, I.COMBOS[1].id, I.REMOVER }
assert(R.forgeLeft(s) == 1)
local new = R.reforge(s, 1)
assert(new and new ~= I.ITEMS[1].id and R.forgeKind(new) == I.ITEMS, 'base → base')
assert(R.forgeLeft(s) == 0 and not R.reforge(s, 2), 'once per round')
s.forgeUses = nil
assert(R.forgeKind(R.reforge(s, 2)) == I.COMBOS, 'combo → combo')
s.forgeUses = nil
assert(not R.reforge(s, 3), 'tool')
assert(R.forgeLeft(run('lord')) == 0)

-- 금화 상인: 골드 10마다 3%, 최대 15%. 다른 사령관은 0
s = run('merchant')
s.gold = 37; assert(R.hoardPct(s) == 9)
s.gold = 999; assert(R.hoardPct(s) == 15)
s = run('seer'); s.gold = 50; assert(R.hoardPct(s) == 0)

-- 교관: 지면 배치 유닛 +5%, 이기면 그대로
s = run('drill')
local u = { id = 1, tpl = deck[1], star = 1, items = {}, pos = 0, bonus = 0 }
s.units = { u }
local function fake(win) return { win = win, kind = 'normal', counts = {}, maxHit = 0 } end
local sum0 = R.summarize
R.summarize = function(_, b) return { win = b.win, kind = 'normal', loot = 0, growth = 0, counts = {} } end
R.endBattle(s, fake(true)); assert(u.bonus == 0, 'win grows ' .. u.bonus)
R.endBattle(s, fake(false)); assert(math.abs(u.bonus - R.DRILL_LOSS) < 1e-9, 'loss ' .. u.bonus)
R.summarize = sum0

print('사령관 진영 검사 통과')
