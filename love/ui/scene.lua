-- 이야기 장면 (확장): 장소 그림 위에 큰 초상(assets/busts)과 대사 상자. 누르거나 Space·Enter로 다음 줄, Esc·'건너뛰기'로 끝.
-- Scene.play(id, done): 장면이 끝나면 done()을 부른다(다음 화면으로). 본 장면은 진행 데이터 storySeen에 남는다
-- id 대신 장면 표를 바로 줄 수 있다(사건 컷씬, core/data/evscenes.lua): music = false면 음악을 그대로 두고, left = 왼쪽에 설 사람,
-- hold = 장면 동안 원정 화면의 알림을 숨겼다가 끝나면 돌려놓는다. 표로 준 장면은 storySeen에 남기지 않는다
local lg = love.graphics
local G = require 'ui.gfx'
local UI = require 'ui.ui'
local K = require 'ui.kit'
local Sound = require 'ui.sound'
local Profile = require 'ui.profile'
local Tip = require 'ui.tip'
local SC = require 'core.data.scenes'

local M = {}
local VW, VH = 960, 540
local TXT, DIM, GOLD = '#deeed6', '#8595a1', '#dad45e'
local cur, line, shown, done, t, left, right, bgName, held
local SPEED = 40 -- 초당 글자

local cache = {}
local function image(p)
  if cache[p] == nil then
    cache[p] = love.filesystem.getInfo(p) and lg.newImage(p) or false
    if cache[p] then cache[p]:setFilter('nearest', 'nearest') end
  end
  return cache[p] or nil
end
-- 큰 초상: busts/<id>_<표정>.png → busts/<id>.png → 작은 초상(portraits)을 키운다
local function bust(who, face)
  local b = SC.BUST[who]
  local id = b and b.img or (who == 'bardo') and 'bardo' or ('cmd_' .. who)
  local RK = require 'core.data.ranks'
  local m = Profile.get()
  if RK.TITLES[who] and m and m.cmds then -- 사령관: 지금 호칭 단계 그림이 있으면 그것 (docs/PROGRESSION.md 2절)
    local tid = ('cmd_%s_t%d'):format(who, (cur and cur.rank and cur.rank[1] == who) and cur.rank[2] or RK.tier(RK.levelOf((m.cmds[who] or {}).xp or 0)))
    local im = face and image('assets/busts/' .. tid .. '_' .. face .. '.png') or image('assets/busts/' .. tid .. '.png')
    if im then return im end
  end
  return face and image('assets/busts/' .. id .. '_' .. face .. '.png') or image('assets/busts/' .. id .. '.png') or (b and image(b.temp)) or Tip.portrait(id)
