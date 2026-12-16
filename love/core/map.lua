-- 지역 지도 (LÖVE판 확장, docs/PROGRESSION.md 5절).
-- 숲(2~4라운드)·폐허(6~9)·심연(11~14)의 갈림길을 지역마다 지점 그래프 한 장으로 만든다. 1·5·10·15라운드는 고정 전투·정예·보스(지역 입구와 끝의 성).
-- 지역의 갈림길 차례가 처음 올 때(사령관을 고른 뒤라 s.perks를 읽을 수 있다) 세계 난수로 만들어 s.map[지역]에 둔다. 평범한 표라 저장 JSON에 그대로 들어간다.
-- 갈림길 차례마다 지금 지점에서 이어진 다음 지점을 문 목록(s.paths)으로 내놓아 pickPath·roomWave·사건 고르기·전투력 미리보기가 그대로 돈다.
local Rn = require 'core.rng'
local rand, pickW = Rn.rand, Rn.pickW
local min = math.min

local M = {}
M.ZONES = { { 2, 3, 4 }, { 6, 7, 8, 9 }, { 11, 12, 13, 14 } }
M.CASTLE = { 5, 10, 15 }
M.NAME = { '숲', '폐허', '심연' }
M.REST = 2.5 -- 휴식처 가중치 배율: 지도는 갈림길마다 고를 지점이 평균 2개라 휴식처가 덜 보인다 (봇 600판: ×1 83.8%, ×2.5 87.0%, 지도 없는 문 85.3%)
M.ROWS = 4 -- 지점 세로 자리 (열마다 2~4개를 고르게 놓는다)
local COMBAT = { fight = true, elite = true, treasure = true }
local PEACE2 = { shop = true, rest = true } -- 연달아 오지 않는다

function M.zoneOf(r) return r >= 1 and (r <= 5 and 1 or r <= 10 and 2 or r <= 15 and 3) or nil end
function M.colOf(z, r) for c, x in ipairs(M.ZONES[z]) do if x == r then return c end end end
local function perk(s, k) return s.perks and s.perks[k] or 0 end

