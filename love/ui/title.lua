-- 타이틀: 원정 시작 · 위험도 계약 · 일일 도전 · 도감 · 전당 · 나만의 영웅 · 샌드박스 · 상점 · 설정 · 크레딧 · 나가기.
-- 화면 전환은 전역 Game을 바꿔 끼운다 (main.lua가 Game에 입력·그리기를 넘긴다)
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Profile = require 'ui.profile'
local R = require 'core.run'
local H = require 'core.data.heat'
local A = require 'core.data.augments'
local Save = require 'ui.save'
local VERSION = require 'version'
local Story = require 'core.story'

local T = {}
local VW, VH = 960, 540
local bg, press
local resumeInfo -- 이어할 원정의 라운드 (첫 화면에 들어올 때 한 번 읽는다)

function T.enter()
  press = nil
  require('ui.heroes').register()
  local s = Save.hasRun() and Save.loadRun()
  resumeInfo = s and ('R' .. s.round .. (s.daily and ' · 일일 도전' or '')) or nil
  UI.toasts = {}
  Sound.bgm('title') -- 메뉴 화면(도감·상점·출정 준비 …)은 곡을 바꾸지 않아 이 곡이 이어진다
end
T.start = T.enter

function T.act(r)
  local a = r.act
  if a == 'opt' or a == 'optClose' then return Settings.act(r) end
  Sound.sfx('click')
  if a == 'settings' then Settings.open = true; return end
  local feat = { pact = 'pact', daily = 'daily', store = 'store', sandbox = 'sandbox', heroes = 'heroes', hall = 'hall' }
  if feat[a] and not Story.feat(Profile.get(), feat[a]) then return end -- 이야기에서 아직 열리지 않은 메뉴
  if (a == 'run' or a == 'daily') and not Save.discardOk(a) then UI.toast(Save.DISCARD_MSG); return end
  if a == 'resume' then
    require('ui.heroes').register() -- 나만의 영웅이 든 원정
    local s = Save.loadRun()
    if not s then UI.toast('이어할 수 없는 저장입니다 (게임이 바뀌었습니다)'); return end
    Game = require 'ui.prep'
    Game.start(nil, s)
  elseif a == 'run' then
    Game = require 'ui.prep'
    Game.start()
  elseif a == 'store' then
    Game = require 'ui.store'
    Game.enter(T)
  elseif a == 'daily' then
    Game = require 'ui.prep'
    Game.start(nil, R.newDaily(os.date('%Y-%m-%d')))
  elseif a == 'pact' or a == 'codex' or a == 'heroes' or a == 'hall' then
    Game = require('ui.' .. a)
    Game.enter()
  elseif a == 'sandbox' then
    Game = require 'ui.prep'
    Game.startSandbox()
  elseif a == 'credits' then
    Game = require 'ui.credits'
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
  G.txt('오버빌드', VW / 2, 92, 48, '#dad45e', 1, { stroke = '#442434' })
  G.txt('먼치킨 오토배틀러', VW / 2, 134, 12, '#deeed6', 1, { bold = false })
  local m = Profile.get()
  local ch = Story.current(m)
  if ch then G.txt(ch.name .. ' · ' .. ch.goal, VW / 2, 152, 12, '#dad45e', 1) end
  -- 아직 열리지 않은 메뉴: 꺼진 단추에 몇 장에서 열리는지
  local function lockOf(f) return not Story.feat(m, f) and (' · ' .. Story.CHAPTERS[Story.featAt(f)].name) or nil end
  local heat = H.heatOf(m.heat)
  local today = os.date('%Y-%m-%d')
  local d = m.daily and m.daily.date == today and m.daily
  local x, w = VW / 2 - 150, 300
  local saved = resumeInfo ~= nil
  UI.frame(x, 168, 1.5)
  UI.button(saved and 'resume' or 'run', 0, 0, w / 1.5, saved and ('이어하기 · ' .. resumeInfo) or '원정 시작', { red = true })
  UI.unframe()
  local pactLabel = '위험도 계약 · 위험도 ' .. heat .. (heat > 0 and ('  별조각 ×%.1f'):format(H.shardMult(heat)) or '')
  if saved then -- 이어할 원정이 있으면 새 원정은 작은 단추로
    local hw0 = (w - 8) / 2
    UI.button('run', x, 220, hw0, '새 원정')
    UI.button('pact', x + hw0 + 8, 220, hw0, lockOf('pact') and ('위험도 계약' .. lockOf('pact')) or ('위험도 계약 · ' .. heat), { off = lockOf('pact') ~= nil })
  else
    UI.button('pact', x, 220, w, lockOf('pact') and ('위험도 계약' .. lockOf('pact')) or pactLabel, { off = lockOf('pact') ~= nil })
  end
  UI.button('daily', x, 254, w, lockOf('daily') and ('일일 도전' .. lockOf('daily')) or ('일일 도전 · ' .. today:sub(6):gsub('-', '/') .. (d and (d.win and ('  클리어 (생명 ' .. d.lives .. ')') or ('  ' .. d.round .. '라운드')) or '')), { off = lockOf('daily') ~= nil })
  local hw = (w - 8) / 2
  local nres = #A.RESONANCES
  UI.button('codex', x, 300, hw, ('도감 · 공명 %d/%d'):format(#m.found, nres))
  UI.button('hall', x + hw + 8, 300, hw, lockOf('hall') and ('전당' .. lockOf('hall')) or ('전당 · ' .. require('core.hall').RANKS[require('core.hall').rank(m)][2]), { off = lockOf('hall') ~= nil })
  UI.button('heroes', x, 334, hw, lockOf('heroes') and ('나만의 영웅' .. lockOf('heroes')) or ('나만의 영웅 ' .. #(m.heroes or {})), { off = lockOf('heroes') ~= nil })
  UI.button('sandbox', x + hw + 8, 334, hw, '샌드박스' .. (lockOf('sandbox') or ''), { off = lockOf('sandbox') ~= nil })
  UI.button('store', x, 368, hw, '상점' .. (lockOf('store') or ''), { off = lockOf('store') ~= nil })
  UI.button('settings', x + hw + 8, 368, hw, '설정')
  UI.button('credits', x, 402, hw, '크레딧')
  UI.button('quit', x + hw + 8, 402, hw, '나가기')
  -- 기록: 밝은 그림 위라 어두운 띠를 깔고 쓴다
  local r1 = ('최고 %d라운드 · 클리어 %d회 · 원정 %d회%s'):format(m.best, m.wins, m.runs, m.endless > 0 and (' · 무한 원정 최고 ' .. m.endless .. '라운드') or '')
  local r2 = ('별조각 %d · 증표 %d · 해금 %d'):format(m.shards, m.tokens, #m.unlocked)
  local bw = math.max(G.tw(r1, false), G.tw(r2, false)) + 32
  G.color('#140c1c', 0.75); lg.rectangle('fill', math.floor(VW / 2 - bw / 2), 448, math.floor(bw), 42)
  G.txt(r1, VW / 2, 460, 12, '#deeed6', 1, { bold = false })
  G.txt(r2, VW / 2, 478, 12, '#8595a1', 1, { bold = false })
  G.txt('v' .. VERSION, 10, VH - 14, 12, '#8595a1', 1, { align = 'left', bold = false })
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
