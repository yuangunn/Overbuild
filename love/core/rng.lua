-- 시드 고정 난수 (mulberry32). src/core/rng.ts와 같은 시드면 같은 수열이 나온다.
-- 상태 s는 부호 있는 32비트 정수 (TS판도 첫 뽑기 뒤엔 같다) → 저장 파일에 그대로 들어간다.
local bit = require 'bit'
local band, bor, bxor, rshift, lshift, tobit = bit.band, bit.bor, bit.bxor, bit.rshift, bit.lshift, bit.tobit
local floor = math.floor

local M = {}

-- Math.imul: 32비트 곱의 아래 32비트. double로 바로 곱하면 2^53을 넘어 아래 자리가 날아가므로 16비트로 쪼갠다
local function imul(a, b)
  local al, bl = band(a, 0xffff), band(b, 0xffff)
  return tobit(al * bl + lshift(tobit(rshift(a, 16) * bl + al * rshift(b, 16)), 16))
end
M.imul = imul

function M.mkRng(seed) return { s = tobit(seed) } end

function M.rand(r)
  local t = tobit(r.s + 0x6d2b79f5)
  r.s = t
  t = imul(bxor(t, rshift(t, 15)), bor(t, 1))
  t = bxor(t, t + imul(bxor(t, rshift(t, 7)), bor(t, 61)))
  local u = bxor(t, rshift(t, 14))
  if u < 0 then u = u + 4294967296 end
  return u / 4294967296
end
local rand = M.rand

function M.pick(r, a) return a[floor(rand(r) * #a) + 1] end

function M.pickW(r, a, w)
  local sum = 0
  for i = 1, #a do sum = sum + w(a[i]) end
  local v = rand(r) * sum
  for i = 1, #a do
    v = v - w(a[i])
    if v < 0 then return a[i] end
  end
  return a[#a]
end

function M.shuffle(r, a)
  for i = #a - 1, 1, -1 do
    local j = floor(rand(r) * (i + 1))
    a[i + 1], a[j + 1] = a[j + 1], a[i + 1]
  end
  return a
end

-- Math.hypot을 V8과 같은 방식으로 (최댓값으로 나눈 뒤 Kahan 합). sqrt(x*x+y*y)와 마지막 자리가 달라 전투가 갈라진다
function M.hypot(x, y)
  x, y = math.abs(x), math.abs(y)
  local m = x > y and x or y
  if m == math.huge then return m end
  if m == 0 then return 0 end
  local a, b = x / m, y / m
  local sum, comp = 0, 0
  local s = a * a - comp
  local p = sum + s
  comp = (p - sum) - s
  sum = p
  s = b * b - comp
  p = sum + s
  sum = p
  return math.sqrt(sum) * m
end

return M
