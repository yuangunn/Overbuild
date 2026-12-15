-- 뽑기 규칙 검사: luajit love/test/gacha.lua (love 폴더 기준 require)
package.path = './love/?.lua;' .. package.path
local G = require 'core.data.gacha'
local Meta = require 'core.meta'

local Rn = require 'core.rng'
local rs = Rn.mkRng(12345)
local function rnd() return Rn.rand(rs) end -- 게임과 같은 mulberry32

local NR = #G.RARITY
-- 0) 확률표: 합이 1이고, 한 명 확률은 등급이 오를수록 줄어든다
local sum, prev = 0, 1
for r = 1, NR do
  local d = G.RARITY[r]
  sum = sum + d.rate
  local each = d.rate / #G.byRarity(r)
  assert(each < prev, ('등급 %d 한 명 확률이 아래 등급보다 큼'):format(r))
  prev = each
end
assert(math.abs(sum - 1) < 1e-9, '확률 합 ' .. sum)

-- 1) 확률: 천장 없이 등급만 10만 번
local cnt, N = {}, 100000
for r = 1, NR do cnt[r] = 0 end
for _ = 1, N do local _, r = G.roll(rnd, 0); cnt[r] = cnt[r] + 1 end
for r = 1, NR do
  local p = cnt[r] / N
  assert(math.abs(p - G.RARITY[r].rate) < 0.01, ('등급 %d 확률 %.3f'):format(r, p))
end

-- 2) 천장·10연차 보장·증표: 별조각을 넉넉히 주고 10연차 500번
local m = Meta.default()
assert(m.shards == G.FIRST_SHARDS)
m.shards = 90 * 500
local since, maxSince, tokens = 0, 0, 0
for _ = 1, 500 do
  local res = assert(Meta.draw(m, 10, rnd))
  local rare = false
  for _, x in ipairs(res) do
    if x.rarity >= G.FLOOR10 then rare = true end
    since = x.rarity == NR and 0 or since + 1
    if since > maxSince then maxSince = since end
    if not x.new then assert(x.tokens == G.RARITY[x.rarity].token); tokens = tokens + x.tokens end
  end
  assert(rare, '10연차에 보장 등급 이상이 없음')
end
assert(maxSince < G.PITY, '천장 넘음: ' .. maxSince)
assert(m.tokens == tokens and m.shards == 0 and m.pulls == 5000)
for _, id in ipairs(G.POOL) do assert(Meta.owns(m, id), id .. ' 미해금') end

-- 3) 교환소
local m2 = Meta.default()
local EX = G.POOL[1] -- 교환할 수 있는 캐릭터 (웹판 불사조, 확장은 테마 유닛)
local price = G.RARITY[G.rarity(EX)].price
assert(Meta.exchange(m2, EX) == '증표가 부족합니다')
m2.tokens = price
assert(Meta.exchange(m2, EX) == nil and Meta.owns(m2, EX) and m2.tokens == 0)
assert(Meta.exchange(m2, EX) == '이미 해금했습니다')
assert(Meta.exchange(m2, 'ranger') == '교환할 수 없는 캐릭터입니다')
local m3 = Meta.default()
m3.shards = 0
assert(select(2, Meta.draw(m3, 1, rnd)) == '별조각이 부족합니다')

local ps = {}
for r = 1, NR do ps[r] = ('%s %.1f%%'):format(G.RARITY[r].name, cnt[r] / N * 100) end
print(('뽑기 검사 통과 (%d명): %s, 최장 무%s %d회, 증표 %d'):format(#G.POOL, table.concat(ps, ' '), G.RARITY[NR].name, maxSince, m.tokens))
