io.stdout:setvbuf("no")
-- 오버빌드 LÖVE판. 규칙은 core/ (TS판과 같은 결과가 나온다), 화면은 ui/.
-- love love [--seed 시드]           → 원정 (ui/prep.lua: 준비 화면·창·전투)
-- love love --auto 시드 [이름 [rooms]] → 봇이 마우스 사건으로 한 판을 끝까지 두며 장면마다 화면을 찍는다 (test/autoplay.lua)
-- love love --demo                  → 전투 보기 (Space 다음 · R 다시 · B 보스전 · S 건너뛰기 · 1/2/4 속도 · T 효과음 섞기/레트로/실사 · M 음악 · Esc)
-- love love --parity                → TS판 비교 (love/test/cases.lua 필요)
-- love love --shot 초[,초…] 시드 이름 [라운드] → 전투 보기의 그 시점 화면들을 저장 폴더에 이름_1.png …으로 찍고 끝낸다
-- 덧붙이는 값: --team 유닛,유닛…(앞자리 유닛) --elite 정예id
-- love love --bench 시드 [라운드]  → 수직 동기화 없이 실시간으로 한 판을 돌려 초당 프레임을 찍는다
-- love love --motion [rec] [walk]   → 모션 보기 (test/motion.lua: 전투를 돌리지 않고 동작만 되풀이, rec면 찍고 끝낸다, walk면 걷기만)
local R = require 'core.run'
local TR = require 'core.data.traits'
local lg = love.graphics
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local G, Arena, Spr, Sound, UI -- 그래픽·소리가 준비된 뒤(love.load) 불러온다

local VW, VH = 960, 540
local FIELD = { x = 0, y = 40, w = 960, h = 470, s = 96 } -- 전장 영역 (위 HUD 40, 아래 30)

local S -- 전투 보기: { s = RunState, b, arena, seed, round, syn, res }
local speed, shot, bench = 1, nil, nil
Settings = nil -- ui.settings (설정 창: 소리·창 크기·글꼴). 타이틀·원정 화면이 같이 쓴다
-- Game: 지금 화면(ui.title · ui.store · ui.prep). 화면끼리 Game을 바꿔 끼워 넘어가므로 전역으로 둔다
Game = nil
local auto, viewer, gameSeed, motion, storeshot -- 자동 진행 · 전투 보기 모드 · 시드 지정 · 모션 보기 · 상점 화면 찍기
local view = { k = 1, x = 0, y = 0, n = 2 } -- 창 좌표 → 가상 화면 좌표 (n: 캔버스 배율)
local winSize -- --window 너비 높이: 창 크기를 정해 연다 (배율 시험용)
-- sharp-bilinear: 캔버스 화소 안쪽은 그 색 그대로, 화소 경계에서만 화면 1픽셀만큼 섞는다 (정수배가 아닌 창에서 도트가 흐려지지 않게)
local sharp

local demoOpts = {}
-- 구역·정예·보스에 맞는 배경음악
local function bgmOf(s, zone)
  if zone == 3 then return 'boss' end
  if s.wave.kind == 'elite' then return 'elite' end
  return ({ [0] = 'battle_forest', 'battle_ruins', 'battle_abyss' })[zone]
end

-- 구역 배경 (assets/bg/zone<n>.png, 없으면 바닥 타일)
local bgCache = {}
local function bgOf(zone)
  local p = ('assets/bg/zone%d.png'):format(zone)
  if bgCache[p] == nil then bgCache[p] = love.filesystem.getInfo(p) and lg.newImage(p) or false end
  return bgCache[p] or nil
end

