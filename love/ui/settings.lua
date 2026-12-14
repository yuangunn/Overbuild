-- 설정 창: 배경음악·효과음 크기, 효과음 종류, 창 크기·전체 화면, 처음 안내. 진행 데이터(profile)의 opt에 저장한다.
-- 타이틀·원정 화면이 S.open이면 S.draw()를 맨 위에 그리고, act가 'opt'인 누름을 S.act로 넘긴다
local lg = love.graphics
local G = require 'ui.gfx'
local K = require 'ui.kit'
local UI = require 'ui.ui'
local Sound = require 'ui.sound'
local Profile = require 'ui.profile'

local S = { open = false }
local VW, VH = 640, 360 -- 창은 640×360으로 짜고 1.5배로 화면(960×540) 전체에 놓는다
local MX, MY, MS = 0, 0, 1.5 -- 640×360으로 짠 창을 1.5배로 화면 전체에
local TXT, DIM, GOLD = '#deeed6', '#8595a1', '#dad45e'
local DEFAULT = { bgm = 0.55, sfx = 0.7, set = 'mix', scale = 0, full = false, hints = true } -- scale 0 = 화면에 맞춤

local maxScale
function S.opt()
  local m = Profile.get()
  m.opt = type(m.opt) == 'table' and m.opt or {}
  -- 창을 꽉 채워 그리게 바뀐 뒤 처음: 창 크기를 '맞춤'(화면에 들어가는 가장 큰 16:9 창)으로
  if m.opt.v ~= 3 then m.opt.v, m.opt.scale, m.opt.full = 3, 0, false end
  for k, v in pairs(DEFAULT) do if type(m.opt[k]) ~= type(v) then m.opt[k] = v end end
  return m.opt
end

-- 이 화면 크기에 들어가는 가장 큰 배율 (창 테두리·메뉴 막대 몫으로 조금 남긴다)
maxScale = function()
  local w, h = love.window.getDesktopDimensions()
  return math.max(1, math.min(math.floor(w / 960), math.floor((h - 80) / 540)))
end

-- 저장된 값을 소리·글꼴에 (window면 창 크기도) 적용한다
function S.apply(window)
  local o = S.opt()
  Sound.bgmVol, Sound.sfxVol, Sound.set = o.bgm, o.sfx, o.set
  if not window then return end
  if o.full then
    love.window.setFullscreen(true, 'desktop')
  else
    if love.window.getFullscreen() then love.window.setFullscreen(false) end
    local w, h
    if o.scale == 0 then -- 맞춤: 바탕화면에 들어가는 가장 큰 16:9 창 (창 테두리·작업 표시줄 몫을 남긴다)
      local dw, dh = love.window.getDesktopDimensions()
      local k = math.max(1, math.min((dw - 40) / 960, (dh - 100) / 540))
      w, h = math.floor(960 * k), math.floor(540 * k)
    else
      local k = math.min(o.scale, maxScale())
      w, h = 960 * k, 540 * k
    end
    local cw, ch = love.window.getMode()
    if cw ~= w or ch ~= h then
      love.window.updateMode(w, h, { resizable = true, highdpi = true, minwidth = 960, minheight = 540 })
    end
  end
end

local function set(k, v)
  local o = S.opt()
  if k == 'bgm' or k == 'sfx' then v = math.max(0, math.min(1, math.floor(v * 10 + 0.5) / 10)) end
  o[k] = v
  if k == 'hints' and v then Profile.get().hintSeen = {} end -- 다시 켜면 처음부터
  S.apply(k == 'scale' or k == 'full')
  if k == 'sfx' then Sound.sfx('click') end
  Profile.save()
end

function S.act(r)
  if r.act == 'optClose' then S.open = false; Sound.sfx('click'); return end
  local k, v = r.arg[1], r.arg[2]
  if k == 'bgm+' or k == 'sfx+' then k = k:sub(1, 3); v = S.opt()[k] + v end
  set(k, v)
end

-- 한 줄짜리 고르기 단추들 (지금 값은 빨간 단추)
local function choices(y, key, list, cur, x0)
  local x = x0
  for _, c in ipairs(list) do
    local w = 60
    UI.button('opt:' .. key .. ':' .. tostring(c[1]), x, y, w, c[2], { act = 'opt', arg = { key, c[1] }, red = cur == c[1], off = c.off })
    x = x + w + 4
  end
end

local function volume(y, key, label)
  local o = S.opt()
  G.txt(label, 196, y + 9, 12, TXT, 1, { align = 'left' })
  UI.button('opt:' .. key .. ':-', 260, y, 24, '-', { act = 'opt', arg = { key .. '+', -0.1 } })
  for i = 1, 10 do
    local x = 288 + (i - 1) * 12
    G.color(i <= math.floor(o[key] * 10 + 0.5) and GOLD or '#30346d'); lg.rectangle('fill', x, y + 4, 10, 12)
    UI.hit({ x = x - 1, y = y, w = 12, h = 20, act = 'opt', arg = { key, i / 10 }, key = 'opt:' .. key .. i })
  end
  UI.button('opt:' .. key .. ':+', 410, y, 24, '+', { act = 'opt', arg = { key .. '+', 0.1 } })
  G.txt(o[key] == 0 and '끔' or (math.floor(o[key] * 100 + 0.5) .. '%'), 440, y + 9, 8, o[key] == 0 and DIM or TXT, 1, { align = 'left', bold = false })
end

function S.draw()
  UI.block()
  G.color('#140c1c', 0.8); lg.rectangle('fill', 0, 0, 960, 540)
  UI.frame(MX, MY, MS); G.minK = 1 / MS -- 작은 글자(8)는 화면 12px
  S.panel()
  UI.unframe(); G.minK = 1
end

function S.panel()
  local o = S.opt()
  K.panel(170, 36, 300, 290)
  UI.hit({ x = 170, y = 36, w = 300, h = 290, key = 'optPanel' })
  G.txt('설정', VW / 2, 58, 24, GOLD, 1)
  local y = 82
  volume(y, 'bgm', '배경음악'); y = y + 26
  volume(y, 'sfx', '효과음'); y = y + 28
  local function row(label, key, list, cur)
    G.txt(label, 196, y + 9, 12, TXT, 1, { align = 'left' })
    choices(y, key, list, cur, 272)
    y = y + 30
  end
  row('효과음 종류', 'set', { { 'mix', '섞기' }, { 'retro', '레트로' }, { 'real', '실사' } }, o.set)
  local mx = maxScale()
  row('창 크기', 'scale', { { 0, '맞춤', off = o.full }, { 1, '1배', off = o.full }, { 2, '2배', off = o.full or mx < 2 } }, not o.full and o.scale)
  row('전체 화면', 'full', { { false, '끔' }, { true, '켬' } }, o.full)
  row('처음 안내', 'hints', { { true, '켬' }, { false, '끔' } }, o.hints)
  G.txt(('창 %d×%d · Esc 설정 · F11 전체 화면'):format(love.window.getMode()), VW / 2, y + 4, 8, DIM, 1, { bold = false })
  UI.button('optClose', VW / 2 - 50, y + 16, 100, '닫기')
end

return S