-- 열 크기: 첫 열 3(지금의 문 셋), 나머지 2~4. 두 열 사이는 엇갈리지 않게 이을 수 있는 최대(m+n−1개)를 위아래로 훑으며 잇는다.
-- 훑는 순서를 넷 뽑아 '갈래가 하나뿐인 지점'이 가장 적은 것을 쓴다 (길 셋을 긋는 방식은 갈림길의 60%가 외길이었다)
local function sweep(rng, m, n)
  local best, bestOne
  for _ = 1, 4 do
    local i, j, e, deg = 1, 1, { { 1, 1 } }, { 1 }
    for k = 2, m do deg[k] = 0 end
    while i < m or j < n do
      if i == m or (j < n and rand(rng) < 0.5) then j = j + 1 else i = i + 1 end
      e[#e + 1] = { i, j }
      deg[i] = deg[i] + 1
    end
    local one = 0
    for k = 1, m do if deg[k] == 1 then one = one + 1 end end
    if not best or one < bestOne then best, bestOne = e, one end
  end
  return best
end
local function shape(rng, n)
  local cols = {}
  for c = 1, n do
    local k = c == 1 and 3 or pickW(rng, { 2, 3, 4 }, function(x) return x == 2 and 1 or x == 3 and 3 or 2 end)
    cols[c] = {}
    for i = 1, k do cols[c][i] = { row = k == 1 and (M.ROWS + 1) / 2 or 1 + (i - 1) * (M.ROWS - 1) / (k - 1), nx = {} } end
  end
  for c = 1, n - 1 do
    for _, e in ipairs(sweep(rng, #cols[c], #cols[c + 1])) do local a = cols[c][e[1]]; a.nx[#a.nx + 1] = e[2] end
  end
  return cols
end

-- weights(r) = { { 종류, 가중치 } ... } (run.lua 갈림길과 같은 표), bonusOf(r) = 전투 문 보너스 하나
function M.make(s, z, rng, weights, bonusOf)
  local rounds = M.ZONES[z]
  local cols = shape(rng, #rounds)
  local function parents(c, i)
    if c == 1 then return nil end
    local out = {}
    for _, a in ipairs(cols[c - 1]) do for _, j in ipairs(a.nx) do if j == i then out[#out + 1] = a end end end
    return out
  end
  local function siblings(c, i) -- 같은 부모에서 갈라지는 지점 (첫 열은 입구에서 모두)
    if c == 1 then return cols[1] end
    local out = {}
    for _, a in ipairs(parents(c, i)) do for _, j in ipairs(a.nx) do if j ~= i then out[#out + 1] = cols[c][j] end end end
    return out
  end
  local function clash(c, i, k) -- 이 지점을 k로 바꾸면 겹치는 형제 수
    local n = 0
    for _, x in ipairs(siblings(c, i)) do if x.k == k then n = n + 1 end end
    return n
  end
  local function recast(c, i, kinds) -- kinds 중 형제와 가장 덜 겹치는 종류로 (앞의 것 먼저)
    local best, bn
    for _, k in ipairs(kinds) do local n = clash(c, i, k); if not bn or n < bn then best, bn = k, n end end
    cols[c][i].k = best
  end
  local function at(nd) for c, col in ipairs(cols) do for i, x in ipairs(col) do if x == nd then return c, i end end end end
  for c, r in ipairs(rounds) do
    local w = weights(r)
    for i, nd in ipairs(cols[c]) do
      local used, peace = {}, false -- 형제 지점이 이미 쓴 종류(몇 번), 부모가 상인·휴식인지
      for _, x in ipairs(siblings(c, i)) do if x.k then used[x.k] = (used[x.k] or 0) + 1 end end
      for _, a in ipairs(parents(c, i) or {}) do if PEACE2[a.k] then peace = true end end
      local cand, least = {}, math.huge
      for _, x in ipairs(w) do if x[2] > 0 and not (peace and PEACE2[x[1]]) then least = min(least, used[x[1]] or 0) end end
      for _, x in ipairs(w) do if x[2] > 0 and not (peace and PEACE2[x[1]]) and (used[x[1]] or 0) == least then cand[#cand + 1] = x end end
      nd.k = #cand > 0 and pickW(rng, cand, function(x) return x[2] end)[1] or 'fight' -- 다 겹치면 가장 덜 겹치는 종류
    end
  end
  -- 지역마다 정예 조우 하나 이상(3라운드부터), 보물 창고 1~2개
  local function all(f) local o = {}; for c, col in ipairs(cols) do for _, nd in ipairs(col) do if f(nd, rounds[c]) then o[#o + 1] = nd end end end; return o end
  if #all(function(nd) return nd.k == 'elite' end) == 0 then
    local f = all(function(nd, r) return r >= 3 and nd.k == 'fight' end)
    if #f == 0 then f = all(function(nd, r) return r >= 3 end) end
    if #f > 0 then f[math.floor(rand(rng) * #f) + 1].k = 'elite' end
  end
  local tr = all(function(nd) return nd.k == 'treasure' end)
  if #tr == 0 then
    local f = all(function(nd) return nd.k == 'fight' end)
    if #f > 1 then f[math.floor(rand(rng) * #f) + 1].k = 'treasure' end
  end
  for i = 3, #tr do local c, j = at(tr[i]); recast(c, j, { 'fight', 'event' }) end
  -- 갈라지는 지점 가운데 싸우는 곳이 늘 하나 이상 (지금의 '싸울 문은 늘 하나 이상'). 바꿔도 덜 겹치는 지점·종류로
  for c, r in ipairs(rounds) do
    local groups = c == 1 and { cols[1] } or {}
    if c > 1 then for _, a in ipairs(cols[c - 1]) do local g = {}; for _, j in ipairs(a.nx) do g[#g + 1] = cols[c][j] end; groups[#groups + 1] = g end end
    for _, g in ipairs(groups) do
      local any = false
      for _, nd in ipairs(g) do if COMBAT[nd.k] then any = true end end
      if not any then
        local best, bn, bk
        for _, nd in ipairs(g) do
          local _, i = at(nd)
          for _, k in ipairs(r >= 3 and { 'fight', 'elite' } or { 'fight' }) do
            local n = clash(c, i, k)
            if not bn or n < bn then best, bn, bk = i, n, k end
          end
        end
        cols[c][best].k = bk
      end
    end
  end
  -- 보너스: 전투는 늘 하나, 다른 지점은 perks.doorBonus% 확률
  for c, col in ipairs(cols) do
    for _, nd in ipairs(col) do
      if nd.k == 'fight' or rand(rng) * 100 < perk(s, 'doorBonus') then nd.bonus = bonusOf(rounds[c]) end
    end
  end
  return { z = z, cols = cols }
end

-- r라운드 갈림길에 고를 수 있는 지점들: 지금 지점에서 이어진 것 (지역 입구면 첫 열 전부)
function M.reach(zm, c)
  local at = zm.at
  if c > 1 and at and at.c == c - 1 and zm.cols[at.c][at.i] then return zm.cols[at.c][at.i].nx end
  local all = {}
  for i in ipairs(zm.cols[c]) do all[i] = i end
  return all
end

-- 몇 열 앞까지 무엇이 보이나: 1 = 종류·보너스·전투력, 2 = 종류만, 그 뒤는 '?' (perks.vision만큼 넓어진다)
function M.sight(s, d)
  local v = perk(s, 'vision')
  if d <= 1 + v then return 2 elseif d <= 2 + v then return 1 end
  return 0
end

return M
