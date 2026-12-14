-- 타이틀: 원정 시작 · 상점 · 나가기. 화면 전환은 전역 Game을 바꿔 끼운다 (main.lua가 Game에 입력·그리기를 넘긴다)
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Profile = require 'ui.profile'

local T = {}
local VW, VH = 960, 540
local bg, press

function T.enter()
  press = nil
  UI.toasts = {}
  Sound.bgm('peace')
end
T.start = T.enter

function T.act(r)
  local a = r.act
  if a == 'opt' or a == 'optClose' then return Settings.act(r) end
  Sound.sfx('click')
  if a == 'settings' then Settings.open = true; return end
  if a == 'run' then
    Game = require 'ui.prep'
    Game.start()
  elseif a == 'store' then
    Game = require 'ui.store'
    Game.enter(T)
  elseif a == 'quit' then
    love.event.quit()
  end
end

function T.update(dt)
  UI.updateToasts(dt)
  Sound.update(dt)
end

function T.draw()
  UI.begin()
  if bg == nil then bg = love.filesystem.getInfo('assets/art/title.png') and lg.newImage('assets/art/title.png') or false end
  lg.setColor(1, 1, 1)
  if bg then lg.draw(bg, 0, 0, 0, VW / bg:getWidth(), VH / bg:getHeight()) end
  G.color('#140c1c', 0.45); lg.rectangle('fill', 0, 0, VW, VH)
  G.txt('오버빌드', VW / 2, 150, 48, '#dad45e', 1, { stroke = '#442434' })
  G.txt('먼치킨 오토배틀러', VW / 2, 196, 12, '#deeed6', 1, { bold = false })
  local x, w = VW / 2 - 90, 180
  UI.button('run', x, 250, w, '원정 시작', { red = true })
  UI.button('store', x, 290, w, '상점')
  UI.button('settings', x, 330, w, '설정')
  UI.button('quit', x, 370, w, '나가기')
  local m = Profile.get()
  G.txt(('별조각 %d · 증표 %d · 해금 캐릭터 %d'):format(m.shards, m.tokens, #m.unlocked), VW / 2, 440, 12, '#8595a1', 1, { bold = false })
  if Settings.open then Settings.draw() end
  UI.drawToasts(true, 30)
end

function T.mousemoved(x, y) UI.mx, UI.my = x, y end
function T.mousepressed(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = true
  press = UI.at(x, y)
end
function T.mousereleased(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = false
  local p = press
  press = nil
  local r = UI.at(x, y)
  if p and r and r.key == p.key and p.act then T.act(p) end
end
function T.keypressed(k)
  if k == 'escape' then Settings.open = not Settings.open; return end
  if Settings.open then return end
  if k == 'return' or k == 'space' then T.act({ act = 'run' }) end
end

return T