local function newBattle(seed, round)
  local Demo = require 'test.demo' -- 전투 보기(개발용)에서만 쓴다. 출시 묶음에는 test/가 없어 맨 위에서 부르면 켜지지 않는다
  local s, res = Demo.build(seed, round, demoOpts)
  local b = R.buildBattle(s)
  local zone = Demo.zoneOf(s)
  local quiet = shot ~= nil
  S = {
    s = s, b = b, seed = seed, round = round, syn = R.synergies(s), res = res,
    arena = Arena.new(b, { zone = zone, res = res, x = FIELD.x, y = FIELD.y, w = FIELD.w, h = FIELD.h, s = FIELD.s, bg = bgOf(zone),
      sfx = function(n) if not quiet then Sound.sfx(n) end end }),
  }
  if not quiet then Sound.bgm(bgmOf(s, zone)) end
end

-- ── HUD
local function drawHud()
  local b, s, txt = S.b, S.s, G.txt
  G.color('#140c1c', 0.92); lg.rectangle('fill', 0, 0, VW, FIELD.y)
  txt(('R%d · %s'):format(s.round, s.wave.label), 8, 6, 12, s.wave.kind == 'normal' and '#deeed6' or '#ffcc4d', 1, { align = 'left', valign = 'top' })
  local ot = b:overtime()
  local clock = ('%.1f%s초'):format(b.t, b.limit ~= 0 and (' / ' .. b.limit) or '') .. (ot > 1 and (' · 격노 ×%.1f'):format(ot) or '')
  txt(clock, VW - 8, 6, 12, (ot > 1 or (b.limit ~= 0 and b.limit - b.t < 10)) and '#d04648' or '#8595a1', 1, { align = 'right', valign = 'top', bold = false })
  if s.wave.hint then txt(G.fit(s.wave.hint, VW - 140), 8, 22, 12, '#8595a1', 1, { align = 'left', valign = 'top', bold = false }) end
  txt(('×%d  시드 %d'):format(speed, S.seed), VW - 8, 22, 12, '#5a5a6a', 1, { align = 'right', valign = 'top', bold = false })
  -- 보스 체력
  for _, f in ipairs(b.fighters) do
    if f.boss and f.alive then
      local bw, bx, by = 300, VW / 2 - 150, FIELD.y + 6
      G.color('#140c1c'); lg.rectangle('fill', bx - 2, by - 2, bw + 4, 12)
      G.color('#442434'); lg.rectangle('fill', bx, by, bw, 8)
      G.color('#d04648'); lg.rectangle('fill', bx, by, floor(bw * f.hp / f.maxHp + 0.5), 8)
      txt(f.name .. ' ' .. Arena.fmt(f.hp), VW / 2, by + 4, 12, '#deeed6', 1)
      break
    end
  end
  -- 아래: 시너지 · 증강체 아이콘 · 조작
  local y = VH - 26
  G.color('#140c1c', 0.92); lg.rectangle('fill', 0, y, VW, 26)
  local x = 8
  for _, sy in ipairs(S.syn) do
    local T = TR.TRAITS[sy.id]
    lg.setColor(1, 1, 1, sy.tier > 0 and 1 or 0.4)
    Spr.icon(sy.id, x + 8, y + 13, 16)
    x = x + 18
    x = x + txt(tostring(sy.count), x, y + 13, 12, sy.tier > 0 and T.color or '#5a5a6a', 1, { align = 'left' }) + 8
  end
  x = x + 6
  for _, id in ipairs(s.augments) do
    lg.setColor(1, 1, 1)
    Spr.icon(id, x + 8, y + 13, 16)
    x = x + 18
  end
  for _, r in ipairs(S.res) do x = x + txt(r.name, x + 4, y + 13, 12, '#dad45e', 1, { align = 'left' }) + 8 end
  txt(('Space·R·B·S·1/2/4·T %s·M'):format(({ mix = '섞기', retro = '레트로', real = '실사' })[Sound.set]),
    VW - 8, y + 13, 12, '#5a5a6a', 1, { align = 'right', bold = false })
  if S.arena.finished then
    G.color('#140c1c', 0.75); lg.rectangle('fill', 0, VH / 2 - 26, VW, 52)
    txt(b.win and '승리' or '패배', VW / 2, VH / 2 - 8, 24, b.win and '#6daa2c' or '#d04648', 1)
    txt('Space 다음 전투 · R 다시', VW / 2, VH / 2 + 14, 12, '#deeed6', 1, { bold = false })
  end
