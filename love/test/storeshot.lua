-- 타이틀·상점 화면 찍기 (love love --storeshot): 시험용 진행 데이터로 진짜 저장은 건드리지 않는다.
-- 타이틀 → 뽑기 탭 → 10회 뽑기 결과 → 확률표 → 교환소 → 해금 탭을 차례로 storeshot_*.png로 찍고 끝낸다
local Meta = require 'core.meta'
local Profile = require 'ui.profile'

local M = {}
M.__index = M

function M.new()
  local m = Meta.default()
  m.shards, m.tokens = 300, 50
  if m.relics then -- 확장: 유물 몇 개를 가진 상태
    m.relics = { r_purse = { star = 3, shards = 1 }, r_drum = { star = 1, shards = 0 }, r_flag = { star = 2, shards = 0 }, r_eye = { star = 1, shards = 0 } }
  end
  Profile.use(m, true)
  love.math.setRandomSeed(7)
  local self = setmetatable({ f = 0, files = {}, title = require 'ui.title', store = require 'ui.store' }, M)
  self.cur = self.title
  self.title.enter()
  return self
end

-- 찍기(shot)는 그 프레임 그림을 찍으므로, 장면을 바꾸는 일은 다음 단계에서 한다
local STEPS = {
  [30] = function(s) s:shot('title') end,
  [32] = function(s) s.cur = s.store; s.store.enter(s.title) end,
  [60] = function(s) s:shot('gacha') end,
  [62] = function(s) s.store.act({ act = 'draw', arg = 10 }) end,
  [240] = function(s) s:shot('result') end,
  [242] = function(s) s.store.act({}); s.store.act({ act = 'rates' }) end,
  [270] = function(s) s:shot('rates') end,
  [272] = function(s) s.store.act({}); s.store.act({ act = 'tab', arg = 'exchange' }) end,
  [300] = function(s) s:shot('exchange') end,
  [302] = function(s) s.store.act({ act = 'tab', arg = require('core.extra').on and 'relic' or 'unlock' }) end,
  [330] = function(s) s:shot(require('core.extra').on and 'relic' or 'unlock') end,
  [332] = function(s) if require('core.extra').on then s.store.act({ act = 'relicDraw', arg = 10 }) end end,
  [360] = function(s) if require('core.extra').on then s:shot('relic_result') end end,
  [362] = function(s) if require('core.extra').on then s.store.act({}); s.store.act({ act = 'tab', arg = 'unlock' }) end end,
  [380] = function(s) if require('core.extra').on then s:shot('unlock') end end,
  [395] = function(s)
    for _, f in ipairs(s.files) do print(f) end
    love.event.quit(0)
  end,
}

function M:shot(tag) self.pending = tag end
function M:update(dt)
  self.f = self.f + 1
  self.cur.update(1 / 60)
  local st = STEPS[self.f]
  if st then st(self) end
end
function M:draw()
  self.cur.draw()
end
function M:afterDraw()
  if self.pending then
    local file = 'storeshot_' .. self.pending .. '.png'
    love.graphics.captureScreenshot(file)
    self.files[#self.files + 1] = love.filesystem.getSaveDirectory() .. '/' .. file
    self.pending = nil
  end
end

return M
