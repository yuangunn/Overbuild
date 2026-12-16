-- 전당 (확장, docs/CAMPAIGN.md 5절): 끝낸 원정의 마지막 빌드를 남겨 보고, 코드로 주고받고, '심연에 물든 기록'으로 다시 만난다.
-- meta.hall = { 기록 … } (새것이 앞), meta.hallPts = 쌓인 전당 점수(지워도 줄지 않는다).
-- 기록 = { id, name, date, cmd, theme, heat, round, win, endless, hit, units = { { t = 유닛 id, s = ★, p = 칸, i = { 아이템 } } }, augs, keep, friend, restored }
local U = require 'core.data.units'
local I = require 'core.data.items'
local C = require 'core.data.commanders'
local min, max, floor, sqrt = math.min, math.max, math.floor, math.sqrt

local M = {}
M.RECENT = 12 -- 올리지 않은 최근 기록은 이만큼만
M.KEEP = 40 -- 전당에 올린 기록 상한
M.RESTORE_SHARDS = 3 -- 심연에 물든 기록을 이기면 기록마다

-- 전당 등급: 점수 문턱·칭호·초상 틀 색 (꾸미기만, 힘은 이야기에서 연다)
M.RANKS = {
  { 0, '견습 기록관', '#dad45e' }, { 5, '기록 수집가', '#6dc2ca' }, { 15, '전당 문지기', '#6daa2c' }, { 30, '전당 기록관', '#d27d2c' },
  { 50, '전당 수호자', '#d04648' }, { 80, '심연을 본 자', '#b070e0' }, { 120, '만신전의 주인', '#ffffff' },
}
function M.rank(meta)
  local pts, k = meta.hallPts or 0, 1
  for i, r in ipairs(M.RANKS) do if pts >= r[1] then k = i end end
  return k, M.RANKS[k], M.RANKS[k + 1]
end
-- 카드 뒷면: 칭호마다 하나 (assets/ui/back_<순번>.png). meta.cardBack = 고른 순번, 없으면 열린 것 중 가장 높은 것.
-- 고른 것이 지금 등급보다 높으면(저장분을 손댄 경우) 열린 것 중 가장 높은 것
function M.back(meta)
  local k = M.rank(meta)
  local b = meta.cardBack
  return (type(b) == 'number' and b >= 1 and b <= k) and math.floor(b) or k
end

local function okUnit(id) local t = U.UNIT[id]; return t and not t.custom end
local function copy(a) local o = {}; for i, v in ipairs(a or {}) do o[i] = v end return o end

