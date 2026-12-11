-- 소리: 배경음악(구역·화면별, 바꿀 때 서서히 넘어감)과 효과음(묶음 둘: retro·real).
-- 파일: assets/bgm/<이름>.ogg (+ <이름>_b.ogg … 있으면 같은 확률로 하나), assets/sfx/<묶음>/<이름>.ogg. 없는 파일은 조용히 넘어간다.
-- 효과음 묶음 set: 'mix'(전투는 실사, 상점·버튼은 레트로) · 'retro' · 'real'
local la = love.audio
local min, max = math.min, math.max

local M = { set = 'mix', bgmVol = 0.55, sfxVol = 0.7 }
local MIX_RETRO = { click = true, coin = true, sell = true, reroll = true, place = true, merge = true, levelup = true, augment = true }

local datas, cur, old, fade = {}, nil, nil, 0
local function exists(p) return love.filesystem.getInfo(p) ~= nil end

-- ── 배경음악
function M.bgm(name)
  if cur and cur.name == name then return end
  local key
  if name then
    local pool = {}
    for _, v in ipairs({ '', '_b', '_c', '_d' }) do
      local p = 'assets/bgm/' .. name .. v .. '.ogg'
      if exists(p) then pool[#pool + 1] = p end
    end
    key = pool[love.math.random(math.max(1, #pool))]
  end
  if old then old.src:stop() end
  old, fade = cur, 0
  cur = nil
  if key and exists(key) then
    local src = la.newSource(key, 'stream')
    src:setLooping(true)
    src:setVolume(0)
    src:play()
    cur = { name = name, key = key, src = src }
  end
end

function M.update(dt)
  fade = min(1, fade + dt / 1.2)
  if cur then cur.src:setVolume(M.bgmVol * fade) end
  if old then
    old.src:setVolume(M.bgmVol * (1 - fade))
    if fade >= 1 then old.src:stop(); old = nil end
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
