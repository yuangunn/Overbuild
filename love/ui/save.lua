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

return M