-- 끝난 원정 → 기록 (판 위 유닛만, 나만의 영웅은 빼서 코드로 주고받을 수 있게)
function M.record(s, date)
  local units = {}
  for _, u in ipairs(s.units) do
    if u.pos ~= nil and okUnit(u.tpl) then units[#units + 1] = { t = u.tpl, s = u.star, p = u.pos, i = copy(u.items) } end
  end
  table.sort(units, function(a, b) return a.p < b.p end)
  local heat = 0
  for _, v in pairs(s.heat or {}) do heat = heat + v end
  local win = s.over == 'win'
  local c = s.cmd and C.CMD[s.cmd]
  return {
    id = 'r' .. tostring(os.time()) .. tostring(floor((s.seed or 0) % 1000)), date = date,
    name = (c and (c.person or c.name) or '이름 없는 사령관') .. ' · ' .. (s.endless and ('무한 ' .. s.round .. 'R') or win and '클리어' or (s.round .. 'R')),
    cmd = s.cmd, theme = s.theme, heat = heat, round = s.round, win = win, endless = s.endless ~= nil, hit = floor(s.stats.bestHit),
    units = units, augs = copy(s.augments),
  }
end

function M.points(rec) return 1 + (rec.win and 2 or 0) + floor((rec.heat or 0) / 2) end

-- 원정 끝: 기록을 앞에 넣고(최근 것은 M.RECENT개만), 되찾은 기록을 표시하고 별조각을 준다. 돌려주는 값 = { pts, restored, up }
function M.settle(meta, s, date)
  meta.hall = meta.hall or {}
  local out = { pts = 0, restored = 0 }
  if s.sandbox then return out end
  local before = M.rank(meta)
  local rec = M.record(s, date)
  if #rec.units > 0 then
    while M.find(meta, rec.id) do rec.id = rec.id .. 'x' end -- 같은 초·같은 시드
    table.insert(meta.hall, 1, rec)
    out.pts = M.points(rec)
    local n = 0
    for _, r in ipairs(meta.hall) do if not r.keep then n = n + 1 end end
    for i = #meta.hall, 1, -1 do -- 오래된 최근 기록부터 지운다
      if n <= M.RECENT then break end
      if not meta.hall[i].keep then table.remove(meta.hall, i); n = n - 1 end
    end
  end
  for _, id in ipairs(s.restored or {}) do
    for _, r in ipairs(meta.hall) do
      if r.id == id and not r.restored then r.restored = true; out.restored = out.restored + 1 end
    end
  end
  out.pts = out.pts + out.restored
  meta.hallPts = (meta.hallPts or 0) + out.pts
  meta.shards = meta.shards + out.restored * M.RESTORE_SHARDS
  require('core.meta').earn(meta, out.restored * M.RESTORE_SHARDS, s.cmd) -- 그 사령관 경험치에도
  out.up = M.rank(meta) > before
  return out
end

function M.find(meta, id) for i, r in ipairs(meta.hall or {}) do if r.id == id then return r, i end end end
function M.keep(meta, id)
  local r = M.find(meta, id)
  if not r or r.keep then return end
  local n = 0
  for _, x in ipairs(meta.hall) do if x.keep then n = n + 1 end end
  if n >= M.KEEP then return '전당이 가득 찼습니다 (' .. M.KEEP .. '개)' end
  r.keep = true
end
function M.remove(meta, id)
  local _, i = M.find(meta, id)
  if i then table.remove(meta.hall, i) end
end

-- 명예 기록: 최대 일격(그 기록), 무한 원정 최고 라운드, 가장 높은 위험도 클리어
function M.honors(meta)
  local hit, endless, heat = nil, meta.endless or 0, meta.heatBest or 0
  for _, r in ipairs(meta.hall or {}) do
    if not r.friend then
      if not hit or r.hit > hit.hit then hit = r end
      if r.endless then endless = max(endless, r.round) end
      if r.win then heat = max(heat, r.heat) end
    end
  end
  return { hit = hit, endless = endless, heat = heat }
end

-- ── 빌드 코드: 'OBR1.' + base64url(이름|사령관|테마|위험도|라운드|승리|최대 일격|유닛). 유닛 = 'id:★:칸:아이템+아이템', 쉼표로 잇는다
-- b64·unb64는 base64 바꾸기 함수 (LÖVE는 love.data). 불러온 기록은 friend로 표시하고 저장분과 같은 검사(clean)를 거친다
function M.code(r, b64)
  local us = {}
  for _, u in ipairs(r.units) do us[#us + 1] = table.concat({ u.t, u.s, u.p, table.concat(u.i, '+') }, ':') end
  local name = tostring(r.name):gsub('%%', '%%25'):gsub('|', '%%7C')
  local raw = table.concat({ name, r.cmd or '', r.theme or '', r.heat or 0, r.round, r.win and 1 or 0, r.hit or 0, table.concat(us, ',') }, '|')
  return 'OBR1.' .. b64(raw):gsub('%+', '-'):gsub('/', '_'):gsub('=+$', '')
end

-- 앞에서 n글자 (한글 1글자, 이모지 2글자로 센다)
local function cut(s, n)
  local out, w = {}, 0
  for ch in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
    w = w + (#ch >= 4 and 2 or 1)
    if w > n then break end
    out[#out + 1] = ch
  end
  return table.concat(out)
end

-- 저장분·코드는 손댈 수 있으니 값과 목록을 다시 맞춘다 (맞지 않으면 nil)
function M.clean(r)
  if type(r) ~= 'table' or type(r.id) ~= 'string' then return nil end
  local function int(v, lo, hi, d) v = tonumber(v); if not v or v ~= v then return d end return min(hi, max(lo, floor(v))) end
  local units, used = {}, {}
  for _, u in ipairs(type(r.units) == 'table' and r.units or {}) do
    local p = type(u) == 'table' and int(u.p, 0, 11, nil)
    if p and okUnit(u.t) and not used[p] and #units < 12 then
      used[p] = true
      local items = {}
      for _, it in ipairs(type(u.i) == 'table' and u.i or {}) do if I.ITEM[it] and #items < 5 then items[#items + 1] = it end end
      units[#units + 1] = { t = u.t, s = int(u.s, 1, 3, 1), p = p, i = items }
    end
  end
  if #units == 0 then return nil end
  local augs = {}
  for _, a in ipairs(type(r.augs) == 'table' and r.augs or {}) do if type(a) == 'string' then augs[#augs + 1] = a end end
  local name = cut((tostring(r.name or ''):gsub('[<>&"\'`%c]', '')), 16)
  return {
    id = r.id, name = name ~= '' and name or '이름 없는 기록', date = type(r.date) == 'string' and r.date:sub(1, 10) or nil,
    cmd = C.CMD[r.cmd] and r.cmd or nil, theme = type(r.theme) == 'string' and r.theme or nil,
    heat = int(r.heat, 0, 99, 0), round = int(r.round, 1, 999, 1), win = r.win == true, endless = r.endless == true, hit = int(r.hit, 0, 1e12, 0),
    units = units, augs = augs, keep = r.keep == true, friend = r.friend == true, restored = r.restored == true,
  }
end
function M.cleanAll(list)
  local out = {}
  for _, r in ipairs(type(list) == 'table' and list or {}) do out[#out + 1] = M.clean(r) end
  return out
end

function M.fromCode(code, unb64, id)
  code = tostring(code or ''):gsub('%s', '')
  if code:sub(1, 5) ~= 'OBR1.' then return nil end
  local body = code:sub(6):gsub('%-', '+'):gsub('_', '/')
  body = body .. string.rep('=', (4 - #body % 4) % 4)
  local ok, raw = pcall(unb64, body)
  if not ok or type(raw) ~= 'string' then return nil end
  local p = {}
  for x in (raw .. '|'):gmatch('([^|]*)|') do p[#p + 1] = x end
  if #p ~= 8 then return nil end
  local units = {}
  for u in p[8]:gmatch('[^,]+') do
    local t, st, pos, its = u:match('^([%w_]+):(%d):(%d+):([%w_+]*)$')
    if t then
      local items = {}
      for it in its:gmatch('[^+]+') do items[#items + 1] = it end
      units[#units + 1] = { t = t, s = tonumber(st), p = tonumber(pos), i = items }
    end
  end
  return M.clean({ id = id or ('f' .. os.time()), name = p[1]:gsub('%%7C', '|'):gsub('%%25', '%%'), cmd = p[2], theme = p[3] ~= '' and p[3] or nil,
    heat = p[4], round = p[5], win = p[6] == '1', hit = p[7], units = units, friend = true })
end

-- ── 심연에 물든 기록: 원정 정예 자리에 적으로 나온다
-- 후보: 유닛 3명 이상인 기록 중 무작위 n개 (원정에 복사해 넣어 이어하기·시드와 상관없이 그 원정 안에서 같다). rnd() = 0~1 난수
function M.echoes(meta, n, rnd)
  local pool = {}
  for _, r in ipairs(meta.hall or {}) do if #r.units >= 3 then pool[#pool + 1] = r end end
  local out = {}
  while #out < n and #pool > 0 do
    local r = table.remove(pool, floor(rnd() * #pool) + 1)
    out[#out + 1] = { id = r.id, name = r.name, units = r.units }
  end
  return out
end

-- 전투력 근사 (heroes.powerOf와 같은 식): 체력·공격력은 ★·배율을 같이 곱하므로 제곱, 아이템 하나 ×1.3
local STAR = { 1, 1.8, 3.24 }
local function power(t, star, mult, items) return t.hp * (1 + (t.armor or 0) / 100) * t.atk * t.as * (STAR[star] * mult) ^ 2 * 1.3 ^ items end
M.power = power

-- 원래 편성 w의 힘에 맞춘 기록 편성. 플레이어 칸(0열 = 후열)을 적 칸(0열 = 전열)으로 뒤집는다. tplOf = 유닛·적 id → 틀
-- 원래 편성 대비 힘. 근사에 빠진 특성 시너지·아이템 효과가 커서 낮춘다: 공명 봇 100판(love/test/hall.lua)에서
-- 0.2면 기록 편성 승률 58%(같은 시드 보통 정예 69%), 클리어 59%(기록 없이 65%). 1이면 19%·38%
M.ECHO_POWER = 0.2
function M.echoWave(rec, w, tplOf)
  local target, raw = 0, 0
  for _, sp in ipairs(w.spawns) do
    local t = tplOf(sp.tpl)
    if t and sp.tpl ~= 'treasure' then target = target + power(t, sp.star or 1, sp.mult, 0) end
  end
  for _, u in ipairs(rec.units) do raw = raw + power(U.UNIT[u.t], u.s, 1, #u.i) end
  local mult = raw > 0 and min(3, max(0.15, sqrt(target * M.ECHO_POWER / raw))) or 1
  local spawns = {}
  for _, u in ipairs(rec.units) do
    local col, row = floor(u.p / 4), u.p % 4
    spawns[#spawns + 1] = { tpl = u.t, star = u.s, cell = (2 - col) * 4 + row, mult = mult, items = copy(u.i) }
  end
  return { label = '심연에 물든 기록 · ' .. rec.name, kind = w.kind == 'boss' and 'boss' or 'elite', spawns = spawns, echo = rec.id,
    hint = '심연에 물든 기록: 이기면 기록을 되찾는다 (별조각 +' .. M.RESTORE_SHARDS .. ')' }
end

return M