end
-- 표정: 말하는 사람은 그 줄의 face, 듣는 사람은 이 장면에서 마지막으로 말한 줄의 face를 그대로 둔다
local function faceOf(w)
  for i = math.min(line, #cur.lines), 1, -1 do
    if cur.lines[i][1] == w then return cur.lines[i].face end
  end
end

local function seen(id)
  local m = Profile.get()
  m.storySeen = m.storySeen or {}
  for _, x in ipairs(m.storySeen) do if x == id then return true end end
  return false
end
M.seen = seen

local function len(s) return require('utf8').len(s) or #s end

function M.play(id, after)
  local sc = type(id) == 'table' and id or SC.SCENES[id]
  if not sc then if after then after() end return end
  cur, line, shown, done, t, left, right, bgName = sc, 1, 0, after, 0, nil, nil, sc.bg
  if type(id) ~= 'table' then cur.id = id end
  if sc.music ~= false then Sound.bgm(sc.music or 'story') end
  if sc.hold then held = UI.toasts; UI.toasts = {} end
  Game = M
  M.enterLine()
end

function M.enterLine()
  local l = cur.lines[line]
  shown, t = 0, 0
  if not l then return end
  if l.bg then bgName = l.bg end -- 줄마다 배경을 바꿀 수 있다 (결말의 마지막 줄: 등불 켜진 탑)
  local who = l[1]
  if who == 'rian' or who == cur.left then left = who elseif who then right = who end
end

local function finish()
  if cur.id then
    local m = Profile.get()
    if not seen(cur.id) then m.storySeen[#m.storySeen + 1] = cur.id end
    Profile.save()
  end
  if held then UI.toasts, held = held, nil end
  local f = done
  cur, done = nil, nil
  if f then f() end
end

local function advance()
  local l = cur.lines[line]
  if l and shown < len(l[2]) then shown = len(l[2]); t = shown / SPEED; return end -- t도 옮겨야 update가 타자 위치로 되돌리지 않는다
  line = line + 1
  if line > #cur.lines then return finish() end
  M.enterLine()
end

function M.update(dt)
  UI.updateToasts(dt)
  Sound.update(dt)
  if not cur then return end
  t = t + dt
  local l = cur.lines[line]
  if l then shown = math.min(len(l[2]), math.floor(t * SPEED)) end
end

local function sub(s, n) -- 앞에서 n글자
  local u = require 'utf8'
  local o = u.offset(s, n + 1)
  return o and s:sub(1, o - 1) or s
end

function M.draw()
  UI.begin()
  if not cur then return end
  local bg = image('assets/art/' .. bgName .. '.png')
  lg.setColor(1, 1, 1)
  if bg then lg.draw(bg, 0, 0, 0, VW / bg:getWidth(), VH / bg:getHeight()) else G.color('#140c1c'); lg.rectangle('fill', 0, 0, VW, VH) end
  G.grad('bottom', 0, VH - 200, VW, 200, '#140c1c', 0.9)
  local l = cur.lines[line] or cur.lines[#cur.lines]
  local who = l[1]
  -- 초상: 리안은 왼쪽, 상대는 오른쪽. 말하는 사람은 밝게, 듣는 사람은 어둡게
  -- 서로 마주 보게: 왼쪽 자리는 오른쪽을, 오른쪽 자리는 왼쪽을 보도록 초상이 보는 쪽(SC.FACE)에 따라 좌우를 뒤집는다
  for _, side in ipairs({ { left, 140, 'left' }, { right, VW - 140, 'right' } }) do
    local w = side[1]
    local im = w and bust(w, faceOf(w))
    if im then
      local s = 256 / im:getWidth()
      local a = (who == w) and 1 or 0.45
      local flip = SC.FACE[w] == side[3] -- 자리 바깥쪽을 보고 있으면 뒤집는다
      lg.setColor(a, a, a)
      lg.draw(im, side[2] + (flip and 128 or -128), VH - 108 - 256, 0, flip and -s or s, s) -- 대사 상자 위에 선다
    end
  end
  -- 대사 상자
  K.tooltip(40, VH - 108, VW - 80, 88) -- 대사는 두 줄까지
  local text = sub(l[2], shown)
  if who then
    local onRight = who ~= 'rian' and who ~= cur.left -- 이름표는 말하는 사람 쪽 (리안·장면의 left 왼쪽, 상대 오른쪽)
    G.txt(SC.WHO[who] or who, onRight and VW - 64 or 64, VH - 122, 24, GOLD, 1, { align = onRight and 'right' or 'left', stroke = '#442434' })
    G.para(text, 64, VH - 84, VW - 128, 12, TXT, 1, { lead = 18 })
  else
    G.para(text, 64, VH - 84, VW - 128, 12, '#cbdbfc', 1, { lead = 18, bold = false })
  end
  if shown >= len(l[2]) then G.txt('▼', VW - 64, VH - 32, 12, GOLD, 0.5 + 0.5 * math.sin(love.timer.getTime() * 5)) end
  UI.hit({ x = 0, y = 0, w = VW, h = VH, act = 'next', key = 'sceneBg' })
  UI.button('skipScene', VW - 128, 12, 116, '건너뛰기')
  UI.drawToasts(VW - 4, 64)
end

function M.act(r)
  if not cur then return end
  if r.act == 'skipScene' then Sound.sfx('click'); return finish() end
  advance()
end

local press
function M.mousemoved(x, y) UI.mx, UI.my = x, y end
function M.mousepressed(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = true
  press = UI.at(x, y)
end
function M.mousereleased(x, y, b)
  UI.mx, UI.my = x, y
  if b ~= 1 then return end
  UI.down = false
  local p = press
  press = nil
  local r = UI.at(x, y)
  if p and r and r.key == p.key then M.act(p) end
end
function M.keypressed(k)
  if not cur then return end
  if k == 'escape' then return finish() end
  if k == 'space' or k == 'return' or k == 'kpenter' then advance() end
end

return M
