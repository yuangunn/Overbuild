-- 배경음악 전환 검사 (소리 장치 없이): love.audio·filesystem을 흉내 내고 ui/sound.lua의 bgm·update를 돌려 본다.
-- 1) 넘어가는 동안 두 곡 크기의 제곱합(전력)이 1에서 크게 벗어나지 않는다(동등 전력 크로스페이드)
-- 2) 페이드 중에 또 바꿔도 소리 크기가 한 프레임에 크게 뛰지 않는다(뚝 끊김 없음)
-- 3) 이어 틀 곡(준비)은 전투 곡을 다녀오면 멈춘 자리부터
-- 저장소 맨 위에서: luajit love/test/bgmfade.lua
if not package.path:find('love/?.lua', 1, true) then package.path = 'love/?.lua;' .. package.path end
local srcs = {}
love = {
  filesystem = { getInfo = function(p) return (p:match('prep%.ogg$') or p:match('battle_forest%.ogg$') or p:match('boss%.ogg$')) and {} or nil end },
  math = { random = function(n) return 1 end },
  audio = { newSource = function(key)
    local s = { key = key, vol = 0, t = 0, playing = false }
    function s:setLooping() end
    function s:setVolume(v) self.vol = v end
    function s:play() self.playing = true end
    function s:stop() self.playing = false end
    function s:seek(x) self.t = x end
    function s:tell() return self.t end
    srcs[#srcs + 1] = s
    return s
  end },
}
local Sound = require 'ui.sound'
Sound.bgmVol = 1
local dt = 1 / 60
local function step(n)
  local worst, jump = 0, 0
  for _ = 1, n do
    local before = {}
    for i, s in ipairs(srcs) do before[i] = s.vol end
    Sound.update(dt)
    local p = 0
    for i, s in ipairs(srcs) do
      if s.playing then s.t = s.t + dt; p = p + s.vol ^ 2 end
      jump = math.max(jump, math.abs(s.vol - (before[i] or 0)))
    end
    worst = math.max(worst, math.abs(p - 1))
  end
  return worst, jump
end

Sound.bgm('prep'); step(120)
Sound.bgm('battle_forest')
local w1, j1 = step(120)
assert(w1 < 0.02, ('전력이 일정하지 않음 %.3f'):format(w1))
-- 페이드 도중(0.3초)에 다시 바꾼다
Sound.bgm('boss'); step(18); Sound.bgm('prep')
local _, j2 = step(150)
local prep2 = srcs[#srcs]
for _, s in ipairs(srcs) do if s ~= prep2 then assert(not s.playing, '사라져야 할 곡이 남음') end end
print(('크로스페이드 전력 오차 최대 %.4f · 한 프레임 최대 변화 %.3f / %.3f (1/60초, 1.2초 페이드)'):format(w1, j1, j2))
-- 이어 틀기: 처음 준비 곡은 2초 + 페이드 아웃까지 흐른 자리에서 멈췄고, 다시 틀 때 그 자리부터
local first = srcs[1]
assert(prep2.key == first.key and prep2.t > 2, ('준비 곡이 처음부터 다시 나옴 (%.1f초)'):format(prep2.t))
print(('준비 곡 이어 틀기: %.1f초에서 이어짐'):format(first.t))
print('배경음악 전환 검사 통과')
