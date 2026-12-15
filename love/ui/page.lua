-- 첫 화면에서 들어가는 화면(위험도 계약·도감·나만의 영웅)의 공통 틀: 배경, 위 띠(뒤로·제목·오른쪽 알약), 마우스·Esc, 설명창
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Tip = require 'ui.tip'

local M = {}
local VW, VH = 960, 540
M.VW, M.VH = VW, VH
M.TXT, M.DIM, M.GOLD, M.BAD, M.GOOD, M.SKY = '#deeed6', '#8595a1', '#dad45e', '#d04648', '#6daa2c', '#6dc2ca'

local bg
function M.backdrop()
  if bg == nil then bg = love.filesystem.getInfo('assets/art/title.png') and lg.newImage('assets/art/title.png') or false end
  lg.setColor(1, 1, 1)
  if bg then lg.draw(bg, 0, 0, 0, VW / bg:getWidth(), VH / bg:getHeight()) end
  G.color('#140c1c', 0.84); lg.rectangle('fill', 0, 0, VW, VH)
end

-- 위 띠: 뒤로 단추 · 제목 · 오른쪽 알약 { { 글, 색 }, … } (오른쪽부터 놓는다)
function M.header(title, pills)
  G.grad('top', 0, 0, VW, 60, '#140c1c', 0.95)
  UI.button('back', 8, 8, 84, '← 뒤로')
  G.txt(title, 106, 22, 24, M.GOLD, 1, { align = 'left', stroke = '#442434' })
  local x = VW - 10
  for _, p in ipairs(pills or {}) do
    local w = G.tw(p[1], true) + 20
    x = x - w
    G.color('#140c1c', 0.85); lg.rectangle('fill', x, 10, w, 24)
    G.color(p[2] or M.DIM, 0.7); lg.rectangle('line', x + 0.5, 10.5, w - 1, 23)
    G.txt(p[1], x + w / 2, 22, 12, p[2] or M.TXT, 1)
    x = x - 6
  end
end

-- 탭 (도감·상점 공통): 고른 탭은 금색 테두리, 안 고른 탭도 테두리를 그어 상자가 보이게. col = 고른 탭 글자색
function M.tab(key, x, y, w, h, label, on, act, arg, col)
  G.color(on and '#30346d' or '#140c1c', on and 1 or 0.7); lg.rectangle('fill', x, y, w, h)
  G.color(on and M.GOLD or (UI.isHover(key) and '#597dce' or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, h - 1)
  G.txt(label, x + w / 2, y + h / 2, 12, on and (col or M.GOLD) or (UI.isHover(key) and M.TXT or M.DIM), 1)
  UI.hit({ x = x, y = y, w = w, h = h, act = act, arg = arg, key = key })
end

-- 올린 영역의 설명창 (run 없이 쓸 수 있는 것: 아이템·증강체·특성·공명). 영역에 rows가 있으면 그 행을 그대로
function M.tips(meta)
  local h = UI.hovered
  if not (h and (h.tip or h.rows)) then return end
  local rows = h.rows or Tip.rows(h.tip, nil, meta)
  if rows then Tip.place(rows, h.x, h.y, h.w, h.h, VW, VH) end
end

-- 화면 모듈에 마우스·Esc 처리를 붙인다: 누름은 mod.act(영역), act 'back'·Esc는 mod.act({ act = 'back' })
function M.input(mod)
  local press
  function mod.mousemoved(x, y) UI.mx, UI.my = x, y end
  function mod.mousepressed(x, y, b)
    UI.mx, UI.my = x, y
    if b ~= 1 then return end
    UI.down = true
    press = UI.at(x, y)
  end
  function mod.mousereleased(x, y, b)
    UI.mx, UI.my = x, y
    if b ~= 1 then return end
    UI.down = false
    local p = press
    press = nil
    local r = UI.at(x, y)
    if p and r and r.key == p.key and (p.act or p.key == 'field') then mod.act(p) end
  end
  local kp = mod.keypressed
  function mod.keypressed(k)
    if k == 'escape' then mod.act({ act = 'back' }) elseif kp then kp(k) end
  end
end

function M.toTitle()
  Sound.sfx('click')
  love.keyboard.setTextInput(false)
  Game = require 'ui.title'
  Game.enter()
end

return M
