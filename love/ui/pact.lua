-- 위험도 계약: 규칙을 눌러 단계를 올리면(끝에서 꺼짐) 원정이 어려워지고 별조각을 더 받는다. 설정은 진행 데이터에 남는다.
-- 시드: 친구와 같은 시드면 같은 사령관 후보·같은 적·같은 갈림길 (상점·증강체는 고른 대로 갈라진다)
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Page = require 'ui.page'
local Profile = require 'ui.profile'
local H = require 'core.data.heat'
local R = require 'core.run'

local P = {}
local VW = Page.VW
local TXT, DIM, GOLD, BAD = Page.TXT, Page.DIM, Page.GOLD, Page.BAD
local seed, focus = '', false

function P.enter() seed, focus = '', false; UI.toasts = {}; love.keyboard.setTextInput(false) end

local function start(n)
  local Save = require 'ui.save'
  if not Save.discardOk('pact') then UI.toast(Save.DISCARD_MSG); return end
  love.keyboard.setTextInput(false)
  Game = require 'ui.prep'
  Game.start(n)
end

function P.act(r)
  local a, v = r.act, r.arg
  local m = Profile.get()
  if a == 'back' then return Page.toTitle() end
  Sound.sfx('click')
  if a ~= 'field' and a ~= 'seedGo' then focus = false; love.keyboard.setTextInput(false) end
  if a == 'rule' then
    local h = H.HEAT_RULE[v]
    local n = ((m.heat[v] or 0) + 1) % (h.max + 1)
    m.heat[v] = n > 0 and n or nil
    Profile.save()
  elseif a == 'clear' then m.heat = {}; Profile.save()
  elseif a == 'go' then start(nil)
  elseif a == 'field' then focus = true; love.keyboard.setTextInput(true)
  elseif a == 'seedGo' then
    local n = R.parseSeed(seed)
    if not n then UI.toast('시드는 숫자·영문 7글자입니다 (예: 3F7K-Q2M)'); return end
    start(n)
  end
end

function P.textinput(t)
  if not focus then return end
  t = t:upper():gsub('[^0-9A-Z%-]', '')
  seed = (seed .. t):sub(1, 9)
end
function P.keypressed(k)
  if focus and k == 'backspace' then seed = seed:sub(1, -2)
  elseif focus and (k == 'return' or k == 'kpenter') then P.act({ act = 'seedGo' })
  elseif k == 'v' and (love.keyboard.isDown('lctrl', 'rctrl', 'lgui', 'rgui')) then P.textinput(love.system.getClipboardText() or '') end
end

function P.update(dt) UI.updateToasts(dt); Sound.update(dt) end

function P.draw()
  UI.begin()
  local m = Profile.get()
  local heat = H.heatOf(m.heat)
  Page.backdrop()
  Page.header('위험도 계약', { { '클리어 최고 위험도 ' .. m.heatBest }, { ('별조각 ×%.1f'):format(H.shardMult(heat)), GOLD }, { '위험도 ' .. heat, heat > 0 and BAD or TXT } })
  G.txt('어려움은 원할 때만. 규칙을 누를 때마다 단계가 오르고 끝에서 꺼집니다. 위험도만큼 원정이 끝날 때 별조각을 더 받고, 설정은 다음 원정에도 남습니다.', 24, 70, 12, DIM, 1, { align = 'left', bold = false })
  -- 규칙: 2열
  for i, h in ipairs(H.HEAT) do
    local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
    local x, y, w, rh = 24 + col * 462, 90 + row * 70, 450, 62
    local n = m.heat[h.id] or 0
    local key = 'rule:' .. h.id
    local hov = UI.isHover(key)
    G.color(n > 0 and '#442434' or '#140c1c', n > 0 and 0.9 or 0.7); lg.rectangle('fill', x, y, w, rh)
    G.color(n > 0 and BAD or (hov and GOLD or '#30346d')); lg.rectangle('line', x + 0.5, y + 0.5, w - 1, rh - 1)
    G.txt('+' .. h.cost .. (h.max > 1 and '/단계' or ''), x + 40, y + rh / 2, 12, n > 0 and GOLD or DIM, 1)
    G.txt(h.name, x + 80, y + 18, 12, n > 0 and TXT or DIM, 1, { align = 'left' })
    G.para(h.desc(math.max(1, n)), x + 80, y + 30, w - 150, 12, n > 0 and TXT or DIM, 1, { lead = 13 })
    for k = 1, h.max do
      local px = x + w - 16 - (h.max - k) * 18
      G.color(k <= n and BAD or '#30346d'); lg.rectangle('fill', px - 6, y + rh / 2 - 6, 12, 12)
      G.color('#140c1c'); lg.rectangle('line', px - 5.5, y + rh / 2 - 5.5, 11, 11)
    end
    UI.hit({ x = x, y = y, w = w, h = rh, act = 'rule', arg = h.id, key = key })
  end
  local y = 90 + 4 * 70 + 6
  UI.frame(24, y, 1.5)
  UI.button('go', 0, 0, 200, '위험도 ' .. heat .. '로 출발', { red = true })
  UI.unframe()
  if heat > 0 then UI.button('clear', 340, y + 8, 110, '모두 끄기') end
  -- 시드
  G.grad('bottom', 0, 440, VW, 100, '#140c1c', 0.9)
  G.txt('시드', 24, 462, 18, GOLD, 1, { align = 'left' })
  G.txt('친구와 같은 시드로 시작하면 같은 사령관 후보·같은 적·같은 갈림길이 나옵니다. 상점과 증강체는 고른 대로 갈라집니다.', 80, 462, 12, DIM, 1, { align = 'left', bold = false })
  local fx, fy, fw = 24, 486, 220
  G.color('#140c1c', 0.95); lg.rectangle('fill', fx, fy, fw, 32)
  G.color(focus and GOLD or '#597dce'); lg.rectangle('line', fx + 0.5, fy + 0.5, fw - 1, 31)
  local shown = seed ~= '' and seed or (focus and '' or '예: 3F7K-Q2M')
  G.txt(shown .. (focus and (math.floor(love.timer.getTime() * 2) % 2 == 0 and '_' or ' ') or ''), fx + 12, fy + 16, 18, seed ~= '' and TXT or DIM, 1, { align = 'left', bold = seed ~= '' })
  UI.hit({ x = fx, y = fy, w = fw, h = 32, act = 'field', key = 'field' })
  UI.button('seedGo', fx + fw + 12, fy + 2, 220, '이 시드로 출발 (위험도 ' .. heat .. ')', { off = seed == '' })
  UI.drawToasts(VW - 4, 64)
  Page.tips(m)
end

Page.input(P)
return P
