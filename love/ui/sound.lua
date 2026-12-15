-- 소리: 배경음악(구역·화면별, 바꿀 때 서서히 넘어감)과 효과음(묶음 둘: retro·real).
-- 파일: assets/bgm/<이름>.ogg (+ <이름>_b.ogg … 있으면 같은 확률로 하나), assets/sfx/<묶음>/<이름>.ogg. 없는 파일은 조용히 넘어간다.
-- 효과음 묶음 set: 'mix'(전투는 실사, 상점·버튼은 레트로) · 'retro' · 'real'
local la = love.audio
local min, max = math.min, math.max

local M = { set = 'mix', bgmVol = 0.55, sfxVol = 0.7 }
local MIX_RETRO = { click = true, coin = true, sell = true, reroll = true, place = true, merge = true, levelup = true, augment = true }

local datas, cur, olds = {}, nil, {}
local function exists(p) return love.filesystem.getInfo(p) ~= nil end

-- ── 배경음악: 바꿀 때 FADE초 동안 동등 전력(sin·cos) 크로스페이드. 선형으로 넘기면 가운데서 소리가 -3dB쯤 꺼진 것처럼 들린다.
-- 사라지는 곡은 여럿이어도 각자 끝까지 줄인다(빨리 연달아 바꿔도 뚝 끊기지 않는다).
-- RESUME 곡(준비·평화·타이틀·이야기)은 전투를 다녀오면 처음부터가 아니라 듣던 자리부터 이어 튼다.
local FADE = 1.2
local RESUME = { prep = true, peace = true, title = true, story = true, story_dark = true }
local pos = {} -- 파일 → 멈춘 자리(초)
function M.bgm(name)
  if cur and cur.name == name then return end
  local key
  if name then
    for i, o in ipairs(olds) do -- 사라지던 같은 곡이면 다시 키운다
      if o.name == name then table.remove(olds, i); if cur then olds[#olds + 1] = cur end; cur = o; return end
    end
    local pool = {}
    for _, v in ipairs({ '', '_b', '_c', '_d' }) do
      local p = 'assets/bgm/' .. name .. v .. '.ogg'
      if exists(p) then pool[#pool + 1] = p end
    end
    key = pool[love.math.random(math.max(1, #pool))]
    if RESUME[name] then for _, p in ipairs(pool) do if pos[p] then key = p end end end -- 이어 틀 곡은 지난번 그 파일로
  end
  if cur then olds[#olds + 1] = cur end
  cur = nil
  if key and exists(key) then
    local src = la.newSource(key, 'stream')
    src:setLooping(true)
    src:setVolume(0)
    if RESUME[name] and pos[key] then src:seek(pos[key]) end
    src:play()
    cur = { name = name, key = key, src = src, f = 0 }
  end
end

function M.update(dt)
  local step = dt / FADE
  if cur then
    cur.f = min(1, cur.f + step)
    cur.src:setVolume(M.bgmVol * math.sin(cur.f * math.pi / 2))
  end
  for i = #olds, 1, -1 do
    local o = olds[i]
    o.f = o.f - step
    if o.f <= 0 then
      if RESUME[o.name] then pos[o.key] = o.src:tell() end
      o.src:stop()
      table.remove(olds, i)
    else
      o.src:setVolume(M.bgmVol * math.sin(o.f * math.pi / 2))
    end
  end
end

-- ── 효과음: 같은 소리는 gap초에 한 번, 동시에 voices개까지. 높이는 ±pitch로 흔든다
local RULE = {
  hit = { gap = 0.06, voices = 4, pitch = 0.08, vol = 0.55 }, crit = { gap = 0.08, voices = 3, pitch = 0.05 },
  cast = { gap = 0.1, voices = 3, pitch = 0.04, vol = 0.7 }, explosion = { gap = 0.12, voices = 3, pitch = 0.06 },
  heal = { gap = 0.25, voices = 2, pitch = 0.03, vol = 0.6 }, shield = { gap = 0.25, voices = 2, vol = 0.6 },
  death = { gap = 0.08, voices = 3, pitch = 0.08, vol = 0.7 }, zap = { gap = 0.1, voices = 2, pitch = 0.05 },
  whoosh = { gap = 0.15, voices = 2, pitch = 0.06, vol = 0.6 },
}
local last, playing = {}, {}
function M.sfx(name)
  local set = M.set == 'mix' and (MIX_RETRO[name] and 'retro' or 'real') or M.set
  local path = 'assets/sfx/' .. set .. '/' .. name .. '.ogg'
  local r = RULE[name] or {}
  local now = love.timer.getTime()
  if now - (last[name] or -9) < (r.gap or 0) then return end
  local list = playing[name] or {}
  local live = {}
  for _, s in ipairs(list) do if s:isPlaying() then live[#live + 1] = s end end
  if #live >= (r.voices or 2) then return end
  if not datas[path] then
    if not exists(path) then return end
    datas[path] = love.sound.newSoundData(path)
  end
  local s = la.newSource(datas[path], 'static')
  s:setVolume(M.sfxVol * (r.vol or 1))
  local p = r.pitch or 0
  s:setPitch(1 + (love.math.random() * 2 - 1) * p)
  s:play()
  live[#live + 1] = s
  playing[name], last[name] = live, now
end

return M
