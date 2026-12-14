-- 타이틀: 원정 시작 · 위험도 계약 · 일일 도전 · 도감 · 나만의 영웅 · 샌드박스 · 상점 · 설정 · 나가기.
-- 화면 전환은 전역 Game을 바꿔 끼운다 (main.lua가 Game에 입력·그리기를 넘긴다)
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Profile = require 'ui.profile'
local R = require 'core.run'
local H = require 'core.data.heat'
local A = require 'core.data.augments'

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
  elseif a == 'daily' then
    Game = require 'ui.prep'
    Game.start(nil, R.newDaily(os.date('%Y-%m-%d')))
  elseif a == 'pact' or a == 'codex' or a == 'heroes' then
    Game = require('ui.' .. a)
    Game.enter()
  elseif a == 'sandbox' then
    Game = require 'ui.prep'
    Game.startSandbox()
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
  G.txt('오버빌드', VW / 2, 92, 48, '#dad45e', 1, { stroke = '#442434' })
  G.txt('먼치킨 오토배틀러', VW / 2, 134, 12, '#deeed6', 1, { bold = false })
  local m = Profile.get()
  local heat = H.heatOf(m.heat)
  local today = os.date('%Y-%m-%d')
  local d = m.daily and m.daily.date == today and m.daily
  local x, w = VW / 2 - 150, 300
  UI.frame(x, 168, 1.5)
  UI.button('run', 0, 0, w / 1.5, '원정 시작', { red = true })
  UI.unframe()
  UI.button('pact', x, 220, w, '위험도 계약 · 위험도 ' .. heat .. (heat > 0 and ('  별조각 ×%.1f'):format(H.shardMult(heat)) or ''))
  UI.button('daily', x, 254, w, '일일 도전 · ' .. today:sub(6):gsub('-', '/') .. (d and (d.win and ('  클리어 (생명 ' .. d.lives .. ')') or ('  ' .. d.round .. '라운드')) or ''))
  local hw = (w - 8) / 2
  local nres = #A.RESONANCES
  UI.button('codex', x, 300, hw, ('도감 · 공명 %d/%d'):format(#m.found, nres))
  UI.button('heroes', x + hw + 8, 300, hw, '나만의 영웅 ' .. #(m.heroes or {}))
  UI.button('sandbox', x, 334, hw, '샌드박스')
  UI.button('store', x + hw + 8, 334, hw, '상점')
  UI.button('settings', x, 368, hw, '설정')
  UI.button('quit', x + hw + 8, 368, hw, '나가기')
  G.txt(('최고 %d라운드 · 클리어 %d회 · 원정 %d회%s'):format(m.best, m.wins, m.runs, m.endless > 0 and (' · 무한 원정 최고 ' .. m.endless .. '라운드') or ''), VW / 2, 430, 12, '#8595a1', 1, { bold = false })
  G.txt(('별조각 %d · 증표 %d · 해금 %d'):format(m.shards, m.tokens, #m.unlocked), VW / 2, 448, 12, '#8595a1', 1, { bold = false })
  if Settings.open then Settings.draw() end
  UI.drawToasts(VW - 4, 30)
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