end

-- ── LÖVE 콜백
function love.load(args)
  for i, a in ipairs(args) do
    if a == '--parity' then
      arg = { [1] = args[i + 1] or 'love/test/cases.lua' }
      require 'test.parity'
      love.event.quit(0)
      return
    elseif a == '--team' then
      demoOpts.team = {}
      for v in (args[i + 1] or ''):gmatch('[^,]+') do demoOpts.team[#demoOpts.team + 1] = v end
    elseif a == '--elite' then demoOpts.elite = args[i + 1]
    elseif a == '--demo' then viewer = true
    elseif a == '--seed' then gameSeed = tonumber(args[i + 1])
    elseif a == '--storeshot' then storeshot = true
    elseif a == '--uishot' then storeshot = 'ui'
    elseif a == '--pageshot' then storeshot = 'page'
    elseif a == '--window' then winSize = { tonumber(args[i + 1]), tonumber(args[i + 2]) }
    elseif a == '--motion' then motion = { rec = args[i + 1] == 'rec', walk = args[i + 1] == 'walk' or args[i + 2] == 'walk' }
    elseif a == '--auto' then auto = { seed = tonumber(args[i + 1]) or 1, name = args[i + 2] or 'auto', rooms = args[i + 3] == 'rooms' }
    elseif a == '--bench' then
      bench = { seed = tonumber(args[i + 1]) or 18, round = tonumber(args[i + 2]), frames = 0, t = 0, worst = 0 }
    elseif a == '--shot' then
      local ts = {}
      for v in (args[i + 1] or '5'):gmatch('[^,]+') do ts[#ts + 1] = tonumber(v) end
      shot = { ts = ts, seed = tonumber(args[i + 2]) or 1, name = args[i + 3] or 'shot', round = tonumber(args[i + 4]), n = 0, k = 0, after = 0, files = {} }
    end
  end
  lg.setDefaultFilter("nearest", "nearest")
  if shot or bench or auto or storeshot or (motion and motion.rec) then love.window.setVSync(0) end -- 화면이 꺼져 있어도 멈추지 않게 (수직 동기화를 기다리지 않는다)
  G, Arena, Spr, Sound, UI = require 'ui.gfx', require 'ui.arena', require 'ui.sprites', require 'ui.sound', require 'ui.ui'
  if bench or auto then love.audio.setVolume(0) end -- 소리 코드는 돌리되 들리지 않게
  -- 가상 화면(960×540)은 정수배 캔버스(view.n배)에 그린다. 가위(scissor)는 캔버스 화소를 받으므로 가상 좌표를 바꿔 넘기고,
  -- 빈 호출은 게임 영역 전체로 되돌린다
  local rawScissor = lg.setScissor
  lg.setScissor = function(x, y, w, h)
    local n = view.n
    if not x then return rawScissor(0, 0, VW * n, VH * n) end
    local x0, y0 = math.max(x, 0), math.max(y, 0)
    local x1, y1 = math.min(x + w, VW), math.min(y + h, VH)
    rawScissor(x0 * n, y0 * n, math.max(0, x1 - x0) * n, math.max(0, y1 - y0) * n)
  end
  Settings = require 'ui.settings'
  Settings.apply(not (shot or bench or auto or storeshot or motion or winSize))
  if winSize then love.window.updateMode(winSize[1], winSize[2], { resizable = true, highdpi = true }) end
  sharp = lg.newShader([[
    uniform vec2 texSize;
    uniform float scale; // 화면 화소 / 캔버스 화소 (1 이상)
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 sc) {
      vec2 texel = uv * texSize;
      vec2 f = fract(texel) - 0.5;
      float r = 0.5 - 0.5 / scale;
      vec2 g = (f - clamp(f, -r, r)) * scale + 0.5;
      return Texel(t, (floor(texel) + g) / texSize) * c;
    }
  ]])
  viewer = viewer or shot or bench
  if motion then
    motion = require('test.motion').new(Arena, FIELD, motion.rec, motion.walk)
  elseif viewer then
    local job = shot or bench
    newBattle(job and job.seed or os.time(), job and job.round)
  else
    if storeshot then
      storeshot = require(storeshot == 'ui' and 'test.uishot' or storeshot == 'page' and 'test.pageshot' or 'test.storeshot').new()
    elseif auto or gameSeed then -- 자동 진행·시드 지정은 바로 원정
      Game = require 'ui.prep'
      Game.noSave = auto ~= nil
      Game.start(auto and auto.seed or gameSeed)
    else
      Game = require 'ui.title'
      Game.enter()
    end
    if auto then auto = require('test.autoplay').new(Game, auto.seed, auto.name, auto.rooms) end
  end
end

function love.update(dt)
  if storeshot then storeshot:update(dt); return end
  if motion then motion:update(motion.rec and 1 / 60 or math.min(dt, 0.1)); return end
  if Game then
    if auto then auto:update() end
    Game.update(auto and 1 / 60 or dt)
    Sound.update(dt)
    return
  end
  if not S then return end
  if shot then
    -- 찍기: 실제 시간과 상관없이 정해진 시점까지 1/60초씩. 창이 뜬 직후 몇 프레임은 검게 찍혀서 15프레임째부터
    shot.n = shot.n + 1
    if shot.n < 15 then return end
    local t = shot.ts[shot.k + 1]
    if t then
      -- 전투가 끝난 뒤의 시점은 끝난 때부터 흐른 실제 시간으로 센다 (끝 연출을 찍으려고)
      while not S.arena.finished and ((not S.b.done and S.b.t < t) or (S.b.done and shot.after < t - S.b.t)) do
        S.arena:update(1 / 60, 1)
        if S.b.done then shot.after = shot.after + 1 / 60 end
      end
      S.arena:update(1 / 60, 1)
      shot.k = shot.k + 1
      local file = ('%s_%d.png'):format(shot.name, shot.k)
      lg.captureScreenshot(file)
      shot.files[#shot.files + 1] = love.filesystem.getSaveDirectory() .. '/' .. file
    elseif shot.n > shot.k + 20 then
      for _, f in ipairs(shot.files) do print(f) end
      love.event.quit(0)
    end
    return
  end
  if bench then
    bench.frames, bench.t = bench.frames + 1, bench.t + dt
    if bench.frames > 30 then bench.worst = max(bench.worst, dt) end -- 처음 몇 프레임(이미지 올리기)은 빼고
    if S.arena.finished then
      print(('전투 %.1f초 · 실제 %.1f초 · 평균 %.0f fps · 가장 느린 프레임 %.1fms · 유닛 %d'):format(S.b.t, bench.t, bench.frames / bench.t, bench.worst * 1000, #S.b.fighters))
      love.event.quit(0)
    end
  end
  S.arena:update(dt, speed)
  Sound.update(dt)
end

-- 커서: 평소 검, 누를 수 있는 곳(act·drag 영역) 위에서 쇠 장갑 손가락, 끄는 동안 쥔 주먹.
-- 16칸 도트를 창 배율 k(반올림)만큼 키운다. 맥은 커서 크기를 포인트로 재므로 화소 배율(k*dpi)이 아닌 k를 쓴다
local cursors, cursorN, cursorOn = {}, nil, nil
-- 쥔 주먹은 기준점이 오른쪽 아래 끝: 끄는 아이템(마우스가 가운데)·유닛을 가리지 않고 왼쪽 위에서 쥔 것처럼 보이게
local HOT = { sword = { 1, 1 }, point = { 5, 0 }, grab = { 14, 14 } }
local function setCursor()
  if not love.mouse.isCursorSupported() then return end
  local n = max(1, floor(view.k + 0.5))
  if n ~= cursorN then
    cursorN, cursorOn = n, nil
    for name, h in pairs(HOT) do
      local src = love.image.newImageData('assets/cursor/' .. name .. '.png')
      local img = love.image.newImageData(16 * n, 16 * n)
      img:mapPixel(function(x, y) return src:getPixel(floor(x / n), floor(y / n)) end)
      cursors[name] = love.mouse.newCursor(img, h[1] * n, h[2] * n)
    end
  end
  -- 화면 절반 넘게 덮는 영역(이야기 장면의 '아무 데나 눌러 넘기기', 창 바깥 눌러 닫기)은 바탕으로 보고 검 그대로
  local h = UI.hovered
  local press = h and (h.act or h.drag) and h.w * h.h < VW * VH / 2
  local name = Game.grabbing and Game.grabbing() and 'grab' or press and 'point' or 'sword'
  if name ~= cursorOn then cursorOn = name; love.mouse.setCursor(cursors[name]) end
end

function love.draw()
  if not S and not Game and not motion and not storeshot then return end
  -- 창을 꽉 채운다(배율 k는 소수도 됨). 도트가 고르게 나오도록 창 배율 아래 정수 배(n) 캔버스에 nearest로 그리고
  -- 그 캔버스를 창 크기로 linear로 늘린다(줄이지 않는다: 줄이면 가는 선이 사라지고 뭉개진다)
  local w, h = lg.getDimensions()
  local dpi = love.window.getDPIScale()
  local k = min(w / VW, h / VH)
  local n = max(1, floor(k * dpi + 0.001))
  if view.n ~= n or not view.canvas then
    view.canvas = lg.newCanvas(VW * n, VH * n, { dpiscale = 1 })
    view.canvas:setFilter('linear', 'linear')
    view.n = n
  end
  view.k, view.x, view.y = k, floor((w - VW * k) / 2), floor((h - VH * k) / 2)
  G.k, Spr.snap = n, n
  lg.push('all')
  lg.setCanvas(view.canvas)
  lg.clear(0, 0, 0, 1)
  lg.scale(n)
  lg.setScissor()
  G.color('#140c1c'); lg.rectangle('fill', 0, 0, VW, VH)
  lg.setColor(1, 1, 1)
  if storeshot then storeshot:draw()
  elseif motion then motion:draw()
  elseif Game then Game.draw() else
    S.arena:draw()
    drawHud()
  end
  lg.pop()
  lg.clear(0, 0, 0)
  lg.setColor(1, 1, 1)
  lg.setBlendMode('alpha', 'premultiplied')
  sharp:send('texSize', { VW * n, VH * n })
  sharp:send('scale', max(1, k * dpi / n))
  lg.setShader(sharp)
  lg.draw(view.canvas, view.x, view.y, 0, k / n)
  lg.setShader()
  lg.setBlendMode('alpha')
  if Game and not auto then setCursor() end
  if auto then auto:afterDraw() end
  if motion then motion:afterDraw() end
  if storeshot then storeshot:afterDraw() end
end

local function toView(x, y) return (x - view.x) / view.k, (y - view.y) / view.k end
function love.mousemoved(x, y) if Game and not auto then Game.mousemoved(toView(x, y)) end end
-- 휴대폰(터치): 0.5초 넘게 제자리에서 누르면 설명창만 보고, 손을 떼도 누른 것으로 치지 않는다.
-- 손을 떼면 그 자리를 마우스가 올라간 곳으로 치지 않는다 (설명창이 남아 판을 가리지 않게)
local touch -- { 누른 시각, 가상 x, y, cancel = 두 손가락으로 찜을 했다 }
function love.mousepressed(x, y, b, istouch)
  if Game and not auto then
    local vx, vy = toView(x, y)
    touch = istouch and { love.timer.getTime(), vx, vy } or nil
    Game.mousepressed(vx, vy, b)
  end
end
function love.mousereleased(x, y, b, istouch)
  if Game and not auto then
    local vx, vy = toView(x, y)
    local t = touch
    if istouch and t and (t.cancel or (love.timer.getTime() - t[1] >= 0.5 and (vx - t[2]) ^ 2 + (vy - t[3]) ^ 2 <= 16)) then vx, vy = -1000, -1000 end
    Game.mousereleased(vx, vy, b)
    if istouch then touch = nil; Game.mousemoved(-1000, -1000) end
  end
end
-- 휴대폰: 두 손가락으로 누르면 첫 손가락 자리를 오른쪽 클릭 (찜). 첫 손가락을 뗄 때는 누른 것으로 치지 않는다
function love.touchpressed()
  local ids = love.touch.getTouches()
  if #ids == 2 and touch and Game and not auto then
    touch.cancel = true
    Game.mousepressed(touch[2], touch[3], 2)
  end
end

function love.textinput(t) if Game and Game.textinput and not auto then Game.textinput(t) end end
function love.textedited(t) if Game and Game.textedited and not auto then Game.textedited(t) end end
function love.wheelmoved(x, y) if Game and Game.wheelmoved and not auto then Game.wheelmoved(x, y) end end

function love.keypressed(k)
  if Game then
    if auto then return end
    if love.keyboard.hasTextInput() and Game.textinput then return Game.keypressed(k) end -- 글자 입력 중에는 단축키(M·T)를 쓰지 않는다
    if k == 'f11' then Settings.act({ act = 'opt', arg = { 'full', not Settings.opt().full } })
    elseif k == 'm' then Settings.act({ act = 'opt', arg = { 'bgm', Sound.bgmVol > 0 and 0 or 0.55 } })
    elseif k == 't' then Settings.act({ act = 'opt', arg = { 'set', ({ mix = 'retro', retro = 'real', real = 'mix' })[Sound.set] } })
    else Game.keypressed(k) end
    return
  end
  if k == 'escape' then love.event.quit()
  elseif k == 'space' then newBattle(os.time() + floor(love.math.random() * 1e6))
  elseif k == 'r' then newBattle(S.seed, S.round)
  elseif k == 'b' then newBattle(os.time() + floor(love.math.random() * 1e6), 15)
  elseif k == 's' then S.arena:skip()
  elseif k == 't' then Sound.set = ({ mix = 'retro', retro = 'real', real = 'mix' })[Sound.set]
  elseif k == 'm' then Sound.bgmVol = Sound.bgmVol > 0 and 0 or 0.55
  elseif k == '1' or k == '2' or k == '4' then speed = tonumber(k) end
end

-- 오류는 콘솔에도 찍는다. 화면 찍기·비교처럼 사람이 없는 실행이면 오류 화면에서 기다리지 않고 끝낸다
-- 플레이어가 겪은 오류는 저장 폴더의 crash.txt에 버전·시각과 함께 덧붙여 남긴다 (보고받을 때 이 파일을 달라고 하면 된다).
-- 기본 오류 화면의 글꼴에는 한글이 없어 화면 안내는 영어로 쓴다
local defaultError = love.errorhandler or love.errhand
function love.errorhandler(msg)
  local trace = debug.traceback('오류: ' .. tostring(msg), 3)
  print(trace)
  if shot or auto then os.exit(1) end
  local where = 'crash.txt'
  pcall(function()
    local log = ('==== %s · v%s · %s\n%s\n\n'):format(os.date('%Y-%m-%d %H:%M:%S'), require('version'), love.system.getOS(), trace)
    love.filesystem.append('crash.txt', log)
    where = love.filesystem.getSaveDirectory() .. '/crash.txt'
  end)
  return defaultError(('Overbuild v%s stopped because of an error.\nA report was saved to: %s\nPlease send that file (or press Ctrl+C to copy this screen).\n\n%s'):format(require('version'), where, tostring(msg)))
end
