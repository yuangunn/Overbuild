-- 진행 데이터(별조각·해금·뽑기) 하나를 원정·타이틀·상점이 같이 쓴다. 처음 부를 때 저장 파일에서 읽는다
local Save = require 'ui.save'

local M = {}
local meta

function M.get()
  if not meta then meta = Save.load() end
  return meta
end

function M.save()
  if meta and not M.noSave then Save.save(meta) end
end

-- 검사용: 진짜 저장 대신 이 진행 데이터를 쓰고 저장하지 않는다
function M.use(m, noSave) meta, M.noSave = m, noSave end

return M
