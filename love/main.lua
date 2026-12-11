io.stdout:setvbuf("no")
-- 오버빌드 LÖVE판. 규칙은 core/ (TS판과 같은 결과가 나온다), 화면은 ui/.
-- love love [--seed 시드]           → 원정 (ui/prep.lua: 준비 화면·창·전투)
-- love love --auto 시드 [이름 [rooms]] → 봇이 마우스 사건으로 한 판을 끝까지 두며 장면마다 화면을 찍는다 (test/autoplay.lua)
-- love love --demo                  → 전투 보기 (Space 다음 · R 다시 · B 보스전 · S 건너뛰기 · 1/2/4 속도 · T 효과음 섞기/레트로/실사 · M 음악 · Esc)
-- love love --parity                → TS판 비교 (love/test/cases.lua 필요)
-- love love --shot 초[,초…] 시드 이름 [라운드] → 전투 보기의 그 시점 화면들을 저장 폴더에 이름_1.png …으로 찍고 끝낸다
-- 덧붙이는 값: --team 유닛,유닛…(앞자리 유닛) --elite 정예id
-- love love --bench 시드 [라운드]  → 수직 동기화 없이 실시간으로 한 판을 돌려 초당 프레임을 찍는다
local R = require 'core.run'
local TR = require 'core.data.traits'
local Demo = require 'test.demo'
local lg = love.graphics
local floor, max, min = math.floor, math.max, math.min
local G, Arena, Spr, Sound -- 그래픽·소리가 준비된 뒤(love.load) 불러온다

local VW, VH = 640, 360
local FIELD = { x = 0, y = 40, w = 640, h = 294, s = 64 } -- 전장 영역 (위 HUD 40, 아래 26)

local S -- 전투 보기: { s = RunState, b, arena, seed, round, syn, res }
local speed, shot, bench, canvas = 1, nil, nil, nil
local Game, auto, viewer, gameSeed -- 원정 화면(ui.prep) · 자동 진행 · 전투 보기 모드
local view = { k = 1, x = 0, y = 0 } -- 창 좌표 → 가상 화면 좌표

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
  if shot or bench or auto then love.window.setVSync(0) end -- 화면이 꺼져 있어도 멈추지 않게 (수직 동기화를 기다리지 않는다)
  G, Arena, Spr, Sound = require 'ui.gfx', require 'ui.arena', require 'ui.sprites', require 'ui.sound'
  if bench or auto then love.audio.setVolume(0) end -- 소리 코드는 돌리되 들리지 않게
  canvas = lg.newCanvas(VW, VH)
  canvas:setFilter('nearest', 'nearest')
  viewer = viewer or shot or bench
  if viewer then
    local job = shot or bench
    newBattle(job and job.seed or os.time(), job and job.round)
  else
    Game = require 'ui.prep'
    Game.start(auto and auto.seed or gameSeed)
    if auto then auto = require('test.autoplay').new(Game, auto.seed, auto.name, auto.rooms) end
  end
end

function love.update(dt)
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

function love.draw()
  if not S and not Game then return end
  lg.setCanvas(canvas)
  lg.clear(G.hex('#140c1c'))
  if Game then Game.draw() else
    S.arena:draw()
    drawHud()
  end
  lg.setCanvas()
  local w, h = lg.getDimensions()
  local k = max(1, min(floor(w / VW), floor(h / VH)))
  view.k, view.x, view.y = k, floor((w - VW * k) / 2), floor((h - VH * k) / 2)
  lg.clear(0, 0, 0)
  lg.setColor(1, 1, 1)
  lg.draw(canvas, view.x, view.y, 0, k, k)
  if auto then auto:afterDraw() end
end

local function toView(x, y) return (x - view.x) / view.k, (y - view.y) / view.k end
function love.mousemoved(x, y) if Game and not auto then Game.mousemoved(toView(x, y)) end end
function love.mousepressed(x, y, b) if Game and not auto then local vx, vy = toView(x, y); Game.mousepressed(vx, vy, b) end end
function love.mousereleased(x, y, b) if Game and not auto then local vx, vy = toView(x, y); Game.mousereleased(vx, vy, b) end end

function love.keypressed(k)
  if Game then
    if auto then return end
    if k == 'm' then Sound.bgmVol = Sound.bgmVol > 0 and 0 or 0.55
    elseif k == 't' then Sound.set = ({ mix = 'retro', retro = 'real', real = 'mix' })[Sound.set]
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
local defaultError = love.errorhandler or love.errhand
function love.errorhandler(msg)
  print((debug.traceback('오류: ' .. tostring(msg), 3)))
  if shot or auto then os.exit(1) end
  return defaultError(msg)
end
