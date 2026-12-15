-- UI 부품: 생성한 세미도트 틀(assets/ui/*.png)로 패널·툴팁·버튼·카드·토스트·배너·칸을 그린다.
-- 도트가 고르게 보이도록 늘리지 않고, 9분할의 변·가운데는 원본 가운데 띠를 반복해 깐다. 틀 그림이 없으면 단색 상자로 대신한다.
local lg = love.graphics
local G = require 'ui.gfx'
local Spr = require 'ui.sprites'
local floor, min, max = math.floor, math.min, math.max

local M = {}

local cache, quads = {}, {}
function M.img(name)
  if cache[name] == nil then
    local p = 'assets/ui/' .. name .. '.png'
    local im = love.filesystem.getInfo(p) and lg.newImage(p) or false
    if im then im:setFilter('nearest', 'nearest') end
    cache[name] = im
  end
  return cache[name] or nil
end
local function q(im, x, y, w, h)
  local k = ('%s:%d:%d:%d:%d'):format(tostring(im), x, y, w, h)
  if not quads[k] then quads[k] = lg.newQuad(x, y, w, h, im:getDimensions()) end
  return quads[k]
end
-- 원본 (sx,sy,sw,sh)를 (dx,dy,dw,dh)에 반복해 깐다
local function tile(im, sx, sy, sw, sh, dx, dy, dw, dh)
  if sw <= 0 or sh <= 0 or dw <= 0 or dh <= 0 then return end
  local y = 0
  while y < dh do
    local hh = min(sh, dh - y)
    local x = 0
    while x < dw do
      local ww = min(sw, dw - x)
      lg.draw(im, q(im, sx, sy, ww, hh), dx + x, dy + y)
      x = x + ww
    end
    y = y + hh
  end
end

-- 9분할: 모서리 c픽셀은 그대로, 변은 원본 변 가운데 e픽셀 띠를, 가운데는 원본 가운데 조각을 반복
-- plain이면 변 띠를 가운데(장식) 대신 모서리 바로 옆 민 조각에서 가져온다
function M.nine(name, x, y, w, h, c, e, plain)
  local x2, y2 = floor(x + w + 0.5), floor(y + h + 0.5) -- 끝을 따로 반올림해야 소수 폭에서 조각 사이가 벌어지지 않는다
  x, y = floor(x + 0.5), floor(y + 0.5)
  w, h = x2 - x, y2 - y
  local im = M.img(name)
  if not im then
    G.color('#140c1c', 0.92); lg.rectangle('fill', x, y, w, h)
    G.color('#8595a1'); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, h - 1)
    return
  end
  lg.setColor(1, 1, 1) -- 앞에서 쓴 글자색·반투명이 틀에 물들지 않게
  local iw, ih = im:getDimensions()
  c = c or floor(min(iw, ih) / 4)
  e = e or 8
  local mx, my = floor(iw / 2 - e / 2), floor(ih / 2 - e / 2)
  if plain then mx, my = c, c end
  lg.draw(im, q(im, 0, 0, c, c), x, y)
  lg.draw(im, q(im, iw - c, 0, c, c), x + w - c, y)
  lg.draw(im, q(im, 0, ih - c, c, c), x, y + h - c)
  lg.draw(im, q(im, iw - c, ih - c, c, c), x + w - c, y + h - c)
  tile(im, mx, 0, e, c, x + c, y, w - 2 * c, c)
  tile(im, mx, ih - c, e, c, x + c, y + h - c, w - 2 * c, c)
  tile(im, 0, my, c, e, x, y + c, c, h - 2 * c)
  tile(im, iw - c, my, c, e, x + w - c, y + c, c, h - 2 * c)
  local cs = min(16, iw - 2 * c, ih - 2 * c)
  tile(im, floor(iw / 2 - cs / 2), floor(ih / 2 - cs / 2), cs, cs, x + c, y + c, w - 2 * c, h - 2 * c)
end

-- 가로 3분할 (버튼·토스트·배너): 양 끝 c픽셀은 그대로, 가운데는 원본 가운데 띠를 반복. 높이는 원본 그대로
function M.three(name, x, y, w, c)
  local im = M.img(name)
  if not im then return false end
  local iw, ih = im:getDimensions()
  c = c or floor(ih / 2)
  local x2 = floor(x + w + 0.5) -- 끝을 따로 반올림 (소수 폭이면 가운데 띠와 오른쪽 끝 사이에 틈이 생긴다)
  x, y = floor(x + 0.5), floor(y + 0.5)
  w = max(x2 - x, 2 * c)
  lg.draw(im, q(im, 0, 0, c, ih), x, y)
  lg.draw(im, q(im, iw - c, 0, c, ih), x + w - c, y)
  tile(im, floor(iw / 2 - 4), 0, 8, ih, x + c, y, w - 2 * c, ih)
  return true, ih
end

function M.panel(x, y, w, h, wood) M.nine(wood and 'panel_wood' or 'panel', x, y, w, h, 24, 16, true) end -- 돌 틀 변 가운데 금 장식을 반복하면 사슬처럼 보인다
function M.tooltip(x, y, w, h) M.nine('tooltip', x, y, w, h, 12, 6) end

-- 버튼: state = nil·'hover'·'down'·'off'. 높이는 틀 그림 높이(28)
function M.button(x, y, w, label, o)
  o = o or {}
  local state = o.state
  local dy = state == 'down' and 1 or 0
  local tint = state == 'off' and 0.45 or state == 'down' and 0.85 or 1
  lg.setColor(tint, tint, tint)
  local ok, h = M.three(o.red and 'button_red' or 'button', x, y + dy, w, 12)
  h = h or 28
  if not ok then
    G.color(o.red and '#d04648' or '#442434', tint); lg.rectangle('fill', x, y + dy, w, h)
  end
  if state == 'hover' then
    lg.setBlendMode('add'); lg.setColor(1, 1, 1, 0.12)
    lg.rectangle('fill', x + 4, y + 3, w - 8, h - 6)
    lg.setBlendMode('alpha')
  end
  lg.setColor(1, 1, 1)
  G.txt(label, x + w / 2, y + dy + h / 2, 12, state == 'off' and '#8595a1' or '#deeed6', 1)
  return h
end

-- 증강체 카드 틀 (144×192). rarity 1·2·3 = 실버·골드·프리즘
local CARD = { 'card_silver', 'card_gold', 'card_prism' }
local CARD_FILL = { '#1c2050', '#4a1416', '#2a0f3a' } -- 속이 빈 틀(골드)도 있어 바탕을 먼저 깐다
function M.card(rarity, x, y, glow, alpha)
  alpha = alpha or 1
  local im = M.img(CARD[rarity])
  G.color(CARD_FILL[rarity], alpha); lg.rectangle('fill', x + 8, y + 8, M.CARD_W - 16, M.CARD_H - 16)
  lg.setColor(1, 1, 1, alpha)
  if im then lg.draw(im, floor(x), floor(y)) else M.nine('panel', x, y, 144, 192, 24) end
  if glow then
    lg.setBlendMode('add'); G.color(glow, 0.18 * alpha); lg.rectangle('fill', x + 6, y + 6, M.CARD_W - 12, M.CARD_H - 12); lg.setBlendMode('alpha')
  end
end
M.CARD_W, M.CARD_H = 144, 192

-- 상점 유닛 카드 틀 (원본 72×92를 9분할로 w×h에). 가격 1·2·3
M.SHOP_W, M.SHOP_H = 100, 128
function M.shopCard(cost, x, y, w, h)
  M.nine('shop_' .. min(5, max(1, cost)), x, y, w or M.SHOP_W, h or M.SHOP_H, 14, 8)
end

-- 토스트: 양피지 띠 위에 한 줄 (icon이 있으면 글 앞에 16px 아이콘)
-- align = 'right'면 x가 오른쪽 끝, slide는 오른쪽에서 밀려 들어오는 거리
function M.toastW(text, icon) return G.tw(text, true) + 44 + (icon and 18 or 0) end
function M.toast(text, x, y, alpha, icon, align, slide, minW)
  local tw = G.tw(text, true)
  local w = math.max(minW or 0, M.toastW(text, icon))
  if align == 'right' then x = x - w / 2 + (slide or 0) end
  lg.setColor(1, 1, 1, alpha or 1)
  local ok, h = M.three('toast', x - w / 2, y, w, 18)
  if not ok then G.color('#140c1c', 0.9 * (alpha or 1)); lg.rectangle('fill', x - w / 2, y, w, 28); h = 28 end
  local tx = x - tw / 2 + (icon and 9 or 0)
  if icon then lg.setColor(1, 1, 1, alpha or 1); Spr.icon(icon, tx - 11, y + h / 2, 16) end
  G.txt(text, tx, y + h / 2, 12, '#442434', alpha or 1, { stroke = false, align = 'left' })
  return h
end

-- 제목 띠
function M.banner(text, x, y, w)
  lg.setColor(1, 1, 1)
  local ok, h = M.three('banner', x - w / 2, y, w, 40)
  G.txt(text, x, y + 23, 24, '#dad45e', 1, { stroke = '#442434' }) -- 빨간 바탕(그림 10~36줄)의 가운데
end

function M.slot(x, y)
  local im = M.img('slot')
  lg.setColor(1, 1, 1)
  if im then lg.draw(im, floor(x), floor(y)) else G.color('#30346d'); lg.rectangle('fill', x, y, 36, 36) end
end

return M
