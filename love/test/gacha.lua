-- 뽑기 규칙 검사: luajit love/test/gacha.lua (love 폴더 기준 require)
package.path = './love/?.lua;' .. package.path
local G = require 'core.data.gacha'
local Meta = require 'core.meta'

local Rn = require 'core.rng'
local rs = Rn.mkRng(12345)
local function rnd() return Rn.rand(rs) end -- 게임과 같은 mulberry32

-- 1) 확률: 천장 없이 등급만 10만 번
local cnt, N = { 0, 0, 0 }, 100000
for _ = 1, N do local _, r = G.roll(rnd, 0); cnt[r] = cnt[r] + 1 end
for r = 1, 3 do
  local p = cnt[r] / N
  assert(math.abs(p - G.RARITY[r].rate) < 0.01, ('등급 %d 확률 %.3f'):format(r, p))
end

-- 2) 천장·10연차 보장·증표: 별조각을 넉넉히 주고 10연차 500번
local m = Meta.default()
m.shards = 90 * 500
local since, maxSince, tokens = 0, 0, 0
for _ = 1, 500 do
  local res = assert(Meta.draw(m, 10, rnd))
  local rare = false
  for _, x in ipairs(res) do
    if x.rarity >= 2 then rare = true end
    since = x.rarity == 3 and 0 or since + 1
    if since > maxSince then maxSince = since end
    if not x.new then assert(x.tokens == G.RARITY[x.rarity].token); tokens = tokens + x.tokens end
  end
  assert(rare, '10연차에 희귀 이상이 없음')
end
assert(maxSince < G.PITY, '천장 넘음: ' .. maxSince)
assert(m.tokens == tokens and m.shards == 0 and m.pulls == 5000)
for _, id in ipairs(G.POOL) do assert(Meta.owns(m, id), id .. ' 미해금') end

-- 3) 교환소
local m2 = Meta.default()
assert(Meta.exchange(m2, 'phoenix') == '증표가 부족합니다')
m2.tokens = 80
assert(Meta.exchange(m2, 'phoenix') == nil and Meta.owns(m2, 'phoenix') and m2.tokens == 0)
assert(Meta.exchange(m2, 'phoenix') == '이미 해금했습니다')
assert(Meta.exchange(m2, 'ranger') == '교환할 수 없는 캐릭터입니다')
assert(select(2, Meta.draw(Meta.default(), 1, rnd)) == '별조각이 부족합니다')

print(('뽑기 검사 통과: 일반 %.1f%% 희귀 %.1f%% 영웅 %.1f%%, 최장 무영웅 %d회, 증표 %d'):format(
  cnt[1] / N * 100, cnt[2] / N * 100, cnt[3] / N * 100, maxSince, m.tokens))
