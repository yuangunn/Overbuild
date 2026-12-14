-- 시트 효과: assets/fx/<이름>.png (PixelFX에서 내보낸 프레임 격자) + assets/fx/meta.lua
-- 효과는 오른쪽을 보고 그려져 있고, 기준점(ox, oy)은 효과를 내는 몸의 발밑이다.
local lg = love.graphics
local M = {}
local ok, META = pcall(require, 'assets.fx.meta')
if not ok then META = {} end
local SHEET = {}

function M.get(name)
  if SHEET[name] == nil then
    local m, p = META[name], 'assets/fx/' .. name .. '.png'
    SHEET[name] = false
    if m and love.filesystem.getInfo(p) then
      local im = lg.newImage(p)
      im:setFilter('nearest', 'nearest')
      local qs = {}
      for i = 0, m.n - 1 do qs[i + 1] = lg.newQuad((i % m.cols) * m.w, math.floor(i / m.cols) * m.h, m.w, m.h, im:getDimensions()) end
      SHEET[name] = { im = im, qs = qs, m = m }
    end
  end
  return SHEET[name] or nil
end

-- t: 효과 시각(초). 끝을 넘으면 false
function M.draw(name, t, x, y, flip, a, rot)
  local s = M.get(name)
  if not s then return false end
  local m = s.m
  local i = math.floor(t * m.fps)
  if m.loop then i = i % m.n elseif i >= m.n then return false end
  lg.setColor(1, 1, 1, a or 1)
  lg.draw(s.im, s.qs[i + 1], math.floor(x + 0.5), math.floor(y + 0.5), rot or 0, flip and -1 or 1, 1, m.ox, m.oy)
  return true
end

return M
