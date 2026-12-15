-- 그리기 도구: 색 글자(#rrggbb), 갈무리 글자(테두리·정렬), 방사형 빛 텍스처, 그라데이션 띠.
-- 캔버스의 radial/linear gradient 대신 미리 만든 텍스처와 꼭짓점 색 메시를 쓴다.
local lg = love.graphics
local utf8 = require 'utf8' -- LÖVE에 들어 있는 utf8 (LuaJIT에는 전역 utf8이 없다)
local floor, max, min, sqrt = math.floor, math.max, math.min, math.sqrt

local M = {}

-- '#rgb' '#rgba' '#rrggbb' '#rrggbbaa'
local cache = {}
function M.hex(s)
  local c = cache[s]
  if not c then
    if #s <= 5 then
      local function h(i) return tonumber(s:sub(i, i), 16) * 17 / 255 end
      c = { h(2), h(3), h(4), #s == 5 and h(5) or 1 }
    else
      local function h(i) return tonumber(s:sub(i, i + 1), 16) / 255 end
      c = { h(2), h(4), h(6), #s == 9 and h(8) or 1 }
    end
    cache[s] = c
  end
  return c[1], c[2], c[3], c[4]
end
local hex = M.hex
function M.color(s, a)
  local r, g, b, ca = hex(s)
  lg.setColor(r, g, b, ca * (a or 1))
end

-- 도트 글꼴은 12px 그대로 그려 둔다 (기기 배율로 키워 그리면 2.625배 같은 화면에서 획이 빠진다. 키우는 것은 그릴 때 정수에 가까운 배율로)
M.font = lg.newFont('fonts/Galmuri11.ttf', 12, 'mono', 1)
M.bold = lg.newFont('fonts/Galmuri11-Bold.ttf', 12, 'mono', 1)
M.font:setFilter('nearest', 'nearest')
M.bold:setFilter('nearest', 'nearest')

-- (글꼴, 그릴 배율): 갈무리 12픽셀을 0.5배 단위로 키운다 (도트 글꼴은 정수배에 가까울수록 고르다)
M.k = 1 -- 가상 화면 1픽셀이 실제 화면 몇 픽셀인지 (main.lua가 프레임마다 넣는다)
-- minK: 글꼴 배율 하한. 1.5배 창 틀 안에서는 2/3로 내려 px 8 = 화면 12px로 그린다 (prep.lua 창)
M.minK = 1
local function face(bold, px)
  return bold and M.bold or M.font, max(M.minK, floor((px or 12) / 12 * 2 + 0.5) / 2)
end
M.face = face
-- 글자 넓이 (가상 화면 px)
function M.tw(s, bold, px)
  local f, k = face(bold, px)
  return f:getWidth(s) * k
end

-- 예전 이름 (도트 배율)
function M.scaleFor(px) return max(1, floor(px / 12 * 2 + 0.5) / 2) end
local DIRS = { { -1, -1 }, { 0, -1 }, { 1, -1 }, { -1, 0 }, { 1, 0 }, { -1, 1 }, { 0, 1 }, { 1, 1 } }
-- (x, y)에 글자. o: { bold, align = 'center'|'left'|'right', valign = 'middle'|'top', stroke = 테두리 색(false면 없음) }
function M.txt(s, x, y, px, col, alpha, o)
  o = o or {}
  alpha = max(0, min(1, alpha or 1))
  if alpha <= 0 then return 0 end
  local f, k = face(o.bold ~= false, px)
  local w, h = f:getWidth(s) * k, f:getHeight() * k
  local align = o.align or 'center'
  local X = align == 'center' and x - w / 2 or align == 'right' and x - w or x
  -- 가운데 맞춤은 글꼴 상자(높이 16) 가운데가 아니라 획 가운데(윗줄 1~11, 6.5)에 맞춘다. 상자로 맞추면 1.5k만큼 떠 보인다
  local Y = (o.valign or 'middle') == 'middle' and y - (f:getAscent() + 1) / 2 * k or y
  X, Y = floor(X + 0.5), floor(Y + 0.5)
  lg.setFont(f)
  if o.stroke ~= false then
    -- 테두리는 여덟 번 겹쳐 그리므로, 반투명일 때 한 겹을 옅게 해 겹친 결과가 alpha에 가깝게 한다
    M.color(o.stroke or '#140c1c', alpha >= 1 and 1 or 1 - (1 - alpha) ^ (1 / 3))
    local d = max(1, floor(k))
    for _, v in ipairs(DIRS) do lg.print(s, X + v[1] * d, Y + v[2] * d, 0, k, k) end
  end
  M.color(col or '#deeed6', alpha)
  lg.print(s, X, Y, 0, k, k)
  return w
end

-- 줄 높이 (가상 px)
local function leadOf(f, k, px, o)
  local u = M.scaleFor(px or 12)
  return o.lead and o.lead * u or f:getHeight() * k + 2 * u
end

-- 여러 줄 글: 넓이 w 안에서 줄을 바꿔 위에서부터. 돌려주는 값 = 쓴 높이
-- 줄바꿈: '·' 앞과 글자 뒤 숫자 값(공속 0.85/초, 속도 +20%) 앞에서는 끊지 않고, 마지막 줄에 짧은 한 단어만 남기지 않는다.
-- 끊지 않을 공백은 줄바꿈 없는 공백(U+00A0, 갈무리에 있고 폭이 같다)으로 바꿔 getWrap에 넘기고, 줄 끝 공백은 지운다
local NB = '\194\160'
local function wrap(f, s, wl)
  s = s:gsub(' ·', NB .. '·')
  -- 숫자 값은 앞 단어에 붙인다. 값 뒤에 '·'로 다른 말이 이어진 덩어리(+60%·피해)까지 묶으면 너무 길어져 앞줄이 짧게 끊기므로 그때는 두지 않는다
  s = s:gsub('([^%d%%%s]) ([%+%-]?%d%S*)', function(a, tok) return a .. (tok:find('·', 1, true) and ' ' or NB) .. tok end)
  local _, lines = f:getWrap(s, wl)
  local last = lines[#lines]
  if #lines >= 2 and not last:find(' ', 1, true) and not last:find(NB, 1, true) and utf8.len(last) <= 4 then
    local i = s:match('.*() ') -- 마지막 공백을 묶어 앞줄 끝 단어를 함께 내린다
    if i then
      local _, l2 = f:getWrap(s:sub(1, i - 1) .. NB .. s:sub(i + 1), wl)
      if #l2 == #lines then lines = l2 end
    end
  end
  for i, l in ipairs(lines) do lines[i] = l:gsub(NB, ' '):gsub('%s+$', '') end
  return lines
end
M.wrap = wrap

function M.para(s, x, y, w, px, col, alpha, o)
  o = o or {}
  local f, k = face(o.bold or false, px)
  local lines = wrap(f, s, w / k)
  local lh = leadOf(f, k, px, o)
  for i, line in ipairs(lines) do
    local ax = o.align == 'center' and x + w / 2 or x
    M.txt(line, ax, y + (i - 1) * lh, px, col, alpha, { bold = o.bold or false, align = o.align or 'left', valign = 'top', stroke = o.stroke })
  end
  return #lines * lh
end

-- para가 쓸 높이 (그리지 않고 재기만)
function M.paraH(s, w, px, o)
  o = o or {}
  local f, k = face(o.bold or false, px)
  return #wrap(f, s, w / k) * leadOf(f, k, px, o)
end

-- 글꼴(갈무리: 한글 2,350자·라틴)에 없는 글자를 뺀다. 입력·불러온 이름이 빈칸으로 그려지지 않게. 돌려주는 값 = 남은 글, 뺀 글자 수
function M.keepGlyphs(s)
  local out, dropped = {}, 0
  for ch in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
    if M.font:hasGlyphs(ch) and M.bold:hasGlyphs(ch) then out[#out + 1] = ch else dropped = dropped + 1 end
  end
  return table.concat(out), dropped
end

-- 넓이 w에 들어가게 뒤를 잘라 '…'를 붙인다. 그릴 때와 같은 크기(px, 기본 12)·굵기(bold, 기본 굵게)로 잰다
function M.fit(s, w, px, bold)
  if bold == nil then bold = true end
  if M.tw(s, bold, px) <= w then return s end
  local out = ''
  for ch in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
    if M.tw(out .. ch .. '…', bold, px) > w then break end
    out = out .. ch
  end
  return out .. '…'
end

-- 방사형 빛: 가운데 20%는 꽉 차고 가장자리로 갈수록 0 (오라·구역 빛)
local function radialImage(n, fn)
  local d = love.image.newImageData(n, n)
  d:mapPixel(function(x, y)
    local dx, dy = (x + 0.5) / n * 2 - 1, (y + 0.5) / n * 2 - 1
    return 1, 1, 1, fn(sqrt(dx * dx + dy * dy))
  end)
  local im = lg.newImage(d)
  im:setFilter('linear', 'linear')
  return im
end
M.glow = radialImage(64, function(r) return r < 0.2 and 1 or max(0, 1 - (r - 0.2) / 0.8) end)
-- 고리 빛: 안쪽 20%부터 차올라 80%에서 가장 밝고 가장자리에서 0 (범위 공격의 채움)
M.ringGlow = radialImage(64, function(r) return r < 0.2 and 0 or r < 0.8 and (r - 0.2) / 0.6 or max(0, (1 - r) / 0.2) end)
-- 비네트: 가운데는 투명, 바깥으로 어두워진다 (화면 비율에 맞춰 늘려 그린다)
M.vignette = (function()
  local w, h = 160, 90
  local d = love.image.newImageData(w, h)
  local r0, r1 = min(w, h) * 0.35, max(w, h) * 0.7
  d:mapPixel(function(x, y)
    local dx, dy = x + 0.5 - w / 2, y + 0.5 - h / 2
    local r = sqrt(dx * dx + dy * dy)
    return 1, 1, 1, max(0, min(1, (r - r0) / (r1 - r0)))
  end)
  local im = lg.newImage(d)
  im:setFilter('linear', 'linear')
  return im
end)()

-- 가운데 (x, y), 반지름 r로 빛 텍스처 그리기 (색·알파는 setColor로)
function M.radial(im, x, y, r)
  lg.draw(im, x - r, y - r, 0, 2 * r / im:getWidth(), 2 * r / im:getHeight())
end

-- 그라데이션 선: (x1,y1) 색 c1·알파 a1 → (x2,y2) 색 c2·알파 a2, 굵기 w
local seg = lg.newMesh(4, 'fan', 'stream')
function M.gradLine(x1, y1, x2, y2, w, c1, a1, c2, a2)
  local dx, dy = x2 - x1, y2 - y1
  local l = sqrt(dx * dx + dy * dy)
  if l < 1e-6 then return end
  local nx, ny = -dy / l * w / 2, dx / l * w / 2
  local r1, g1, b1 = hex(c1)
  local r2, g2, b2 = hex(c2)
  seg:setVertices({
    { x1 + nx, y1 + ny, 0, 0, r1, g1, b1, a1 }, { x2 + nx, y2 + ny, 0, 0, r2, g2, b2, a2 },
    { x2 - nx, y2 - ny, 0, 0, r2, g2, b2, a2 }, { x1 - nx, y1 - ny, 0, 0, r1, g1, b1, a1 },
  })
  lg.setColor(1, 1, 1, 1)
  lg.draw(seg)
end

-- 여러 단계 그라데이션 사각형. stops = { {위치 0~1, '#색', 알파}, … }, vertical이면 위→아래
local strips = {}
function M.gradRect(x, y, w, h, vertical, stops)
  local n = #stops * 2
  local m = strips[n]
  if not m then m = lg.newMesh(n, 'strip', 'stream'); strips[n] = m end
  local v = {}
  for _, s in ipairs(stops) do
    local r, g, b = hex(s[2])
    if vertical then
      local yy = y + s[1] * h
      v[#v + 1] = { x, yy, 0, 0, r, g, b, s[3] }
      v[#v + 1] = { x + w, yy, 0, 0, r, g, b, s[3] }
    else
      local xx = x + s[1] * w
      v[#v + 1] = { xx, y, 0, 0, r, g, b, s[3] }
      v[#v + 1] = { xx, y + h, 0, 0, r, g, b, s[3] }
    end
  end
  m:setVertices(v)
  lg.setColor(1, 1, 1, 1)
  lg.draw(m)
end

-- 성급 색: 1성 = 아군 기본 하늘색, 2성 은, 3성 금 (발밑 고리·체력바 테·점이 같은 색)
-- 한쪽이 진하고 반대쪽으로 사라지는 띠 (상자 대신 화면 가장자리에 깐다). dir = 진한 쪽: 'top'|'bottom'|'left'|'right'
local gradMesh
function M.grad(dir, x, y, w, h, col, a)
  if not gradMesh then
    gradMesh = lg.newMesh({ { 0, 0, 0, 0, 1, 1, 1, 1 }, { 1, 0, 0, 0, 1, 1, 1, 1 }, { 1, 1, 0, 0, 1, 1, 1, 0 }, { 0, 1, 0, 0, 1, 1, 1, 0 } }, 'fan', 'static')
  end
  M.color(col, a)
  if dir == 'top' then lg.draw(gradMesh, x, y, 0, w, h)
  elseif dir == 'bottom' then lg.draw(gradMesh, x, y + h, 0, w, -h)
  elseif dir == 'left' then lg.draw(gradMesh, x, y + h, -math.pi / 2, h, w)
  else lg.draw(gradMesh, x + w, y, math.pi / 2, h, w) end
end

M.STAR_C = { '#4fd1ff', '#dfe7f2', '#ffcc4d' }
-- 성급 점: 도트 마름모 n개 (5×5, 검은 테). dir = 1 오른쪽으로, -1 왼쪽으로 늘어남
function M.pips(n, x, y, col, dir, a)
  x, y = math.floor(x + 0.5), math.floor(y + 0.5)
  for i = 0, n - 1 do
    local cx = x + i * 6 * (dir or 1)
    M.color('#140c1c', a)
    lg.rectangle('fill', cx - 1, y - 3, 3, 7); lg.rectangle('fill', cx - 2, y - 2, 5, 5); lg.rectangle('fill', cx - 3, y - 1, 7, 3)
    M.color(col, a)
    lg.rectangle('fill', cx, y - 2, 1, 5); lg.rectangle('fill', cx - 1, y - 1, 3, 3); lg.rectangle('fill', cx - 2, y, 5, 1)
  end
end

return M
