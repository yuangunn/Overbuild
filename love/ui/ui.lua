-- 즉시 모드 입력: 그릴 때마다 누를 수 있는 영역을 등록하고, 마우스 사건은 앞 프레임에 등록된 영역으로 판정한다.
-- 영역 = { x, y, w, h, key, act, arg, tip, drop, drag }. 나중에 등록한 것이 위에 있다.
--   act·arg: 눌렀을 때 할 일 / tip: 올리면 보일 설명창 키 / drop: 끌어 놓을 자리 종류 / drag: 끌 수 있는 것 { 'unit', id } · { 'item', i }
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'

local M = { regions = {}, prev = {}, mx = -100, my = -100, down = false, hoverKey = nil, toasts = {} }

function M.begin()
  M.prev, M.regions = M.regions, {}
  local r = M.at(M.mx, M.my)
  M.hoverKey = r and r.key
  M.hovered = r
end

function M.hit(r)
  r.key = r.key or ((r.act or r.drop or 'r') .. ':' .. tostring(r.arg))
  M.regions[#M.regions + 1] = r
  return r
end

-- 이 아래는 누르지 못하게 막는다 (창을 띄울 때)
function M.block() M.hit({ x = -1e4, y = -1e4, w = 3e4, h = 3e4, key = 'block' }) end

local function inside(r, x, y) return x >= r.x and x < r.x + r.w and y >= r.y and y < r.y + r.h end
function M.at(x, y, pred)
  local list = M.prev
  for i = #list, 1, -1 do
    local r = list[i]
    if inside(r, x, y) then
      if not pred then return r end
      if r.key == 'block' then return nil end
      if pred(r) then return r end
    end
  end
end
function M.isHover(key) return M.hoverKey == key end

-- 버튼: 올림·누름·꺼짐 상태를 스스로 정한다. 돌려주는 값 = 높이
function M.button(key, x, y, w, label, o)
  o = o or {}
  local hov = M.hoverKey == key
  local state = o.off and 'off' or hov and (M.down and 'down' or 'hover') or nil
  local h = K.button(x, y, w, label, { red = o.red, state = state })
  M.hit({ x = x, y = y, w = w, h = h, key = key, act = not o.off and (o.act or key) or nil, arg = o.arg, tip = o.tip })
  return h
end

-- ── 토스트: 오른쪽 위에 쌓이고 2.4초(큰 것 3.6초) 뒤 사라진다. 세 개까지, 같은 글이 또 오면 합쳐 ×n
function M.toast(text, big, icon)
  for _, t in ipairs(M.toasts) do
    if t.base == text then t.n = t.n + 1; t.text = text .. ' ×' .. t.n; t.t = math.min(t.t, 0.12); return end
  end
  table.insert(M.toasts, { base = text, text = text, n = 1, t = 0, life = big and 3.6 or 2.4, icon = icon })
  while #M.toasts > 3 do table.remove(M.toasts, 1) end
end
function M.updateToasts(dt)
  for i = #M.toasts, 1, -1 do
    local t = M.toasts[i]
    t.t = t.t + dt
    if t.t >= t.life then table.remove(M.toasts, i) end
  end
end
function M.drawToasts(right, y0)
  for i, t in ipairs(M.toasts) do
    local a = math.min(1, t.t / 0.12, (t.life - t.t) / 0.3)
    K.toast(t.text, right, y0 + (i - 1) * 30, a, t.icon, 'right', (1 - math.min(1, t.t / 0.12)) * 12)
  end
end

return M
