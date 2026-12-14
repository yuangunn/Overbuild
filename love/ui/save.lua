-- 진행 데이터 저장: 저장 폴더의 profile.lua (Lua 표 그대로). 쓰다 끊겨도 앞 저장이 남게 임시 파일에 쓰고 바꾼다.
-- 불러온 값은 Meta.clean으로 빠진 값·틀린 값을 정리한다.
local Meta = require 'core.meta'

local M = {}
local FILE, TMP = 'profile.lua', 'profile.tmp'

local function ser(v, out)
  local t = type(v)
  if t == 'number' then out[#out + 1] = (v == math.floor(v) and v >= -2 ^ 53 and v <= 2 ^ 53) and ('%d'):format(v) or ('%.17g'):format(v)
  elseif t == 'boolean' then out[#out + 1] = tostring(v)
  elseif t == 'string' then out[#out + 1] = ('%q'):format(v)
  elseif t == 'table' then
    out[#out + 1] = '{'
    local n = #v
    for i = 1, n do ser(v[i], out); out[#out + 1] = ',' end
    for k, x in pairs(v) do
      if not (type(k) == 'number' and k >= 1 and k <= n and k == math.floor(k)) and (type(k) == 'string' or type(k) == 'number') then
        out[#out + 1] = '['; ser(k, out); out[#out + 1] = ']='; ser(x, out); out[#out + 1] = ','
      end
    end
    out[#out + 1] = '}'
  else out[#out + 1] = 'nil' end
end

function M.encode(v)
  local out = { 'return ' }
  ser(v, out)
  return table.concat(out)
end

function M.load()
  local f = love.filesystem.getInfo(FILE) and FILE or love.filesystem.getInfo(TMP) and TMP -- 바꾸던 중 끊겼으면 임시 파일
  if not f then return Meta.default() end
  local ok, chunk = pcall(love.filesystem.load, f)
  if not ok or not chunk then return Meta.default() end
  setfenv(chunk, {}) -- 저장 파일은 값만 담는다
  local ok2, data = pcall(chunk)
  return Meta.clean(ok2 and type(data) == 'table' and data or nil)
end

function M.save(m)
  local s = M.encode(m)
  if not love.filesystem.write(TMP, s) then return false end
  love.filesystem.remove(FILE)
  local ok = love.filesystem.write(FILE, s)
  love.filesystem.remove(TMP)
  return ok
end

-- ── 원정 이어하기: 저장 폴더의 run.lua. 준비 화면에서 무언가 할 때마다 쓰고, 원정이 끝나면 지운다.
-- 전투 중에는 쓰지 않는다 (껐다 켜면 그 전투의 준비 화면부터. 전투는 시드로 정해져 결과가 같다)
local RUN, RUN_TMP, RUN_V = 'run.lua', 'run.tmp', 1

local function writeSafe(file, tmp, s)
  if not love.filesystem.write(tmp, s) then return false end
  love.filesystem.remove(file)
  local ok = love.filesystem.write(file, s)
  love.filesystem.remove(tmp)
  return ok
end

function M.hasRun() return love.filesystem.getInfo(RUN) ~= nil or love.filesystem.getInfo(RUN_TMP) ~= nil end

function M.saveRun(s)
  return writeSafe(RUN, RUN_TMP, M.encode({ v = RUN_V, extra = require('core.extra').on, run = s }))
end

function M.clearRun() love.filesystem.remove(RUN); love.filesystem.remove(RUN_TMP) end

-- 저장된 원정. 버전·확장 스위치가 다르거나 지금 없는 유닛·아이템·증강체가 들어 있으면 nil (그 저장은 지운다)
function M.loadRun()
  local f = love.filesystem.getInfo(RUN) and RUN or love.filesystem.getInfo(RUN_TMP) and RUN_TMP
  if not f then return nil end
  local ok, chunk = pcall(love.filesystem.load, f)
  local data
  if ok and chunk then setfenv(chunk, {}); local ok2, d = pcall(chunk); data = ok2 and d end
  local s = type(data) == 'table' and data.v == RUN_V and data.extra == require('core.extra').on and type(data.run) == 'table' and data.run
  if s then
    local U, I, A = require 'core.data.units', require 'core.data.items', require 'core.data.augments'
    for _, u in ipairs(s.units or {}) do if not U.UNIT[u.tpl] then s = nil; break end end
    for _, id in ipairs(s and s.shop or {}) do if id and not U.UNIT[id] then s = nil; break end end
    for _, id in ipairs(s and s.items or {}) do if not I.ITEM[id] then s = nil; break end end
    for _, id in ipairs(s and s.augments or {}) do if not A.AUG[id] then s = nil; break end end
  end
  if not s then M.clearRun() end
  return s or nil
end

-- 저장된 원정이 있을 때 새 원정을 시작하는 단추: 첫 누름은 false(경고만), 같은 단추를 한 번 더 누르면 true
local armed
function M.discardOk(key)
  if not M.hasRun() or armed == key then armed = nil; return true end
  armed = key
  return false
end
M.DISCARD_MSG = '이어하던 원정이 사라집니다. 한 번 더 누르면 시작'

return M
