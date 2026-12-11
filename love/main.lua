io.stdout:setvbuf("no")
-- 오버빌드 LÖVE판: 지금은 전투 보기 화면. 무작위 편성(아이템·증강체·공명 포함)을 run.buildBattle로 만들어
-- 웹판과 같은 연출(ui/arena.lua)로 재생한다. 규칙은 core/ (TS판과 같은 결과가 나온다).
-- love love                         → 전투 보기 (Space 다음 · R 다시 · B 보스전 · S 건너뛰기 · 1/2/4 속도 · Esc)
-- love love --parity                → TS판 비교 (love/test/cases.lua 필요)
-- love love --shot 초[,초…] 시드 이름 [라운드] → 그 시점 화면들을 저장 폴더에 이름_1.png …으로 찍고 끝낸다
-- love love --bench 시드 [라운드]  → 수직 동기화 없이 실시간으로 한 판을 돌려 초당 프레임을 찍는다
local R = require 'core.run'
local TR = require 'core.data.traits'
local Demo = require 'test.demo'
local lg = love.graphics
local floor, max, min = math.floor, math.max, math.min
local G, Arena, Spr -- 그래픽이 준비된 뒤(love.load) 불러온다

local VW, VH = 640, 360
local FIELD = { x = 0, y = 40, w = 640, h = 294, s = 64 } -- 전장 영역 (위 HUD 40, 아래 26)

local S -- { s = RunState, b, arena, seed, round, syn, res }
local speed, shot, bench, canvas = 1, nil, nil, nil

local function newBattle(seed, round)
  local s, res = Demo.build(seed, round)
  local b = R.buildBattle(s)
  S = {
    s = s, b = b, seed = seed, round = round, syn = R.synergies(s), res = res,
    arena = Arena.new(b, { zone = Demo.zoneOf(s), res = res, x = FIELD.x, y = FIELD.y, w = FIELD.w, h = FIELD.h, s = FIELD.s }),
  }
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
  txt('Space 다음 · R 다시 · B 보스 · S 건너뛰기 · 1 2 4', VW - 8, y + 13, 12, '#5a5a6a', 1, { align = 'right', bold = false })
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
    elseif a == '--bench' then
      bench = { seed = tonumber(args[i + 1]) or 18, round = tonumber(args[i + 2]), frames = 0, t = 0, worst = 0 }
    elseif a == '--shot' then
      local ts = {}
      for v in (args[i + 1] or '5'):gmatch('[^,]+') do ts[#ts + 1] = tonumber(v) end
      shot = { ts = ts, seed = tonumber(args[i + 2]) or 1, name = args[i + 3] or 'shot', round = tonumber(args[i + 4]), n = 0, k = 0, after = 0, files = {} }
    end
  end
  lg.setDefaultFilter("nearest", "nearest")
  if shot or bench then love.window.setVSync(0) end -- 화면이 꺼져 있어도 멈추지 않게 (수직 동기화를 기다리지 않는다)
  G, Arena, Spr = require 'ui.gfx', require 'ui.arena', require 'ui.sprites'
  canvas = lg.newCanvas(VW, VH)
  canvas:setFilter('nearest', 'nearest')
  local job = shot or bench
  newBattle(job and job.seed or os.time(), job and job.round)
end

function love.update(dt)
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
end

function love.draw()
  if not S then return end
  lg.setCanvas(canvas)
  lg.clear(G.hex('#140c1c'))
  S.arena:draw()
  drawHud()
  lg.setCanvas()
  local w, h = lg.getDimensions()
  local k = max(1, min(floor(w / VW), floor(h / VH)))
  lg.clear(0, 0, 0)
  lg.setColor(1, 1, 1)
  lg.draw(canvas, floor((w - VW * k) / 2), floor((h - VH * k) / 2), 0, k, k)
end

function love.keypressed(k)
  if k == 'escape' then love.event.quit()
  elseif k == 'space' then newBattle(os.time() + floor(love.math.random() * 1e6))
  elseif k == 'r' then newBattle(S.seed, S.round)
  elseif k == 'b' then newBattle(os.time() + floor(love.math.random() * 1e6), 15)
  elseif k == 's' then S.arena:skip()
  elseif k == '1' or k == '2' or k == '4' then speed = tonumber(k) end
end

-- 오류는 콘솔에도 찍는다. 화면 찍기·비교처럼 사람이 없는 실행이면 오류 화면에서 기다리지 않고 끝낸다
local defaultError = love.errorhandler or love.errhand
function love.errorhandler(msg)
  print((debug.traceback('오류: ' .. tostring(msg), 3)))
  if shot then os.exit(1) end
  return defaultError(msg)
end
